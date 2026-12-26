import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/advance_loan_model.dart';
import '../models/attendance_model.dart';
import '../models/employee_model.dart';
import '../models/payroll_models.dart';
import '../models/store_model.dart';
import '../services/attendance_service.dart';
import '../services/locale_service.dart';
import '../services/payroll_service.dart';

class PayrollMonthRecordSheet {
  static const Color _teal = Color(0xFF0B5E58);
  static const Color _navy = Color(0xFF1E3A5F);

  static String _tr(String en, String hi) => appLocaleController.tr(en, hi);

  static String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  static String _friendlyStatus(String status) {
    switch (status.toLowerCase()) {
      case 'half_day':
        return _tr('Half Day', 'आधा दिन');
      case 'paid_off':
        return _tr('Paid Off', 'पेड छुट्टी');
      case 'present':
        return _tr('Present', 'उपस्थित');
      case 'absent':
        return _tr('Absent', 'अनुपस्थित');
      case 'leave':
        return _tr('Leave', 'मंज़ूर छुट्टी');
      default:
        return status.replaceAll('_', ' ');
    }
  }

  static Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'present':
        return const Color(0xFF0F766E);
      case 'half_day':
        return const Color(0xFFB45309);
      case 'absent':
        return const Color(0xFFB91C1C);
      case 'paid_off':
      case 'leave':
        return const Color(0xFF1D4ED8);
      default:
        return const Color(0xFF475569);
    }
  }

  static Color _txColor(String type, double amount) {
    switch (type.toLowerCase()) {
      case 'bonus':
        return const Color(0xFF0F766E);
      case 'advance':
        return const Color(0xFFB45309);
      case 'deduction':
        return const Color(0xFFB91C1C);
      case 'adjustment':
      default:
        return amount >= 0 ? const Color(0xFF0F766E) : const Color(0xFFB91C1C);
    }
  }

  static Widget _chip(String label, String value, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(
        '$label $value',
        style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }

  static String _buildWhatsAppSummary({
    required StoreModel store,
    required MonthlyPayslipSummary slip,
    required String monthKey,
    required int lateCount,
    required int lateMins,
    required int earlyCount,
    required int earlyMins,
  }) {
    final dedTotal = slip.deductionTotal + slip.shortfallPenalty;
    if (appLocaleController.isHindi) {
      return [
        '${store.storeName} - वेतन पर्ची ($monthKey)',
        'कर्मचारी: ${slip.employeeName} (@${slip.username})',
        'हाज़िरी: P ${slip.presentDays} | H ${slip.halfDays} | Off ${slip.paidOffDays} | Ab ${slip.absentDays}',
        'Net: ${slip.totalNetWorkedHours.toStringAsFixed(1)}h | Late In: ${lateCount}x (${lateMins}m) | Early Out: ${earlyCount}x (${earlyMins}m) | OT: ${slip.totalOvertimeMinutes}m',
        'बेस: Rs ${slip.earnedBasePay.toStringAsFixed(0)} | OT+Off: Rs ${(slip.overtimePay + slip.weeklyOffExtraPay).toStringAsFixed(0)}',
        'एडवांस: Rs ${slip.advanceTotal.toStringAsFixed(0)} | कटौती: Rs ${dedTotal.toStringAsFixed(0)}',
        'कुल देय (Net Payable): Rs ${slip.netPayable.toStringAsFixed(0)}',
      ].join('\n');
    }

    return [
      '${store.storeName} - Payslip ($monthKey)',
      'Staff: ${slip.employeeName} (@${slip.username})',
      'Attendance: P ${slip.presentDays} | H ${slip.halfDays} | Off ${slip.paidOffDays} | Ab ${slip.absentDays}',
      'Net: ${slip.totalNetWorkedHours.toStringAsFixed(1)}h | Late In: ${lateCount}x (${lateMins}m) | Early Out: ${earlyCount}x (${earlyMins}m) | OT: ${slip.totalOvertimeMinutes}m',
      'Base: Rs ${slip.earnedBasePay.toStringAsFixed(0)} | OT+Off: Rs ${(slip.overtimePay + slip.weeklyOffExtraPay).toStringAsFixed(0)}',
      'Adv: Rs ${slip.advanceTotal.toStringAsFixed(0)} | Ded: Rs ${dedTotal.toStringAsFixed(0)}',
      'Net Payable: Rs ${slip.netPayable.toStringAsFixed(0)}',
    ].join('\n');
  }

  static bool _hasLoanActivityInMonth({
    required bool isAdmin,
    required AdvanceLoanModel? loan,
    required String monthKey,
    required List<LoanMonthEntry> ledger,
  }) {
    if (!isAdmin || loan == null) return false;
    for (final e in ledger) {
      if (e.monthKey == monthKey) {
        final hadOps = e.topUpAdded > 0 ||
            e.recoveryDeducted > 0 ||
            e.cashRepaid > 0 ||
            e.waiverAmount > 0 ||
            e.interestCharged > 0;
        if (hadOps || e.closingBalance > 0) return true;
      }
    }
    if (loan.issueMonthKey == monthKey && loan.status != 'closed') return true;
    if (loan.status != 'closed' &&
        ledger.isNotEmpty &&
        ledger.last.closingBalance > 0) {
      return true;
    }
    return false;
  }

  static void _popThenRun(BuildContext sheetCtx, VoidCallback action) {
    final nav = Navigator.of(sheetCtx);
    if (nav.canPop()) {
      nav.pop();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      action();
    });
  }

  static Future<void> openIssueLoanOrTopUpDialog({
    required BuildContext context,
    required StoreModel store,
    required PayrollService payrollService,
    required EmployeeModel employee,
    required String monthKey,
    required AdvanceLoanModel? existingActiveLoan,
    required String loggedBy,
    required void Function(String msg, {bool isError}) onToast,
  }) async {
    final isTopUp =
        existingActiveLoan != null && existingActiveLoan.status != 'closed';
    final now = DateTime.now();
    final currentMonthKey = PayrollService.formatMonthKey(now);
    final defaultDate = monthKey == currentMonthKey
        ? AttendanceService.formatDateKey(now)
        : '$monthKey-01';

    final amountCtrl = TextEditingController();
    final rateCtrl = TextEditingController(
      text: isTopUp
          ? existingActiveLoan.annualInterestRate.toStringAsFixed(1)
          : '12.0',
    );
    final dateCtrl = TextEditingController(text: defaultDate);
    final reasonCtrl = TextEditingController();
    String? errorMsg;
    bool saving = false;

    await showDialog<void>(
      context: context,
      useRootNavigator: true,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setState) {
          final viewInsets = MediaQuery.viewInsetsOf(dCtx);
          return AnimatedPadding(
            duration: const Duration(milliseconds: 120),
            padding: EdgeInsets.only(bottom: viewInsets.bottom > 0 ? 8 : 0),
            child: AlertDialog(
              insetPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              contentPadding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              title: Text(
                isTopUp
                    ? _tr('Add Loan Top-Up', 'लोन टॉप-अप जोड़ें')
                    : _tr('Issue Staff Loan', 'नया स्टाफ़ लोन दें'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380, maxHeight: 360),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE6F4F1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          isTopUp
                              ? _tr(
                                  'Adds to ${employee.fullName}\'s active loan. Manual Deduct Loan only.',
                                  '${employee.fullName} के चालू लोन में जुड़ेगा।',
                                )
                              : _tr(
                                  'Creates a loan for ${employee.fullName}. Does not auto-deduct from salary.',
                                  '${employee.fullName} के लिए नया लोन बनेगा।',
                                ),
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: _teal,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: amountCtrl,
                        autofocus: true,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        onChanged: (_) => setState(() => errorMsg = null),
                        decoration: InputDecoration(
                          labelText: _tr('Loan Amount (₹)', 'लोन राशि (₹)'),
                          errorText: errorMsg,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: rateCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: _tr('Annual Interest Rate (% p.a.)',
                              'वार्षिक ब्याज दर (% p.a.)'),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: dateCtrl,
                        decoration: InputDecoration(
                          labelText: _tr(
                              'Issue Date (YYYY-MM-DD)', 'तारीख (YYYY-MM-DD)'),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: reasonCtrl,
                        decoration: InputDecoration(
                          labelText: _tr('Reason / Remarks', 'कारण / टिप्पणी'),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dCtx).pop(),
                  child: Text(_tr('Cancel', 'रद्द करें')),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: _teal),
                  onPressed: saving
                      ? null
                      : () async {
                          final amt =
                              double.tryParse(amountCtrl.text.trim()) ?? 0;
                          if (amt <= 0) {
                            setState(() => errorMsg = _tr(
                                'Enter a valid loan amount greater than 0.',
                                '0 से अधिक सही लोन राशि दर्ज करें।'));
                            return;
                          }
                          final rate =
                              double.tryParse(rateCtrl.text.trim()) ?? 0.0;
                          final dateStr = dateCtrl.text.trim().isNotEmpty
                              ? dateCtrl.text.trim()
                              : defaultDate;

                          setState(() => saving = true);
                          try {
                            await payrollService.createOrTopUpLoan(
                              store: store,
                              employee: employee,
                              amount: amt,
                              annualInterestRate: rate,
                              dateKey: dateStr,
                              reason: reasonCtrl.text.trim(),
                              loggedBy: loggedBy,
                              existingActiveLoan:
                                  isTopUp ? existingActiveLoan : null,
                            );
                            if (!dCtx.mounted) return;
                            Navigator.of(dCtx).pop();
                            onToast(
                              isTopUp
                                  ? _tr(
                                      'Added ₹${amt.toStringAsFixed(0)} loan top-up for ${employee.fullName}.',
                                      '${employee.fullName} के लोन में ₹${amt.toStringAsFixed(0)} जोड़े गए।',
                                    )
                                  : _tr(
                                      'Issued ₹${amt.toStringAsFixed(0)} loan to ${employee.fullName}.',
                                      '${employee.fullName} को ₹${amt.toStringAsFixed(0)} का लोन दिया गया।',
                                    ),
                            );
                          } catch (e) {
                            setState(() {
                              saving = false;
                              errorMsg = e.toString();
                            });
                          }
                        },
                  child: Text(
                    saving
                        ? _tr('Saving...', 'सेव हो रहा है...')
                        : (isTopUp
                            ? _tr('Add Top-Up', 'टॉप-अप जोड़ें')
                            : _tr('Issue Loan', 'लोन दें')),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static Future<void> openDeductFromSalaryDialog({
    required BuildContext context,
    required StoreModel store,
    required PayrollService payrollService,
    required AdvanceLoanModel loan,
    required String monthKey,
    required double preLoanNetSalary,
    required double currentMonthLoanDeduction,
    required double availableLoanBalance,
    required String loggedBy,
    required void Function(String msg, {bool isError}) onToast,
  }) async {
    final safeNetCap = preLoanNetSalary < 0 ? 0.0 : preLoanNetSalary;
    final safeLoanCap = availableLoanBalance < 0 ? 0.0 : availableLoanBalance;
    final maxDeductible = safeNetCap < safeLoanCap ? safeNetCap : safeLoanCap;

    final ctrl = TextEditingController(
      text: currentMonthLoanDeduction > 0
          ? currentMonthLoanDeduction.toStringAsFixed(0)
          : '',
    );
    String? errorMsg;
    bool saving = false;

    await showDialog<void>(
      context: context,
      useRootNavigator: true,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setState) {
          final parsed = double.tryParse(ctrl.text.trim()) ?? 0.0;
          return AlertDialog(
            title: Text(
              _tr('Deduct Loan from Salary', 'वेतन से लोन कटौती'),
              style: const TextStyle(fontSize: 16),
            ),
            content: SizedBox(
              width: 380,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE6F4F1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _tr(
                              'Available Net Salary (before loan): ₹${safeNetCap.toStringAsFixed(0)}',
                              'उपलब्ध शुद्ध वेतन (लोन से पहले): ₹${safeNetCap.toStringAsFixed(0)}',
                            ),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: _teal,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _tr(
                              'Loan Balance Available: ₹${safeLoanCap.toStringAsFixed(0)} • Max Allowed: ₹${maxDeductible.toStringAsFixed(0)}',
                              'लोन शेष: ₹${safeLoanCap.toStringAsFixed(0)} • अधिकतम कटौती: ₹${maxDeductible.toStringAsFixed(0)}',
                            ),
                            style:
                                const TextStyle(fontSize: 11.5, color: _navy),
                          ),
                        ],
                      ),
                    ),
                    if (currentMonthLoanDeduction > 0) ...[
                      const SizedBox(height: 8),
                      Text(
                        _tr(
                          'Already deducted ₹${currentMonthLoanDeduction.toStringAsFixed(0)} for $monthKey. Applying replaces it.',
                          '$monthKey में पहले से ₹${currentMonthLoanDeduction.toStringAsFixed(0)} कटे हैं।',
                        ),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFFB45309),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: ctrl,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() => errorMsg = null),
                      decoration: InputDecoration(
                        labelText:
                            _tr('Amount to Deduct (₹)', 'काटने की राशि (₹)'),
                        errorText: errorMsg,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      children: [
                        ActionChip(
                          label:
                              Text('Max ₹${maxDeductible.toStringAsFixed(0)}'),
                          onPressed: () => setState(() {
                            ctrl.text = maxDeductible.toStringAsFixed(0);
                            errorMsg = null;
                          }),
                        ),
                        ActionChip(
                          label: Text(_tr('Clear (₹0)', 'हटाएं (₹0)')),
                          onPressed: () => setState(() {
                            ctrl.text = '0';
                            errorMsg = null;
                          }),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dCtx).pop(),
                child: Text(_tr('Cancel', 'रद्द करें')),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _teal),
                onPressed: saving
                    ? null
                    : () async {
                        if (parsed < 0) {
                          setState(() => errorMsg = _tr(
                              'Amount cannot be negative.',
                              'राशि ऋणात्मक नहीं हो सकती।'));
                          return;
                        }
                        if (parsed > maxDeductible) {
                          setState(() => errorMsg = _tr(
                              'Cannot exceed ₹${maxDeductible.toStringAsFixed(0)}.',
                              '₹${maxDeductible.toStringAsFixed(0)} से अधिक नहीं काट सकते।'));
                          return;
                        }
                        setState(() => saving = true);
                        try {
                          await payrollService.applySalaryLoanDeduction(
                            store: store,
                            loan: loan,
                            monthKey: monthKey,
                            deductAmount: parsed,
                            maxAllowedFromSalary: maxDeductible,
                            loggedBy: loggedBy,
                          );
                          if (!dCtx.mounted) return;
                          Navigator.of(dCtx).pop();
                          onToast(
                            parsed > 0
                                ? _tr(
                                    'Deducted ₹${parsed.toStringAsFixed(0)} from $monthKey salary.',
                                    '$monthKey के वेतन से ₹${parsed.toStringAsFixed(0)} काटे गए।',
                                  )
                                : _tr(
                                    'Cleared loan salary deduction for $monthKey.',
                                    '$monthKey की लोन वेतन कटौती हटाई गई।',
                                  ),
                          );
                        } catch (e) {
                          setState(() {
                            saving = false;
                            errorMsg = e.toString();
                          });
                        }
                      },
                child: Text(saving
                    ? _tr('Saving...', 'सेव हो रहा है...')
                    : _tr('Apply Deduction', 'कटौती लागू करें')),
              ),
            ],
          );
        },
      ),
    );
  }

  static void show({
    required BuildContext context,
    required StoreModel store,
    required PayrollService payrollService,
    required String loggedBy,
    required bool canLogTx,
    required bool isAdmin,
    required EmployeeModel emp,
    required MonthlyPayslipSummary slip,
    required String monthKey,
    required bool isMonthLocked,
    AdvanceLoanModel? activeLoan,
    required List<AttendanceModel> empAttendance,
    required List<StaffTransactionModel> empTransactions,
    required VoidCallback onAddEntry,
    required void Function(String msg, {bool isError}) onToast,
  }) {
    final visibleLoan = isAdmin ? activeLoan : null;
    final sortedAtt = [...empAttendance]
      ..sort((a, b) => b.date.compareTo(a.date));

    final lateCount = sortedAtt.where((a) => a.lateMinutes > 0).length;
    final lateMinsTotal =
        sortedAtt.fold<int>(0, (sum, a) => sum + a.lateMinutes);
    final earlyCount = sortedAtt.where((a) => a.earlyLeaveMinutes > 0).length;
    final earlyMinsTotal =
        sortedAtt.fold<int>(0, (sum, a) => sum + a.earlyLeaveMinutes);
    final breakMinsTotal =
        sortedAtt.fold<int>(0, (sum, a) => sum + a.breakMinutes);

    final poolUsed = lateMinsTotal + earlyMinsTotal + breakMinsTotal;
    final attendedEquivalent = slip.presentDays + (slip.halfDays * 0.5);
    final minDays = store.minDaysForFullGracePool.clamp(1, 31);
    final isPoolUnlocked = attendedEquivalent >= minDays;
    final daysRemainingToUnlock =
        (minDays - attendedEquivalent).clamp(0.0, 31.0);
    final graceLimit = slip.graceMinutesAllowed;
    final poolLeft = (graceLimit - poolUsed).clamp(0, graceLimit);
    final poolRatio =
        graceLimit > 0 ? (poolUsed / graceLimit).clamp(0.0, 1.0) : 0.0;
    final poolColor = !isPoolUnlocked
        ? Colors.white54
        : poolRatio >= 1.0
            ? const Color(0xFFB91C1C)
            : poolRatio >= 0.75
                ? const Color(0xFFB45309)
                : _teal;

    double currentMonthLoanDeduction = 0.0;
    if (visibleLoan != null) {
      final expectedTxId =
          PayrollService.loanRecoveryTxId(visibleLoan.loanId, monthKey);
      for (final t in empTransactions) {
        if (t.txId == expectedTxId) {
          currentMonthLoanDeduction = t.amount;
          break;
        }
      }
    }
    final preLoanNetSalary = slip.netPayable + currentMonthLoanDeduction;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFFF6FAF9),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StreamBuilder<List<LoanMonthEntry>>(
        stream: visibleLoan != null
            ? payrollService.streamLoanLedger(store.storeId, visibleLoan.loanId)
            : const Stream.empty(),
        initialData: const <LoanMonthEntry>[],
        builder: (ctx, ledgerSnap) {
          final ledger = ledgerSnap.data ?? const <LoanMonthEntry>[];
          final showLoanWindow = _hasLoanActivityInMonth(
            isAdmin: isAdmin,
            loan: visibleLoan,
            monthKey: monthKey,
            ledger: ledger,
          );

          return DefaultTabController(
            length: showLoanWindow ? 2 : 1,
            child: DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.88,
              minChildSize: 0.55,
              maxChildSize: 0.96,
              builder: (ctx, scrollCtrl) => Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: Colors.black26,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [_teal, _navy],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                backgroundColor: Colors.white24,
                                foregroundColor: Colors.white,
                                child: Text(
                                  _initials(emp.fullName),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      emp.fullName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(
                                      '@${emp.username} • $monthKey',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '₹${slip.netPayable.toStringAsFixed(0)}',
                                    maxLines: 1,
                                    softWrap: false,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    _tr('Net Pay', 'देय वेतन'),
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 10.5,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 4),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.close_rounded,
                                    color: Colors.white70),
                                onPressed: () => Navigator.of(ctx).pop(),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      _tr('Monthly Grace Pool',
                                          'मासिक ग्रेस पूल'),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Flexible(
                                      child: Text(
                                        isPoolUnlocked
                                            ? _tr(
                                                'Used ${poolUsed}m • Left ${poolLeft}m / ${graceLimit}m',
                                                'उपयोग ${poolUsed}m • बाक़ी ${poolLeft}m / ${graceLimit}m',
                                              )
                                            : _tr(
                                                'Need ${daysRemainingToUnlock % 1 == 0 ? daysRemainingToUnlock.toInt() : daysRemainingToUnlock.toStringAsFixed(1)}d (Used ${poolUsed}m)',
                                                '${daysRemainingToUnlock % 1 == 0 ? daysRemainingToUnlock.toInt() : daysRemainingToUnlock.toStringAsFixed(1)} दिन और',
                                              ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(99),
                                  child: LinearProgressIndicator(
                                    value: isPoolUnlocked
                                        ? poolRatio
                                        : (attendedEquivalent / minDays)
                                            .clamp(0.0, 1.0),
                                    minHeight: 7,
                                    backgroundColor: Colors.white24,
                                    valueColor:
                                        AlwaysStoppedAnimation<Color>(poolColor),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (showLoanWindow) ...[
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE6F4F1),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFB7DFD7)),
                        ),
                        child: TabBar(
                          dividerColor: Colors.transparent,
                          indicatorSize: TabBarIndicatorSize.tab,
                          indicator: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [_teal, _navy],
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          labelColor: Colors.white,
                          unselectedLabelColor: _navy,
                          labelStyle: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                          unselectedLabelStyle: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                          tabs: [
                            Tab(text: _tr('Payslip', 'वेतन पर्ची')),
                            Tab(text: _tr('Loan Ledger', 'लोन खाता')),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Expanded(
                      child: TabBarView(
                        children: [
                          _PayslipTab(
                            ctx: ctx,
                            scrollCtrl: scrollCtrl,
                            store: store,
                            payrollService: payrollService,
                            loggedBy: loggedBy,
                            canLogTx: canLogTx,
                            isAdmin: isAdmin,
                            emp: emp,
                            slip: slip,
                            monthKey: monthKey,
                            isMonthLocked: isMonthLocked,
                            rawActiveLoan: visibleLoan,
                            activeLoan: showLoanWindow ? visibleLoan : null,
                            ledger: ledger,
                            preLoanNetSalary: preLoanNetSalary,
                            currentMonthLoanDeduction:
                                currentMonthLoanDeduction,
                            lateCount: lateCount,
                            lateMinsTotal: lateMinsTotal,
                            earlyCount: earlyCount,
                            earlyMinsTotal: earlyMinsTotal,
                            sortedAtt: sortedAtt,
                            empTransactions: empTransactions,
                            onAddEntry: onAddEntry,
                            onToast: onToast,
                          ),
                          if (showLoanWindow && visibleLoan != null)
                            _LoanLedgerTab(
                              scrollCtrl: scrollCtrl,
                              store: store,
                              payrollService: payrollService,
                              emp: emp,
                              loan: visibleLoan,
                              ledger: ledger,
                              monthKey: monthKey,
                              isMonthLocked: isMonthLocked,
                              isAdmin: isAdmin,
                              loggedBy: loggedBy,
                              onToast: onToast,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PayslipTab extends StatelessWidget {
  final BuildContext ctx;
  final ScrollController scrollCtrl;
  final StoreModel store;
  final PayrollService payrollService;
  final String loggedBy;
  final bool canLogTx;
  final bool isAdmin;
  final EmployeeModel emp;
  final MonthlyPayslipSummary slip;
  final String monthKey;
  final bool isMonthLocked;
  final AdvanceLoanModel? rawActiveLoan;
  final AdvanceLoanModel? activeLoan;
  final List<LoanMonthEntry> ledger;
  final double preLoanNetSalary;
  final double currentMonthLoanDeduction;
  final int lateCount;
  final int lateMinsTotal;
  final int earlyCount;
  final int earlyMinsTotal;
  final List<AttendanceModel> sortedAtt;
  final List<StaffTransactionModel> empTransactions;
  final VoidCallback onAddEntry;
  final void Function(String msg, {bool isError}) onToast;

  static const Color _teal = Color(0xFF0B5E58);
  static const Color _navy = Color(0xFF1E3A5F);
  static const Color _surfaceBorder = Color(0xFFD6E2DF);

  const _PayslipTab({
    required this.ctx,
    required this.scrollCtrl,
    required this.store,
    required this.payrollService,
    required this.loggedBy,
    required this.canLogTx,
    required this.isAdmin,
    required this.emp,
    required this.slip,
    required this.monthKey,
    required this.isMonthLocked,
    required this.rawActiveLoan,
    required this.activeLoan,
    required this.ledger,
    required this.preLoanNetSalary,
    required this.currentMonthLoanDeduction,
    required this.lateCount,
    required this.lateMinsTotal,
    required this.earlyCount,
    required this.earlyMinsTotal,
    required this.sortedAtt,
    required this.empTransactions,
    required this.onAddEntry,
    required this.onToast,
  });

  String _tr(String en, String hi) => appLocaleController.tr(en, hi);

  @override
  Widget build(BuildContext context) {
    LoanMonthEntry? currentEntry;
    for (final e in ledger) {
      if (e.monthKey == monthKey) currentEntry = e;
    }
    final grossBalance = activeLoan == null
        ? 0.0
        : (currentEntry != null
            ? (currentEntry.openingBalance +
                    currentEntry.topUpAdded -
                    currentEntry.cashRepaid -
                    currentEntry.waiverAmount)
                .clamp(0.0, double.infinity)
            : (ledger.isNotEmpty
                ? ledger.last.closingBalance
                : activeLoan!.principalAmount));

    final hasOpenLoan =
        rawActiveLoan != null && rawActiveLoan!.status != 'closed';

    return ListView(
      controller: scrollCtrl,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            PayrollMonthRecordSheet._chip('P', '${slip.presentDays}',
                const Color(0xFF0F766E), const Color(0xFFCCFBF1)),
            PayrollMonthRecordSheet._chip('H', '${slip.halfDays}',
                const Color(0xFFB45309), const Color(0xFFFEF3C7)),
            PayrollMonthRecordSheet._chip('Off', '${slip.paidOffDays}',
                const Color(0xFF1D4ED8), const Color(0xFFDBEAFE)),
            PayrollMonthRecordSheet._chip('Ab', '${slip.absentDays}',
                const Color(0xFFB91C1C), const Color(0xFFFEE2E2)),
            PayrollMonthRecordSheet._chip(
                'Net',
                '${slip.totalNetWorkedHours.toStringAsFixed(1)}h',
                _navy,
                const Color(0xFFE8EEF5)),
            PayrollMonthRecordSheet._chip(
                _tr('Late In', 'देर से आए'),
                '${lateCount}x • ${lateMinsTotal}m',
                const Color(0xFFB45309),
                const Color(0xFFFEF3C7)),
            PayrollMonthRecordSheet._chip(
                _tr('Early Out', 'जल्दी गए'),
                '${earlyCount}x • ${earlyMinsTotal}m',
                const Color(0xFFB91C1C),
                const Color(0xFFFEE2E2)),
            PayrollMonthRecordSheet._chip('OT', '${slip.totalOvertimeMinutes}m',
                const Color(0xFF6D28D9), const Color(0xFFEDE9FE)),
          ],
        ),
        const SizedBox(height: 10),
        if (isAdmin && activeLoan != null)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFB7DFD7)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _tr(
                    'Pre-Loan Net: ₹${preLoanNetSalary.toStringAsFixed(0)} • Loan Deducted: ₹${currentMonthLoanDeduction.toStringAsFixed(0)}',
                    'लोन से पहले वेतन: ₹${preLoanNetSalary.toStringAsFixed(0)} • लोन कटौती: ₹${currentMonthLoanDeduction.toStringAsFixed(0)}',
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: _navy,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _tr(
                    'Loan Balance: ₹${grossBalance.toStringAsFixed(0)} (only deducted via Loan Ledger)',
                    'लोन शेष: ₹${grossBalance.toStringAsFixed(0)} (केवल लोन लेज़र से कटेगा)',
                  ),
                  style: const TextStyle(fontSize: 11, color: Colors.black54),
                ),
                if (!isMonthLocked) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: _navy),
                      onPressed: () async {
                        await PayrollMonthRecordSheet.openDeductFromSalaryDialog(
                          context: context,
                          store: store,
                          payrollService: payrollService,
                          loan: activeLoan!,
                          monthKey: monthKey,
                          preLoanNetSalary: preLoanNetSalary,
                          currentMonthLoanDeduction: currentMonthLoanDeduction,
                          availableLoanBalance: grossBalance,
                          loggedBy: loggedBy,
                          onToast: onToast,
                        );
                        if (ctx.mounted && Navigator.of(ctx).canPop()) {
                          Navigator.of(ctx).pop();
                        }
                      },
                      icon: const Icon(Icons.remove_circle_outline, size: 16),
                      label: Text(
                        currentMonthLoanDeduction > 0
                            ? _tr('Edit Loan Ded', 'कटौती बदलें')
                            : _tr('Deduct Loan', 'लोन काटें'),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (canLogTx && !isMonthLocked)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _teal),
                onPressed: () =>
                    PayrollMonthRecordSheet._popThenRun(ctx, onAddEntry),
                icon: const Icon(Icons.add_card_rounded, size: 18),
                label: Text(_tr('Add Advance / Ded', 'एडवांस / कटौती')),
              ),
            if (isAdmin && !isMonthLocked)
              FilledButton.tonalIcon(
                onPressed: () async {
                  await PayrollMonthRecordSheet.openIssueLoanOrTopUpDialog(
                    context: context,
                    store: store,
                    payrollService: payrollService,
                    employee: emp,
                    monthKey: monthKey,
                    existingActiveLoan: hasOpenLoan ? rawActiveLoan : null,
                    loggedBy: loggedBy,
                    onToast: onToast,
                  );
                },
                icon: const Icon(Icons.account_balance_wallet_outlined,
                    size: 18),
                label: Text(
                  hasOpenLoan
                      ? _tr('Loan Top-Up', 'लोन टॉप-अप')
                      : _tr('Issue Loan', 'लोन दें'),
                ),
              ),
            OutlinedButton.icon(
              onPressed: () => payrollService.printOrDownloadPayslipPdf(
                store: store,
                slip: slip,
                empTransactions: empTransactions,
              ),
              icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
              label: Text(_tr('Salary PDF', 'वेतन PDF')),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                final text = PayrollMonthRecordSheet._buildWhatsAppSummary(
                  store: store,
                  slip: slip,
                  monthKey: monthKey,
                  lateCount: lateCount,
                  lateMins: lateMinsTotal,
                  earlyCount: earlyCount,
                  earlyMins: earlyMinsTotal,
                );
                await Clipboard.setData(ClipboardData(text: text));
                if (!ctx.mounted) return;
                PayrollMonthRecordSheet._popThenRun(
                  ctx,
                  () => onToast(
                    _tr('Copied WhatsApp summary for ${emp.fullName}.',
                        '${emp.fullName} का WhatsApp सारांश कॉपी हुआ।'),
                  ),
                );
              },
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('WhatsApp'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (slip.shortfallPenalty > 0)
          Container(
            padding: const EdgeInsets.all(10),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFECACA)),
            ),
            child: Text(
              'Lock-Time Grace Penalty: -₹${slip.shortfallPenalty.toStringAsFixed(0)} (${slip.chargeableShortfallMinutes}m excess above ${slip.graceMinutesAllowed}m pool)',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFFB91C1C),
              ),
            ),
          ),
        Text(
          _tr('Advances, Bonuses & Adjustments', 'एडवांस, बोनस और समायोजन'),
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13.5,
            color: _navy,
          ),
        ),
        const SizedBox(height: 6),
        if (empTransactions.isEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _surfaceBorder),
            ),
            child: Text(
              _tr('No entries logged for this month.',
                  'इस महीने कोई एंट्री दर्ज नहीं है।'),
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
          )
        else
          for (final tx in empTransactions) ...[
            Builder(
              builder: (context) {
                final accent =
                    PayrollMonthRecordSheet._txColor(tx.type, tx.amount);
                final isLinkedLoan = tx.txId.startsWith('loan_rec_');
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: accent.withValues(alpha: 0.35)),
                  ),
                  child: ListTile(
                    dense: true,
                    leading: CircleAvatar(
                      radius: 16,
                      backgroundColor: accent.withValues(alpha: 0.14),
                      foregroundColor: accent,
                      child: const Icon(Icons.receipt_long_rounded, size: 16),
                    ),
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${isLinkedLoan ? "LOAN DEDUCTION" : tx.type.toUpperCase()} • ₹${tx.amount.toStringAsFixed(0)}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: accent,
                            ),
                          ),
                        ),
                        if (isAdmin && isLinkedLoan)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE8EEF5),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _tr('Loan Ledger', 'लोन खाता'),
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: _navy,
                              ),
                            ),
                          ),
                      ],
                    ),
                    subtitle: Text(
                      '${tx.date}${!isLinkedLoan && tx.remarks.isNotEmpty ? " • ${tx.remarks}" : ""}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: (canLogTx && !isMonthLocked && !isLinkedLoan)
                        ? IconButton(
                            icon: const Icon(Icons.delete_outline,
                                size: 19, color: Colors.red),
                            onPressed: () async {
                              await payrollService.deleteTransaction(
                                store.storeId,
                                tx.txId,
                              );
                              if (!ctx.mounted) return;
                              PayrollMonthRecordSheet._popThenRun(
                                ctx,
                                () => onToast(_tr('Removed transaction entry.',
                                    'प्रविष्टि हटाई गई।')),
                              );
                            },
                          )
                        : null,
                  ),
                );
              },
            ),
          ],
        const SizedBox(height: 6),
        Text(
          _tr('Daily Attendance Record', 'रोज़ाना हाज़िरी रिकॉर्ड'),
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 13.5,
            color: _navy,
          ),
        ),
        const SizedBox(height: 6),
        if (sortedAtt.isEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _surfaceBorder),
            ),
            child: Text(
              _tr('No attendance records for this month.',
                  'इस महीने कोई हाज़िरी रिकॉर्ड नहीं है।'),
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
          )
        else
          for (final a in sortedAtt) ...[
            Builder(
              builder: (context) {
                final stColor = PayrollMonthRecordSheet._statusColor(a.status);
                final prettyDate = AttendanceService.formatDateKeyWithDay(a.date)
                    .replaceFirst(',', ', ');
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border(
                      left: BorderSide(color: stColor, width: 4),
                      top: const BorderSide(color: _surfaceBorder),
                      right: const BorderSide(color: _surfaceBorder),
                      bottom: const BorderSide(color: _surfaceBorder),
                    ),
                  ),
                  child: ListTile(
                    dense: true,
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            prettyDate,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: stColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            PayrollMonthRecordSheet._friendlyStatus(a.status),
                            style: TextStyle(
                              color: stColor,
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'In ${a.punchInTime != null ? AttendanceService.formatTime24(a.punchInTime!) : "--:--"} • Out ${a.punchOutTime != null ? AttendanceService.formatTime24(a.punchOutTime!) : "Auto"} • Net ${a.workedHours.toStringAsFixed(1)}h • Break ${a.breakMinutes}m • Late In ${a.lateMinutes}m • Early Out ${a.earlyLeaveMinutes}m • Overtime ${a.overtimeMinutes}m${a.isManualOverride ? " • Manual" : ""}',
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
      ],
    );
  }
}

class _LoanLedgerTab extends StatefulWidget {
  final ScrollController scrollCtrl;
  final StoreModel store;
  final PayrollService payrollService;
  final EmployeeModel emp;
  final AdvanceLoanModel loan;
  final List<LoanMonthEntry> ledger;
  final String monthKey;
  final bool isMonthLocked;
  final bool isAdmin;
  final String loggedBy;
  final void Function(String msg, {bool isError}) onToast;

  const _LoanLedgerTab({
    required this.scrollCtrl,
    required this.store,
    required this.payrollService,
    required this.emp,
    required this.loan,
    required this.ledger,
    required this.monthKey,
    required this.isMonthLocked,
    required this.isAdmin,
    required this.loggedBy,
    required this.onToast,
  });

  @override
  State<_LoanLedgerTab> createState() => _LoanLedgerTabState();
}

class _LoanLedgerTabState extends State<_LoanLedgerTab> {
  static const Color _teal = Color(0xFF0B5E58);
  static const Color _navy = Color(0xFF1E3A5F);
  static const Color _surfaceBorder = Color(0xFFD6E2DF);

  late final TextEditingController _cashCtrl;
  late final TextEditingController _rateCtrl;
  late final TextEditingController _waiverCtrl;
  bool _skipInterest = false;
  bool _hydratedMonth = false;
  bool _saving = false;

  String _tr(String en, String hi) => appLocaleController.tr(en, hi);

  @override
  void initState() {
    super.initState();
    _cashCtrl = TextEditingController(text: '0');
    _rateCtrl = TextEditingController(
      text: widget.loan.annualInterestRate.toStringAsFixed(1),
    );
    _waiverCtrl = TextEditingController(text: '0');
  }

  @override
  void dispose() {
    _cashCtrl.dispose();
    _rateCtrl.dispose();
    _waiverCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ledger = widget.ledger;
    LoanMonthEntry? currentEntry;
    for (final e in ledger) {
      if (e.monthKey == widget.monthKey) currentEntry = e;
    }
    if (!_hydratedMonth) {
      _hydratedMonth = true;
      if (currentEntry != null) {
        _cashCtrl.text = currentEntry.cashRepaid.toStringAsFixed(0);
        _rateCtrl.text = currentEntry.interestRateApplied.toStringAsFixed(1);
        _waiverCtrl.text = currentEntry.waiverAmount.toStringAsFixed(0);
        _skipInterest = currentEntry.interestSkipped;
      }
    }

    final openingBal = currentEntry?.openingBalance ??
        (ledger.isNotEmpty
            ? ledger.last.closingBalance
            : widget.loan.principalAmount);
    final topUpAdded = currentEntry?.topUpAdded ?? 0.0;
    final salaryDeducted = currentEntry?.recoveryDeducted ?? 0.0;
    final cashVal = double.tryParse(_cashCtrl.text) ?? 0.0;
    final waiverVal = double.tryParse(_waiverCtrl.text) ?? 0.0;
    final rateVal =
        double.tryParse(_rateCtrl.text) ?? widget.loan.annualInterestRate;

    final preview = LoanMonthEntry.compute(
      loanId: widget.loan.loanId,
      storeId: widget.store.storeId,
      uid: widget.loan.uid,
      monthKey: widget.monthKey,
      openingBalance: openingBal,
      topUpAdded: topUpAdded,
      recoveryDeducted: salaryDeducted,
      cashRepaid: cashVal,
      waiverAmount: waiverVal,
      annualInterestRate: rateVal,
      skipInterest: _skipInterest,
    );

    final canEdit = widget.isAdmin && !widget.isMonthLocked && !_saving;

    return ListView(
      controller: widget.scrollCtrl,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _surfaceBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '₹${preview.closingBalance.toStringAsFixed(0)}',
                maxLines: 1,
                softWrap: false,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                  color: _navy,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _tr(
                  'Projected Closing • Principal ₹${widget.loan.principalAmount.toStringAsFixed(0)} • ${widget.loan.status.toUpperCase()}',
                  'अनुमानित शेष • मूलधन ₹${widget.loan.principalAmount.toStringAsFixed(0)}',
                ),
                style: const TextStyle(fontSize: 11.5, color: Colors.black54),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (canEdit)
                    FilledButton.tonalIcon(
                      onPressed: () => PayrollMonthRecordSheet
                          .openIssueLoanOrTopUpDialog(
                        context: context,
                        store: widget.store,
                        payrollService: widget.payrollService,
                        employee: widget.emp,
                        monthKey: widget.monthKey,
                        existingActiveLoan: widget.loan.status != 'closed'
                            ? widget.loan
                            : null,
                        loggedBy: widget.loggedBy,
                        onToast: widget.onToast,
                      ),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: Text(_tr('Top-Up', 'टॉप-अप')),
                    ),
                  OutlinedButton.icon(
                    onPressed: () =>
                        widget.payrollService.printOrDownloadLoanStatementPdf(
                      store: widget.store,
                      loan: widget.loan,
                      ledger: ledger,
                    ),
                    icon: const Icon(Icons.description_outlined, size: 16),
                    label: Text(_tr('Loan PDF', 'लोन PDF')),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFE6F4F1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _tr(
                        '${widget.monthKey}: Opening ₹${openingBal.toStringAsFixed(0)} + Top-Up ₹${topUpAdded.toStringAsFixed(0)} − Salary ₹${salaryDeducted.toStringAsFixed(0)} − Cash ₹${preview.cashRepaid.toStringAsFixed(0)} − Waiver ₹${preview.waiverAmount.toStringAsFixed(0)} + Int ₹${preview.interestCharged.toStringAsFixed(0)}',
                        '${widget.monthKey} हिसाब: ब्याज ₹${preview.interestCharged.toStringAsFixed(0)} • शेष ₹${preview.closingBalance.toStringAsFixed(0)}',
                      ),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: _teal,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      salaryDeducted > 0
                          ? _tr(
                              'Salary deduction for ${widget.monthKey} is ₹${salaryDeducted.toStringAsFixed(0)} (edit on Payslip tab).',
                              '${widget.monthKey} की वेतन कटौती ₹${salaryDeducted.toStringAsFixed(0)} है।',
                            )
                          : _tr(
                              'No salary deduction applied yet for ${widget.monthKey}.',
                              '${widget.monthKey} के लिए अभी वेतन कटौती लागू नहीं है।',
                            ),
                      style: const TextStyle(fontSize: 11, color: _navy),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _cashCtrl,
                      enabled: canEdit,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: _tr('Cash / UPI (₹)', 'नकद / UPI (₹)'),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _waiverCtrl,
                      enabled: canEdit,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: _tr('Waiver (₹)', 'छूट / माफ़ी (₹)'),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _rateCtrl,
                      enabled: canEdit && !_skipInterest,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: _tr('Rate % p.a.', 'ब्याज दर %'),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      activeTrackColor: _teal,
                      title: Text(
                        _tr('Skip Interest', 'ब्याज माफ़'),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      subtitle: Text(
                        _tr('₹0 for ${widget.monthKey}',
                            '${widget.monthKey} के लिए ₹0'),
                        style: const TextStyle(fontSize: 11),
                      ),
                      value: _skipInterest,
                      onChanged: canEdit
                          ? (v) => setState(() => _skipInterest = v)
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: _teal),
                      onPressed: canEdit
                          ? () async {
                              setState(() => _saving = true);
                              try {
                                await widget.payrollService
                                    .upsertLoanMonthEntry(
                                  store: widget.store,
                                  loan: widget.loan,
                                  monthKey: widget.monthKey,
                                  topUpAdded: topUpAdded,
                                  recoveryDeducted: salaryDeducted,
                                  cashRepaid: cashVal,
                                  waiverAmount: waiverVal,
                                  annualInterestRate: rateVal,
                                  skipInterest: _skipInterest,
                                  remarks: currentEntry?.remarks ?? '',
                                  loggedBy: widget.loggedBy,
                                );
                                widget.onToast(_tr(
                                    'Saved ${widget.monthKey} loan ledger.',
                                    '${widget.monthKey} लोन लेज़र सेव हुआ।'));
                              } finally {
                                if (mounted) setState(() => _saving = false);
                              }
                            }
                          : null,
                      child: Text(_tr('Save Loan Ledger', 'लोन लेज़र सेव करें')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: canEdit && preview.closingBalance > 0
                        ? () async {
                            final confirm = await showDialog<bool>(
                              context: context,
                              useRootNavigator: true,
                              builder: (dCtx) => AlertDialog(
                                title: Text(_tr('Confirm Loan Settlement',
                                    'लोन बंद करने की पुष्टि')),
                                content: Text(
                                  _tr(
                                    'Waive remaining ₹${preview.closingBalance.toStringAsFixed(0)} and close this loan?',
                                    'बाक़ी ₹${preview.closingBalance.toStringAsFixed(0)} माफ़ कर लोन बंद करें?',
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.of(dCtx).pop(false),
                                    child: Text(_tr('Cancel', 'रद्द करें')),
                                  ),
                                  FilledButton(
                                    style: FilledButton.styleFrom(
                                        backgroundColor: _teal),
                                    onPressed: () =>
                                        Navigator.of(dCtx).pop(true),
                                    child: Text(_tr('Waive & Close',
                                        'माफ़ कर बंद करें')),
                                  ),
                                ],
                              ),
                            );
                            if (confirm != true || !mounted) return;
                            setState(() => _saving = true);
                            try {
                              await widget.payrollService.closeLoanWithWaiver(
                                store: widget.store,
                                loan: widget.loan,
                                monthKey: widget.monthKey,
                                waiverAmount: preview.closingBalance,
                                additionalCashRepaid: 0.0,
                                remarks: 'Final settlement waiver',
                                loggedBy: widget.loggedBy,
                              );
                              widget.onToast(_tr(
                                  'Waived ₹${preview.closingBalance.toStringAsFixed(0)} and closed loan.',
                                  '₹${preview.closingBalance.toStringAsFixed(0)} माफ़ कर लोन बंद किया।'));
                            } finally {
                              if (mounted) setState(() => _saving = false);
                            }
                          }
                        : null,
                    child: Text(_tr('Settle & Close', 'बंद करें')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
