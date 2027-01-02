import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/advance_loan_model.dart';
import '../models/attendance_model.dart';
import '../models/employee_model.dart';
import '../models/payroll_models.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
import 'attendance_service.dart';
import 'web_download.dart';

typedef DayOverrideMap = Map<String, Map<String, dynamic>>;
typedef LockedSlipMap = Map<String, MonthlyPayslipSummary>;

class PayrollService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  static String formatMonthKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$y-$m';
  }

  static String nextMonthKey(DateTime fromDate) {
    final next = DateTime(fromDate.year, fromDate.month + 1, 1);
    return formatMonthKey(next);
  }

  static String loanRecoveryTxId(String loanId, String monthKey) =>
      'loan_rec_${loanId}_$monthKey';

  Stream<List<StaffTransactionModel>> streamMonthlyTransactions(
    String storeId,
    String monthKey,
  ) {
    return _db
        .collection('stores')
        .doc(storeId)
        .collection('transactions')
        .where('monthKey', isEqualTo: monthKey)
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      final list = snap.docs
          .map((d) => StaffTransactionModel.fromMap(d.id, d.data()))
          .toList();
      list.sort((a, b) => b.date.compareTo(a.date));
      return list;
    });
  }

  Stream<List<AttendanceModel>> streamMonthlyAttendance(
    String storeId,
    String monthKey,
  ) {
    return _db
        .collection('stores')
        .doc(storeId)
        .collection('attendance')
        .where('monthKey', isEqualTo: monthKey)
        .snapshots(includeMetadataChanges: true)
        .map((snap) => snap.docs
            .map((d) => AttendanceModel.fromMap(d.id, d.data()))
            .toList());
  }

  Stream<DayOverrideMap> streamMonthlyDayOverrides(
    String storeId,
    String monthKey,
  ) {
    return _db
        .collection('stores')
        .doc(storeId)
        .collection('day_overrides')
        .where('monthKey', isEqualTo: monthKey)
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      final map = <String, Map<String, dynamic>>{};
      for (final d in snap.docs) {
        map[d.id] = d.data();
      }
      return map;
    });
  }

  Stream<LockedSlipMap> streamLockedMonthSnapshots(
    String storeId,
    String monthKey,
  ) {
    return _db
        .collection('stores')
        .doc(storeId)
        .collection('payroll_snapshots')
        .doc(monthKey)
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      if (!snap.exists || snap.data() == null) {
        return <String, MonthlyPayslipSummary>{};
      }
      final rawSlips = snap.data()!['slips'];
      final result = <String, MonthlyPayslipSummary>{};
      if (rawSlips is Map) {
        rawSlips.forEach((key, val) {
          if (val is Map<String, dynamic>) {
            result[key.toString()] = MonthlyPayslipSummary.fromMap(val);
          } else if (val is Map) {
            result[key.toString()] = MonthlyPayslipSummary.fromMap(
              Map<String, dynamic>.from(val),
            );
          }
        });
      }
      return result;
    });
  }

  Stream<List<AdvanceLoanModel>> streamStoreLoans(String storeId) {
    return _db
        .collection('stores')
        .doc(storeId)
        .collection('advance_loans')
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      final list = snap.docs.map(AdvanceLoanModel.fromDoc).toList();
      list.sort((a, b) => b.issueDate.compareTo(a.issueDate));
      return list;
    });
  }

  Stream<List<LoanMonthEntry>> streamLoanLedger(
    String storeId,
    String loanId,
  ) {
    return _db
        .collection('stores')
        .doc(storeId)
        .collection('loan_ledger')
        .where('loanId', isEqualTo: loanId)
        .snapshots(includeMetadataChanges: true)
        .map((snap) {
      final list = snap.docs.map(LoanMonthEntry.fromDoc).toList();
      list.sort((a, b) => a.monthKey.compareTo(b.monthKey));
      return list;
    });
  }

  Future<void> lockMonthPayroll({
    required StoreModel store,
    required String monthKey,
    required List<MonthlyPayslipSummary> slips,
    required String lockedBy,
  }) async {
    final loansSnap = await _db
        .collection('stores')
        .doc(store.storeId)
        .collection('advance_loans')
        .where('status', isEqualTo: 'active')
        .get();

    for (final loanDoc in loansSnap.docs) {
      final loan = AdvanceLoanModel.fromDoc(loanDoc);
      if (loan.issueMonthKey.isNotEmpty &&
          loan.issueMonthKey.compareTo(monthKey) > 0) {
        continue;
      }

      final ledgerDoc = await _db
          .collection('stores')
          .doc(store.storeId)
          .collection('loan_ledger')
          .doc('${loan.loanId}_$monthKey')
          .get();
      final existing =
          ledgerDoc.exists ? LoanMonthEntry.fromDoc(ledgerDoc) : null;

      await upsertLoanMonthEntry(
        store: store,
        loan: loan,
        monthKey: monthKey,
        topUpAdded: existing?.topUpAdded ?? 0.0,
        recoveryDeducted: existing?.recoveryDeducted ?? 0.0,
        cashRepaid: existing?.cashRepaid ?? 0.0,
        waiverAmount: existing?.waiverAmount ?? 0.0,
        annualInterestRate:
            existing?.interestRateApplied ?? loan.annualInterestRate,
        skipInterest: existing?.interestSkipped ?? false,
        remarks: existing?.remarks ?? '',
        loggedBy: lockedBy,
        lockEntry: true,
      );
    }

    final slipMap = <String, dynamic>{for (final s in slips) s.uid: s.toMap()};
    final batch = _db.batch();

    final snapRef = _db
        .collection('stores')
        .doc(store.storeId)
        .collection('payroll_snapshots')
        .doc(monthKey);
    batch.set(snapRef, {
      'monthKey': monthKey,
      'lockedBy': lockedBy,
      'lockedAt': FieldValue.serverTimestamp(),
      'slips': slipMap,
    });

    final ledgerSnap = await _db
        .collection('stores')
        .doc(store.storeId)
        .collection('loan_ledger')
        .where('monthKey', isEqualTo: monthKey)
        .get();
    for (final doc in ledgerSnap.docs) {
      batch.set(doc.reference, {'isLocked': true}, SetOptions(merge: true));
    }

    await batch.commit();
  }

  Future<void> unlockMonthPayroll(String storeId, String monthKey) async {
    final batch = _db.batch();
    batch.delete(
      _db
          .collection('stores')
          .doc(storeId)
          .collection('payroll_snapshots')
          .doc(monthKey),
    );

    final ledgerSnap = await _db
        .collection('stores')
        .doc(storeId)
        .collection('loan_ledger')
        .where('monthKey', isEqualTo: monthKey)
        .get();
    for (final doc in ledgerSnap.docs) {
      batch.set(doc.reference, {'isLocked': false}, SetOptions(merge: true));
    }

    await batch.commit();
  }

  Future<void> addTransaction({
    required StoreModel store,
    required EmployeeModel employee,
    required String type,
    required double amount,
    required String dateKey,
    required String remarks,
    required String loggedBy,
  }) async {
    final docRef = _db
        .collection('stores')
        .doc(store.storeId)
        .collection('transactions')
        .doc();

    final tx = StaffTransactionModel(
      txId: docRef.id,
      storeId: store.storeId,
      uid: employee.uid,
      employeeName: employee.fullName,
      type: type,
      amount: amount,
      date: dateKey,
      monthKey: dateKey.substring(0, 7),
      remarks: remarks,
      loggedBy: loggedBy,
    );

    await docRef.set(tx.toMap());
  }

  Future<void> deleteTransaction(String storeId, String txId) async {
    await _db
        .collection('stores')
        .doc(storeId)
        .collection('transactions')
        .doc(txId)
        .delete();
  }

  Future<AdvanceLoanModel> createOrTopUpLoan({
    required StoreModel store,
    required EmployeeModel employee,
    required double amount,
    required double annualInterestRate,
    required String dateKey,
    required String reason,
    required String loggedBy,
    AdvanceLoanModel? existingActiveLoan,
  }) async {
    final safeAmount = amount < 0 ? 0.0 : amount;
    final monthKey = dateKey.length >= 7
        ? dateKey.substring(0, 7)
        : formatMonthKey(DateTime.now());
    final loansCol = _db
        .collection('stores')
        .doc(store.storeId)
        .collection('advance_loans');

    final AdvanceLoanModel targetLoan;
    final String targetLoanId;

    if (existingActiveLoan != null && existingActiveLoan.status != 'closed') {
      targetLoanId = existingActiveLoan.loanId;
      final updatedPrincipal = existingActiveLoan.principalAmount + safeAmount;
      final updatedRate = annualInterestRate >= 0
          ? annualInterestRate.clamp(0.0, 100.0)
          : existingActiveLoan.annualInterestRate;

      targetLoan = AdvanceLoanModel(
        loanId: targetLoanId,
        storeId: store.storeId,
        uid: employee.uid,
        employeeName: employee.fullName,
        username: employee.username,
        principalAmount: updatedPrincipal,
        annualInterestRate: updatedRate,
        defaultMonthlyRecovery: 0.0,
        issueDate: existingActiveLoan.issueDate,
        issueMonthKey: existingActiveLoan.issueMonthKey,
        reason: reason.isNotEmpty ? reason : existingActiveLoan.reason,
        status: 'active',
      );
      await loansCol
          .doc(targetLoanId)
          .set(targetLoan.toMap(), SetOptions(merge: true));
    } else {
      final newRef = loansCol.doc();
      targetLoanId = newRef.id;
      targetLoan = AdvanceLoanModel(
        loanId: targetLoanId,
        storeId: store.storeId,
        uid: employee.uid,
        employeeName: employee.fullName,
        username: employee.username,
        principalAmount: safeAmount,
        annualInterestRate: annualInterestRate.clamp(0.0, 100.0),
        defaultMonthlyRecovery: 0.0,
        issueDate: dateKey,
        issueMonthKey: monthKey,
        reason: reason,
        status: 'active',
      );
      await newRef.set(targetLoan.toMap());
    }

    final ledgerRef = _db
        .collection('stores')
        .doc(store.storeId)
        .collection('loan_ledger')
        .doc('${targetLoan.loanId}_$monthKey');
    final existingSnap = await ledgerRef.get();
    final existingEntry =
        existingSnap.exists ? LoanMonthEntry.fromDoc(existingSnap) : null;

    await upsertLoanMonthEntry(
      store: store,
      loan: targetLoan,
      monthKey: monthKey,
      topUpAdded: (existingEntry?.topUpAdded ?? 0.0) + safeAmount,
      recoveryDeducted: existingEntry?.recoveryDeducted ?? 0.0,
      cashRepaid: existingEntry?.cashRepaid ?? 0.0,
      waiverAmount: existingEntry?.waiverAmount ?? 0.0,
      annualInterestRate:
          existingEntry?.interestRateApplied ?? targetLoan.annualInterestRate,
      skipInterest: existingEntry?.interestSkipped ?? false,
      remarks: reason.isNotEmpty ? reason : (existingEntry?.remarks ?? ''),
      loggedBy: loggedBy,
    );

    return targetLoan;
  }

  Future<void> applySalaryLoanDeduction({
    required StoreModel store,
    required AdvanceLoanModel loan,
    required String monthKey,
    required double deductAmount,
    required double maxAllowedFromSalary,
    required String loggedBy,
  }) async {
    final safeMax = maxAllowedFromSalary < 0 ? 0.0 : maxAllowedFromSalary;
    if (deductAmount < 0 || deductAmount > safeMax) {
      throw StateError(
        'Deduction Rs. ${deductAmount.toStringAsFixed(0)} exceeds available net salary Rs. ${safeMax.toStringAsFixed(0)}.',
      );
    }

    final ledgerRef = _db
        .collection('stores')
        .doc(store.storeId)
        .collection('loan_ledger')
        .doc('${loan.loanId}_$monthKey');
    final snap = await ledgerRef.get();
    final existing = snap.exists ? LoanMonthEntry.fromDoc(snap) : null;

    await upsertLoanMonthEntry(
      store: store,
      loan: loan,
      monthKey: monthKey,
      topUpAdded: existing?.topUpAdded ?? 0.0,
      recoveryDeducted: deductAmount,
      cashRepaid: existing?.cashRepaid ?? 0.0,
      waiverAmount: existing?.waiverAmount ?? 0.0,
      annualInterestRate:
          existing?.interestRateApplied ?? loan.annualInterestRate,
      skipInterest: existing?.interestSkipped ?? false,
      remarks: existing?.remarks ?? '',
      loggedBy: loggedBy,
    );
  }

  Future<void> upsertLoanMonthEntry({
    required StoreModel store,
    required AdvanceLoanModel loan,
    required String monthKey,
    required double topUpAdded,
    required double recoveryDeducted,
    required double cashRepaid,
    required double waiverAmount,
    required double annualInterestRate,
    required bool skipInterest,
    required String remarks,
    required String loggedBy,
    bool? lockEntry,
  }) async {
    final ledgerCol = _db
        .collection('stores')
        .doc(store.storeId)
        .collection('loan_ledger');

    final snap = await ledgerCol.where('loanId', isEqualTo: loan.loanId).get();
    final entriesByMonth = <String, LoanMonthEntry>{
      for (final d in snap.docs)
        LoanMonthEntry.fromDoc(d).monthKey: LoanMonthEntry.fromDoc(d),
    };

    final months = <String>{
      ...entriesByMonth.keys,
      if (loan.issueMonthKey.isNotEmpty) loan.issueMonthKey,
      monthKey,
    }.toList()
      ..sort();

    double runningOpening = 0.0;
    double cumulativeTopUps = 0.0;
    double lastClosing = 0.0;

    final batch = _db.batch();

    for (final m in months) {
      final existing = entriesByMonth[m];
      final entryLocked = existing?.isLocked ?? false;

      if (entryLocked && m != monthKey) {
        cumulativeTopUps += existing!.topUpAdded;
        runningOpening = existing.closingBalance;
        lastClosing = existing.closingBalance;
        continue;
      }

      final isTarget = m == monthKey;
      final topUp = isTarget ? topUpAdded : (existing?.topUpAdded ?? 0.0);
      final recovery =
          isTarget ? recoveryDeducted : (existing?.recoveryDeducted ?? 0.0);
      final cash = isTarget ? cashRepaid : (existing?.cashRepaid ?? 0.0);
      final waiver = isTarget ? waiverAmount : (existing?.waiverAmount ?? 0.0);
      final rate = isTarget
          ? annualInterestRate
          : (existing?.interestRateApplied ?? loan.annualInterestRate);
      final skip = isTarget ? skipInterest : (existing?.interestSkipped ?? false);
      final note = isTarget ? remarks : (existing?.remarks ?? '');

      final computed = LoanMonthEntry.compute(
        loanId: loan.loanId,
        storeId: store.storeId,
        uid: loan.uid,
        monthKey: m,
        openingBalance: runningOpening,
        topUpAdded: topUp,
        recoveryDeducted: recovery,
        cashRepaid: cash,
        waiverAmount: waiver,
        annualInterestRate: rate,
        skipInterest: skip,
        remarks: note,
        isLocked: (isTarget && lockEntry != null) ? lockEntry : entryLocked,
      );

      batch.set(ledgerCol.doc(computed.entryId), computed.toMap());
      _syncLoanRecoveryTx(
        batch: batch,
        store: store,
        loan: loan,
        entry: computed,
        loggedBy: loggedBy,
      );

      cumulativeTopUps += computed.topUpAdded;
      runningOpening = computed.closingBalance;
      lastClosing = computed.closingBalance;
    }

    final finalStatus = lastClosing <= 0
        ? 'closed'
        : (loan.status == 'closed' ? 'active' : loan.status);

    batch.set(
      _db
          .collection('stores')
          .doc(store.storeId)
          .collection('advance_loans')
          .doc(loan.loanId),
      {
        if (cumulativeTopUps > 0) 'principalAmount': cumulativeTopUps,
        'status': finalStatus,
      },
      SetOptions(merge: true),
    );

    await batch.commit();
  }

  Future<void> closeLoanWithWaiver({
    required StoreModel store,
    required AdvanceLoanModel loan,
    required String monthKey,
    required double waiverAmount,
    required double additionalCashRepaid,
    required String remarks,
    required String loggedBy,
  }) async {
    final ledgerRef = _db
        .collection('stores')
        .doc(store.storeId)
        .collection('loan_ledger')
        .doc('${loan.loanId}_$monthKey');
    final snap = await ledgerRef.get();
    final existing = snap.exists ? LoanMonthEntry.fromDoc(snap) : null;

    await upsertLoanMonthEntry(
      store: store,
      loan: loan,
      monthKey: monthKey,
      topUpAdded: existing?.topUpAdded ?? 0.0,
      recoveryDeducted: existing?.recoveryDeducted ?? 0.0,
      cashRepaid: (existing?.cashRepaid ?? 0.0) +
          (additionalCashRepaid < 0 ? 0.0 : additionalCashRepaid),
      waiverAmount: (existing?.waiverAmount ?? 0.0) +
          (waiverAmount < 0 ? 0.0 : waiverAmount),
      annualInterestRate: 0.0,
      skipInterest: true,
      remarks: remarks.isNotEmpty
          ? remarks
          : (existing?.remarks.isNotEmpty == true
              ? existing!.remarks
              : 'Final settlement waiver'),
      loggedBy: loggedBy,
    );
  }

  void _syncLoanRecoveryTx({
    required WriteBatch batch,
    required StoreModel store,
    required AdvanceLoanModel loan,
    required LoanMonthEntry entry,
    required String loggedBy,
  }) {
    final txRef = _db
        .collection('stores')
        .doc(store.storeId)
        .collection('transactions')
        .doc(loanRecoveryTxId(loan.loanId, entry.monthKey));

    if (entry.recoveryDeducted <= 0) {
      batch.delete(txRef);
      return;
    }

    final tx = StaffTransactionModel(
      txId: txRef.id,
      storeId: store.storeId,
      uid: loan.uid,
      employeeName: loan.employeeName,
      type: 'deduction',
      amount: entry.recoveryDeducted,
      date: '${entry.monthKey}-28',
      monthKey: entry.monthKey,
      remarks: entry.remarks.isNotEmpty
          ? 'Loan deduction: ${entry.remarks}'
          : 'Loan deduction (${loan.loanId})',
      loggedBy: loggedBy,
    );
    batch.set(txRef, tx.toMap());
  }

  DateTime _parseDate(String dateKey, DateTime fallback) {
    final parts = dateKey.split('-');
    if (parts.length != 3) return fallback;
    return DateTime(
      int.tryParse(parts[0]) ?? fallback.year,
      int.tryParse(parts[1]) ?? fallback.month,
      int.tryParse(parts[2]) ?? fallback.day,
    );
  }

  String? _normalizeDateKey(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) return null;
    return AttendanceService.formatDateKey(parsed);
  }

  DateTime _normalizeEnd(DateTime start, int hour, int minute) {
    var dt = DateTime(start.year, start.month, start.day, hour, minute);
    if (!dt.isAfter(start)) {
      dt = dt.add(const Duration(days: 1));
    }
    return dt;
  }

  int _resolveDivisorDays(StoreModel store, EmployeeModel emp, String monthKey) {
    if (emp.payrollDivisorOverride != null && emp.payrollDivisorOverride! > 0) {
      return emp.payrollDivisorOverride!;
    }
    final parts = monthKey.split('-');
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final month = int.tryParse(parts[1]) ?? DateTime.now().month;
    final daysInMonth = DateTime(year, month + 1, 0).day;

    if (store.payrollDivisorMode == 'calendar_days') return daysInMonth;
    if (store.payrollDivisorMode == 'working_days') {
      int offs = 0;
      if (emp.weeklyPaidOffDay >= 1 && emp.weeklyPaidOffDay <= 7) {
        for (int d = 1; d <= daysInMonth; d++) {
          if (DateTime(year, month, d).weekday == emp.weeklyPaidOffDay) offs++;
        }
      }
      return (daysInMonth - offs).clamp(1, 31);
    }
    return 30;
  }

  bool _isOvertimeApproved(AttendanceModel att) {
    return att.overtimeMinutes > 0 && att.pendingOvertimeMinutes == 0;
  }

  bool _isOnTimeDay(AttendanceModel att, ShiftModel? shift) {
    if (att.isManualOverride) return false;
    if (att.status != 'present') return false;
    if (att.punchInTime == null) return false;
    final shiftGrace = shift?.dailyGraceMinutes ?? 0;
    return att.lateMinutes <= shiftGrace;
  }

  int _effectiveGracePool({
    required StoreModel store,
    required EmployeeModel emp,
    required int presentDays,
    required int halfDays,
    required int bonusGraceMinutes,
  }) {
    final basePool = emp.monthlyGraceMinutes > 0
        ? emp.monthlyGraceMinutes
        : store.defaultMonthlyGraceMinutes;
    final attendedEquivalent = presentDays + (halfDays * 0.5);
    final minDays = store.minDaysForFullGracePool.clamp(1, 31);

    if (attendedEquivalent < minDays) return 0;
    return basePool + bonusGraceMinutes;
  }

  MonthlyPayslipSummary calculateEmployeePayroll({
    required StoreModel store,
    required EmployeeModel emp,
    required ShiftModel? shift,
    required String monthKey,
    required List<AttendanceModel> allAttendance,
    required List<StaffTransactionModel> allTransactions,
    required DayOverrideMap dayOverrides,
    bool isMonthLocked = false,
  }) {
    final standardShiftHours = shift?.durationHours ?? 11.0;
    final minFullHours = shift?.minFullDayHours ?? 9.5;
    final minHalfHours = shift?.minHalfDayHours ?? 4.5;
    final divisorDays = _resolveDivisorDays(store, emp, monthKey);
    final perDayRate =
        divisorDays > 0 ? emp.monthlyBaseSalary / divisorDays : 0.0;
    final hourlyBaseRate =
        standardShiftHours > 0 ? perDayRate / standardShiftHours : 0.0;

    final isWorkingDaysMode = store.payrollDivisorMode == 'working_days' &&
        (emp.payrollDivisorOverride == null ||
            emp.payrollDivisorOverride! <= 0);

    final empAtt = allAttendance.where((a) => a.uid == emp.uid).toList();
    final empTx = allTransactions.where((t) => t.uid == emp.uid).toList();

    final now = DateTime.now();
    final todayStr = AttendanceService.formatDateKey(now);
    final currentMonthKey = formatMonthKey(now);
    final isCurrentMonth = monthKey == currentMonthKey;

    final normalizedJoinDate = _normalizeDateKey(emp.joinDate);
    final hasJoinDate = normalizedJoinDate != null;
    final effectiveJoinDate = normalizedJoinDate ?? todayStr;
    final normalizedLastWorkingDate = _normalizeDateKey(emp.lastWorkingDate);

    int presentDays = 0;
    int halfDays = 0;
    int explicitPaidOffs = 0;
    int approvedLeaves = 0;
    int absentDays = 0;
    int onTimeDays = 0;
    int totalLateMins = 0;
    int totalEarlyMins = 0;
    int totalBreakMins = 0;
    int approvedOtMins = 0;
    int missingPunchOutCount = 0;
    double regularWorkedHours = 0.0;
    double subHalfHourlyCreditHours = 0.0;
    double shopOverrideCreditHours = 0.0;
    double weeklyOffExtraHours = 0.0;

    final creditedOffDates = <String>{};
    final recordedDates = <String>{};
    final absentDates = <String>{};

    for (final a in empAtt) {
      if (hasJoinDate && a.date.compareTo(effectiveJoinDate) < 0) continue;
      if (normalizedLastWorkingDate != null &&
          a.date.compareTo(normalizedLastWorkingDate) > 0) {
        continue;
      }

      recordedDates.add(a.date);
      final dayDate = _parseDate(a.date, now);
      final isScheduledWeeklyOff = emp.weeklyPaidOffDay >= 1 &&
          emp.weeklyPaidOffDay <= 7 &&
          dayDate.weekday == emp.weeklyPaidOffDay;

      final override = dayOverrides[a.date];
      final ovType = override?['type']?.toString();
      final hasLateOpen = override?['hasLateOpen'] == true;
      final openHour = (override?['actualOpenHour'] as num?)?.toInt();
      final openMinute = (override?['actualOpenMinute'] as num?)?.toInt() ?? 0;
      final hasCustomClose = override?['hasCustomClose'] == true;
      final closeHour = (override?['actualCloseHour'] as num?)?.toInt();
      final closeMinute =
          (override?['actualCloseMinute'] as num?)?.toInt() ?? 0;

      final shiftStart = DateTime(
        dayDate.year,
        dayDate.month,
        dayDate.day,
        shift?.startHour ?? 10,
        shift?.startMinute ?? 0,
      );
      final shiftEnd = _normalizeEnd(
        shiftStart,
        shift?.endHour ?? 21,
        shift?.endMinute ?? 0,
      );
      final effectiveOpen = (hasLateOpen && openHour != null)
          ? DateTime(
              dayDate.year,
              dayDate.month,
              dayDate.day,
              openHour,
              openMinute,
            )
          : shiftStart;
      final effectiveClose = (hasCustomClose && closeHour != null)
          ? _normalizeEnd(
              DateTime(dayDate.year, dayDate.month, dayDate.day),
              closeHour,
              closeMinute,
            )
          : shiftEnd;

      if (a.date == todayStr &&
          (a.isClockedIn || now.isBefore(effectiveClose))) {
        continue;
      }

      if (_isOvertimeApproved(a)) {
        approvedOtMins += a.overtimeMinutes;
      }

      double dayNetHours = a.workedHours;
      if (a.punchInTime != null && a.punchOutTime != null) {
        final payableStart = a.punchInTime!.isBefore(effectiveOpen)
            ? effectiveOpen
            : a.punchInTime!;
        final rawMins = a.punchOutTime!.difference(payableStart).inMinutes -
            a.breakMinutes;
        dayNetHours = rawMins.clamp(0, 1440) / 60.0;
      } else if (a.isClockedIn && a.punchInTime != null) {
        missingPunchOutCount++;
        final closeTarget = DateTime(
          dayDate.year,
          dayDate.month,
          dayDate.day,
          store.autoCloseHour,
          store.autoCloseMinute,
        );
        final autoClose =
            closeTarget.isAfter(a.punchInTime!) ? closeTarget : effectiveClose;
        final payableStart = a.punchInTime!.isBefore(effectiveOpen)
            ? effectiveOpen
            : a.punchInTime!;
        dayNetHours = (autoClose.difference(payableStart).inMinutes -
                    a.breakMinutes)
                .clamp(0, 1440) /
            60.0;
      }

      if (override != null && shift != null && ovType == 'holiday') {
        shopOverrideCreditHours += standardShiftHours;
        creditedOffDates.add(a.date);
      }

      final hasCustomShopWindow =
          override != null && (hasLateOpen || hasCustomClose);

      if (isScheduledWeeklyOff &&
          (a.status == 'present' || a.status == 'half_day') &&
          dayNetHours > 0) {
        weeklyOffExtraHours += dayNetHours;
      } else {
        switch (a.status) {
          case 'paid_off':
            explicitPaidOffs++;
            creditedOffDates.add(a.date);
            break;
          case 'leave':
            approvedLeaves++;
            break;
          case 'absent':
            absentDays++;
            absentDates.add(a.date);
            break;
          case 'half_day':
            halfDays++;
            regularWorkedHours += dayNetHours;
            totalBreakMins += a.breakMinutes;
            break;
          case 'present':
          default:
            if (a.isManualOverride || hasCustomShopWindow) {
              presentDays++;
              regularWorkedHours += dayNetHours;
              totalLateMins += a.lateMinutes;
              totalEarlyMins += a.earlyLeaveMinutes;
              totalBreakMins += a.breakMinutes;
              if (_isOnTimeDay(a, shift)) onTimeDays++;
            } else if (dayNetHours >= minFullHours) {
              presentDays++;
              regularWorkedHours += dayNetHours;
              totalLateMins += a.lateMinutes;
              totalEarlyMins += a.earlyLeaveMinutes;
              totalBreakMins += a.breakMinutes;
              if (_isOnTimeDay(a, shift)) onTimeDays++;
            } else if (dayNetHours >= minHalfHours) {
              halfDays++;
              regularWorkedHours += dayNetHours;
              totalBreakMins += a.breakMinutes;
            } else if (dayNetHours > 0) {
              subHalfHourlyCreditHours += dayNetHours;
              totalBreakMins += a.breakMinutes;
            } else {
              absentDays++;
              absentDates.add(a.date);
            }
            break;
        }
      }
    }

    final parts = monthKey.split('-');
    final year = int.tryParse(parts[0]) ?? now.year;
    final month = int.tryParse(parts[1]) ?? now.month;
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final lastDayToCount = isCurrentMonth ? now.day : daysInMonth;

    final monthStartKey =
        '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-01';
    final monthEndKey =
        '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${daysInMonth.toString().padLeft(2, '0')}';
    final isFullTenureMonth = hasJoinDate &&
        effectiveJoinDate.compareTo(monthStartKey) <= 0 &&
        (normalizedLastWorkingDate == null ||
            normalizedLastWorkingDate.compareTo(monthEndKey) >= 0);

    final attendedEquivalent = presentDays + (halfDays * 0.5);
    final hasWorkedOrLeave =
        attendedEquivalent > 0 || explicitPaidOffs > 0 || approvedLeaves > 0;

    int autoWeeklyOffCount = 0;
    int autoHolidayCount = 0;

    for (int d = 1; d <= lastDayToCount; d++) {
      final dt = DateTime(year, month, d);
      final dateStr =
          '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';

      if (hasJoinDate && dateStr.compareTo(effectiveJoinDate) < 0) continue;
      if (!hasJoinDate && empAtt.isEmpty) continue;
      if (normalizedLastWorkingDate != null &&
          dateStr.compareTo(normalizedLastWorkingDate) > 0) {
        continue;
      }
      if (creditedOffDates.contains(dateStr)) continue;

      final isWeeklyOff = emp.weeklyPaidOffDay >= 1 &&
          emp.weeklyPaidOffDay <= 7 &&
          dt.weekday == emp.weeklyPaidOffDay;
      final isHoliday = dayOverrides[dateStr]?['type']?.toString() == 'holiday';

      final prevKey = AttendanceService.formatDateKey(
        dt.subtract(const Duration(days: 1)),
      );
      final nextKey = AttendanceService.formatDateKey(
        dt.add(const Duration(days: 1)),
      );
      final sandwichedByAbsent =
          absentDates.contains(prevKey) && absentDates.contains(nextKey);

      if (isWeeklyOff) {
        if (isWorkingDaysMode) continue;

        if (!sandwichedByAbsent && !absentDates.contains(dateStr)) {
          autoWeeklyOffCount++;
          creditedOffDates.add(dateStr);
        }
      } else if (isHoliday && !recordedDates.contains(dateStr)) {
        if (hasWorkedOrLeave && !sandwichedByAbsent) {
          autoHolidayCount++;
          creditedOffDates.add(dateStr);
        }
      }
    }

    // For 30-day / calendar-day divisors: require >= 3 worked day-equivalents
    // before unlocking weekly offs, capped at ceil(attended / 5).
    int effectiveAutoWeeklyOffs = 0;
    if (!isWorkingDaysMode && attendedEquivalent >= 3.0) {
      final earnedOffCap = (attendedEquivalent / 5.0).ceil();
      effectiveAutoWeeklyOffs = autoWeeklyOffCount < earnedOffCap
          ? autoWeeklyOffCount
          : earnedOffCap;
    }

    final totalPaidOffs =
        explicitPaidOffs + effectiveAutoWeeklyOffs + autoHolidayCount;
    final rawPayableDays = attendedEquivalent + totalPaidOffs + approvedLeaves;
    final payableDays =
        rawPayableDays > divisorDays ? divisorDays.toDouble() : rawPayableDays;

    final milestoneUnlocked = store.punctualityRewardEnabled &&
        store.punctualityRewardMode != 'none' &&
        onTimeDays >= store.punctualityStreakDays.clamp(1, 31);

    final bonusGraceMinutes =
        (milestoneUnlocked && store.punctualityRewardMode == 'grace_minutes')
            ? store.punctualityRewardValue.round()
            : 0;
    final milestoneBonusInr =
        (milestoneUnlocked && store.punctualityRewardMode == 'inr_per_day')
            ? (store.punctualityRewardValue * store.punctualityStreakDays)
                .roundToDouble()
            : 0.0;

    final poolUsedMins = totalLateMins + totalEarlyMins + totalBreakMins;
    final effectivePool = _effectiveGracePool(
      store: store,
      emp: emp,
      presentDays: presentDays,
      halfDays: halfDays,
      bonusGraceMinutes: bonusGraceMinutes,
    );
    final chargeableShortfallMins =
        (poolUsedMins - effectivePool).clamp(0, 100000);

    // Deduction-based fixed-30 only applies to completed/locked full-tenure
    // months with active attendance; open current months use earned accrual.
    final unearnedWeeklyOffs =
        (autoWeeklyOffCount - effectiveAutoWeeklyOffs).clamp(0, 31);
    final useDeductionBase = store.payrollDivisorMode == 'fixed_30' &&
        isFullTenureMonth &&
        hasWorkedOrLeave &&
        (!isCurrentMonth || isMonthLocked);
    final exactBasePay = !hasWorkedOrLeave
        ? (subHalfHourlyCreditHours * hourlyBaseRate)
        : useDeductionBase
            ? ((emp.monthlyBaseSalary -
                        ((absentDays + unearnedWeeklyOffs + (halfDays * 0.5)) *
                            perDayRate))
                    .clamp(0.0, emp.monthlyBaseSalary)) +
                (subHalfHourlyCreditHours * hourlyBaseRate)
            : (payableDays * perDayRate) +
                (subHalfHourlyCreditHours * hourlyBaseRate);
    final cappedBasePay = exactBasePay.clamp(0.0, emp.monthlyBaseSalary);
    final exactWeeklyOffExtraPay =
        weeklyOffExtraHours * hourlyBaseRate * store.extraPayMultiplier;
    final exactOvertimePay = (approvedOtMins / 60.0) * hourlyBaseRate;

    double bonusTotal = milestoneBonusInr;
    double advanceTotal = 0.0;
    double deductionTotal = 0.0;

    for (final t in empTx) {
      if (t.type == 'bonus') {
        bonusTotal += t.amount;
      } else if (t.type == 'advance') {
        advanceTotal += t.amount;
      } else if (t.type == 'deduction') {
        deductionTotal += t.amount;
      } else if (t.type == 'adjustment') {
        if (t.amount >= 0) {
          bonusTotal += t.amount;
        } else {
          deductionTotal += t.amount.abs();
        }
      }
    }

    final earnedBasePay = cappedBasePay.roundToDouble();
    final weeklyOffExtraPay = exactWeeklyOffExtraPay.roundToDouble();
    final overtimePay = exactOvertimePay.roundToDouble();

    final shortfallPenalty =
        (isMonthLocked && store.deductExcessGraceOnLock)
            ? ((chargeableShortfallMins / 60.0) * hourlyBaseRate)
                .roundToDouble()
            : 0.0;

    final netPayable = (earnedBasePay +
            weeklyOffExtraPay +
            overtimePay +
            bonusTotal -
            shortfallPenalty -
            advanceTotal -
            deductionTotal)
        .roundToDouble();

    return MonthlyPayslipSummary(
      uid: emp.uid,
      employeeName: emp.fullName,
      username: emp.username,
      role: emp.role,
      isTestAccount: emp.isTestAccount,
      monthKey: monthKey,
      payrollModeUsed: 'monthly',
      monthlyBaseSalary: emp.monthlyBaseSalary,
      divisorDays: divisorDays,
      perDayRate: double.parse(perDayRate.toStringAsFixed(2)),
      hourlyBaseRate: double.parse(hourlyBaseRate.toStringAsFixed(2)),
      otHourlyRate: double.parse(hourlyBaseRate.toStringAsFixed(2)),
      presentDays: presentDays,
      halfDays: halfDays,
      paidOffDays: totalPaidOffs,
      approvedLeaveDays: approvedLeaves,
      absentDays: absentDays,
      payableDays: payableDays,
      totalNetWorkedHours: double.parse(
        (regularWorkedHours + weeklyOffExtraHours + subHalfHourlyCreditHours)
            .toStringAsFixed(1),
      ),
      shopOverrideCreditedHours: double.parse(
        shopOverrideCreditHours.toStringAsFixed(1),
      ),
      weeklyOffExtraHours: double.parse(
        weeklyOffExtraHours.toStringAsFixed(1),
      ),
      missingPunchOutCount: missingPunchOutCount,
      totalLateMinutes: totalLateMins,
      totalEarlyLeaveMinutes: totalEarlyMins,
      graceMinutesAllowed: effectivePool,
      chargeableShortfallMinutes: chargeableShortfallMins,
      totalOvertimeMinutes: approvedOtMins,
      earnedBasePay: earnedBasePay,
      weeklyOffExtraPay: weeklyOffExtraPay,
      overtimePay: overtimePay,
      bonusTotal: bonusTotal,
      shortfallPenalty: shortfallPenalty,
      advanceTotal: advanceTotal,
      deductionTotal: deductionTotal,
      netPayable: netPayable,
      isLockedSnapshot: isMonthLocked,
    );
  }

  Future<void> printMasterMonthlyRegisterPdf({
    required StoreModel store,
    required String monthKey,
    required List<MonthlyPayslipSummary> slips,
  }) async {
    final doc = pw.Document();
    double sumBase = 0,
        sumExtra = 0,
        sumBonus = 0,
        sumDed = 0,
        sumAdv = 0,
        sumNet = 0;
    for (final s in slips) {
      sumBase += s.earnedBasePay;
      sumExtra += s.overtimePay + s.weeklyOffExtraPay;
      sumBonus += s.bonusTotal;
      sumDed += s.deductionTotal + s.shortfallPenalty;
      sumAdv += s.advanceTotal;
      sumNet += s.netPayable;
    }

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(22),
        build: (pw.Context ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: PdfColors.teal900,
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    '${store.storeName.toUpperCase()} — MONTHLY PAYROLL REGISTER',
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 13,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    'Month: $monthKey',
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 10),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 8.5,
                color: PdfColors.white,
              ),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.teal800),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              headers: const [
                'Staff Name',
                'Pres',
                'Half',
                'Offs',
                'Absent',
                'Net Hrs',
                'OT Mins',
                'Base Earned',
                'OT + Off',
                'Bonus/Adj+',
                'Ded/Pool-',
                'Advance',
                'Net Payable',
              ],
              data: [
                for (final s in slips)
                  [
                    s.employeeName,
                    '${s.presentDays}',
                    '${s.halfDays}',
                    '${s.paidOffDays}',
                    '${s.absentDays}',
                    '${s.totalNetWorkedHours.toStringAsFixed(1)}h',
                    '${s.totalOvertimeMinutes}m',
                    s.earnedBasePay.toStringAsFixed(0),
                    (s.overtimePay + s.weeklyOffExtraPay).toStringAsFixed(0),
                    s.bonusTotal.toStringAsFixed(0),
                    (s.deductionTotal + s.shortfallPenalty).toStringAsFixed(0),
                    s.advanceTotal.toStringAsFixed(0),
                    'Rs. ${s.netPayable.toStringAsFixed(0)}',
                  ],
                [
                  'TOTAL (${slips.length})',
                  '-',
                  '-',
                  '-',
                  '-',
                  '-',
                  '-',
                  sumBase.toStringAsFixed(0),
                  sumExtra.toStringAsFixed(0),
                  sumBonus.toStringAsFixed(0),
                  sumDed.toStringAsFixed(0),
                  sumAdv.toStringAsFixed(0),
                  'Rs. ${sumNet.toStringAsFixed(0)}',
                ],
              ],
            ),
          ],
        ),
      ),
    );

    await Printing.layoutPdf(
      name: '${store.storeCode}_Master_Payroll_$monthKey.pdf',
      onLayout: (PdfPageFormat format) async => doc.save(),
    );
  }

  Future<void> shareMonthlyCsvExport({
    required StoreModel store,
    required String monthKey,
    required List<MonthlyPayslipSummary> slips,
  }) async {
    final buf = StringBuffer()
      ..writeln(
        'Staff Name,Username,Role,Base Salary,Present Days,Half Days,Paid Offs,Leaves,Absent,Net Worked Hours,Late Mins,Early Out Mins,Grace Pool Allowed,Excess Grace Mins,Approved OT Mins,Base Earned,Weekly Off Extra Pay,OT Pay,Bonus & Positive Adj,Pool Penalty,Deductions & Negative Adj,Advances,Net Payable',
      );
    for (final s in slips) {
      final safeName = '"${s.employeeName.replaceAll('"', '""')}"';
      buf.writeln(
        '$safeName,${s.username},${s.role},${s.monthlyBaseSalary.toStringAsFixed(0)},${s.presentDays},${s.halfDays},${s.paidOffDays},${s.approvedLeaveDays},${s.absentDays},${s.totalNetWorkedHours.toStringAsFixed(1)},${s.totalLateMinutes},${s.totalEarlyLeaveMinutes},${s.graceMinutesAllowed},${s.chargeableShortfallMinutes},${s.totalOvertimeMinutes},${s.earnedBasePay.toStringAsFixed(0)},${s.weeklyOffExtraPay.toStringAsFixed(0)},${s.overtimePay.toStringAsFixed(0)},${s.bonusTotal.toStringAsFixed(0)},${s.shortfallPenalty.toStringAsFixed(0)},${s.deductionTotal.toStringAsFixed(0)},${s.advanceTotal.toStringAsFixed(0)},${s.netPayable.toStringAsFixed(0)}',
      );
    }

    downloadTextFile(
      content: buf.toString(),
      filename: '${store.storeCode}_Payroll_$monthKey.csv',
      mimeType: 'text/csv;charset=utf-8',
      includeUtf8Bom: true,
    );
  }

  Future<void> printOrDownloadPayslipPdf({
    required StoreModel store,
    required MonthlyPayslipSummary slip,
    required List<StaffTransactionModel> empTransactions,
  }) async {
    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (pw.Context ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.all(14),
              decoration: pw.BoxDecoration(
                color: PdfColors.teal900,
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    '${store.storeName.toUpperCase()} — SALARY SLIP',
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 15,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    'Month: ${slip.monthKey}',
                    style: const pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 12),
            pw.Text('Employee: ${slip.employeeName} (@${slip.username})'),
            pw.Text(
              'Present: ${slip.presentDays} • Half: ${slip.halfDays} • Offs: ${slip.paidOffDays} • Absent: ${slip.absentDays}',
            ),
            pw.Text(
              'Net Hrs: ${slip.totalNetWorkedHours.toStringAsFixed(1)}h • Approved OT: ${slip.totalOvertimeMinutes}m • Grace Pool: ${slip.graceMinutesAllowed}m',
            ),
            pw.SizedBox(height: 12),
            pw.TableHelper.fromTextArray(
              headers: const ['Component', 'Amount (Rs.)'],
              data: [
                ['Base Earned', slip.earnedBasePay.toStringAsFixed(0)],
                [
                  'Weekly Off Extra (1.0x)',
                  slip.weeklyOffExtraPay.toStringAsFixed(0)
                ],
                ['Overtime (1.0x)', slip.overtimePay.toStringAsFixed(0)],
                ['Bonus / Adj+', slip.bonusTotal.toStringAsFixed(0)],
                ['Pool Penalty', '-${slip.shortfallPenalty.toStringAsFixed(0)}'],
                ['Advances', '-${slip.advanceTotal.toStringAsFixed(0)}'],
                ['Deductions / Adj-', '-${slip.deductionTotal.toStringAsFixed(0)}'],
                ['Net Payable', slip.netPayable.toStringAsFixed(0)],
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Text(
              'Note: Multi-month loan balances and interest waivers are tracked separately in the Loan Statement PDF.',
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
            ),
          ],
        ),
      ),
    );

    await Printing.layoutPdf(
      name: 'Payslip_${slip.employeeName}_${slip.monthKey}.pdf',
      onLayout: (PdfPageFormat format) async => doc.save(),
    );
  }

  Future<void> printOrDownloadLoanStatementPdf({
    required StoreModel store,
    required AdvanceLoanModel loan,
    required List<LoanMonthEntry> ledger,
  }) async {
    final sorted = [...ledger]..sort((a, b) => a.monthKey.compareTo(b.monthKey));
    final closingBalance =
        sorted.isNotEmpty ? sorted.last.closingBalance : loan.principalAmount;
    final totalTopUps = sorted.fold<double>(0, (s, e) => s + e.topUpAdded);
    final totalRecovered =
        sorted.fold<double>(0, (s, e) => s + e.recoveryDeducted + e.cashRepaid);
    final totalWaived = sorted.fold<double>(0, (s, e) => s + e.waiverAmount);
    final totalInterest =
        sorted.fold<double>(0, (s, e) => s + e.interestCharged);

    final doc = pw.Document();
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(22),
        build: (pw.Context ctx) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: PdfColors.blueGrey900,
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    '${store.storeName.toUpperCase()} — STAFF LOAN / ADVANCE STATEMENT',
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 13,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    'Status: ${loan.status.toUpperCase()}',
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 10),
            pw.Text(
              'Employee: ${loan.employeeName} (@${loan.username}) • Default Rate: ${loan.annualInterestRate.toStringAsFixed(1)}% p.a. • Cumulative Principal: Rs. ${loan.principalAmount.toStringAsFixed(0)}',
              style: const pw.TextStyle(fontSize: 9.5),
            ),
            pw.Text(
              'Top-Ups: Rs. ${totalTopUps.toStringAsFixed(0)} • Recovered (Salary+Cash): Rs. ${totalRecovered.toStringAsFixed(0)} • Waived: Rs. ${totalWaived.toStringAsFixed(0)} • Interest: Rs. ${totalInterest.toStringAsFixed(0)} • Balance Due: Rs. ${closingBalance.toStringAsFixed(0)}',
              style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 10),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 8.5,
                color: PdfColors.white,
              ),
              headerDecoration:
                  const pw.BoxDecoration(color: PdfColors.blueGrey800),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              headers: const [
                'Month',
                'Opening',
                'Top-Up',
                'Salary Ded',
                'Cash Paid',
                'Waiver',
                'Rate / Int',
                'Closing',
                'Status',
              ],
              data: [
                for (final e in sorted)
                  [
                    e.monthKey,
                    e.openingBalance.toStringAsFixed(0),
                    e.topUpAdded.toStringAsFixed(0),
                    e.recoveryDeducted.toStringAsFixed(0),
                    e.cashRepaid.toStringAsFixed(0),
                    e.waiverAmount.toStringAsFixed(0),
                    e.interestSkipped
                        ? 'Waived (0)'
                        : '${e.interestRateApplied.toStringAsFixed(1)}% (${e.interestCharged.toStringAsFixed(0)})',
                    'Rs. ${e.closingBalance.toStringAsFixed(0)}',
                    e.isLocked ? 'Locked' : 'Open',
                  ],
              ],
            ),
          ],
        ),
      ),
    );

    await Printing.layoutPdf(
      name: 'Loan_Statement_${loan.username}_${loan.loanId}.pdf',
      onLayout: (PdfPageFormat format) async => doc.save(),
    );
  }
}
