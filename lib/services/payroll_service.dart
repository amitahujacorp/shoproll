import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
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

  Future<void> lockMonthPayroll({
    required String storeId,
    required String monthKey,
    required List<MonthlyPayslipSummary> slips,
    required String lockedBy,
  }) async {
    final slipMap = <String, dynamic>{for (final s in slips) s.uid: s.toMap()};
    await _db
        .collection('stores')
        .doc(storeId)
        .collection('payroll_snapshots')
        .doc(monthKey)
        .set({
      'monthKey': monthKey,
      'lockedBy': lockedBy,
      'lockedAt': FieldValue.serverTimestamp(),
      'slips': slipMap,
    });
  }

  Future<void> unlockMonthPayroll(String storeId, String monthKey) async {
    await _db
        .collection('stores')
        .doc(storeId)
        .collection('payroll_snapshots')
        .doc(monthKey)
        .delete();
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

  DateTime _parseDate(String dateKey, DateTime fallback) {
    final parts = dateKey.split('-');
    if (parts.length != 3) return fallback;
    return DateTime(
      int.tryParse(parts[0]) ?? fallback.year,
      int.tryParse(parts[1]) ?? fallback.month,
      int.tryParse(parts[2]) ?? fallback.day,
    );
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

    final empAtt = allAttendance.where((a) => a.uid == emp.uid).toList();
    final empTx = allTransactions.where((t) => t.uid == emp.uid).toList();

    final now = DateTime.now();
    final todayStr = AttendanceService.formatDateKey(now);
    final effectiveJoinDate =
        emp.joinDate.trim().isNotEmpty ? emp.joinDate.trim() : todayStr;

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
    final lastDayToCount = (year == now.year && month == now.month)
        ? now.day
        : DateTime(year, month + 1, 0).day;

    int autoOffAndHolidayCount = 0;

    for (int d = 1; d <= lastDayToCount; d++) {
      final dt = DateTime(year, month, d);
      final dateStr =
          '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';

      if (dateStr.compareTo(effectiveJoinDate) < 0) continue;
      if (emp.lastWorkingDate != null &&
          emp.lastWorkingDate!.isNotEmpty &&
          dateStr.compareTo(emp.lastWorkingDate!) > 0) {
        continue;
      }
      if (creditedOffDates.contains(dateStr)) continue;

      final isWeeklyOff = emp.weeklyPaidOffDay >= 1 &&
          emp.weeklyPaidOffDay <= 7 &&
          dt.weekday == emp.weeklyPaidOffDay;
      final isHoliday = dayOverrides[dateStr]?['type']?.toString() == 'holiday';

      if (isWeeklyOff) {
        final prevKey = AttendanceService.formatDateKey(
          dt.subtract(const Duration(days: 1)),
        );
        final nextKey = AttendanceService.formatDateKey(
          dt.add(const Duration(days: 1)),
        );
        final sandwichedByAbsent =
            absentDates.contains(prevKey) && absentDates.contains(nextKey);
        if (!sandwichedByAbsent && !absentDates.contains(dateStr)) {
          autoOffAndHolidayCount++;
          creditedOffDates.add(dateStr);
        }
      } else if (isHoliday && !recordedDates.contains(dateStr)) {
        autoOffAndHolidayCount++;
        creditedOffDates.add(dateStr);
      }
    }

    final totalPaidOffs = explicitPaidOffs + autoOffAndHolidayCount;
    final rawPayableDays =
        presentDays + (halfDays * 0.5) + totalPaidOffs + approvedLeaves;
    final payableDays =
        rawPayableDays > divisorDays ? divisorDays.toDouble() : rawPayableDays;

    // Live milestone check: unlocked once on-time days reach streak target.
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

    final exactBasePay = (payableDays * perDayRate) +
        (subHalfHourlyCreditHours * hourlyBaseRate);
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

    final earnedBasePay = exactBasePay.roundToDouble();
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
          ],
        ),
      ),
    );

    await Printing.layoutPdf(
      name: 'Payslip_${slip.employeeName}_${slip.monthKey}.pdf',
      onLayout: (PdfPageFormat format) async => doc.save(),
    );
  }
}
