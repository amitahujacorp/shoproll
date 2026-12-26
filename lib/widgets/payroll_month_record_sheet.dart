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
  static const Color _surfaceBorder = Color(0xFFD6E2DF);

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

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFFF6FAF9),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.86,
        minChildSize: 0.5,
        maxChildSize: 0.96,
        builder: (ctx, scrollCtrl) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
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
                            style: const TextStyle(fontWeight: FontWeight.bold),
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
                        const SizedBox(width: 8),
                        Text(
                          '₹${slip.netPayable.toStringAsFixed(0)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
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
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _tr('Monthly Grace Pool', 'मासिक ग्रेस पूल'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                isPoolUnlocked
                                    ? _tr(
                                        'Used ${poolUsed}m • Left ${poolLeft}m / ${graceLimit}m',
                                        'उपयोग ${poolUsed}m • बाक़ी ${poolLeft}m / ${graceLimit}m',
                                      )
                                    : _tr(
                                        'Need ${daysRemainingToUnlock % 1 == 0 ? daysRemainingToUnlock.toInt() : daysRemainingToUnlock.toStringAsFixed(1)} more days (Used ${poolUsed}m)',
                                        '${daysRemainingToUnlock % 1 == 0 ? daysRemainingToUnlock.toInt() : daysRemainingToUnlock.toStringAsFixed(1)} दिन और (उपयोग ${poolUsed}m)',
                                      ),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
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
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _chip('P', '${slip.presentDays}', const Color(0xFF0F766E),
                      const Color(0xFFCCFBF1)),
                  _chip('H', '${slip.halfDays}', const Color(0xFFB45309),
                      const Color(0xFFFEF3C7)),
                  _chip('Off', '${slip.paidOffDays}', const Color(0xFF1D4ED8),
                      const Color(0xFFDBEAFE)),
                  _chip('Ab', '${slip.absentDays}', const Color(0xFFB91C1C),
                      const Color(0xFFFEE2E2)),
                  _chip(
                      'Net',
                      '${slip.totalNetWorkedHours.toStringAsFixed(1)}h',
                      _navy,
                      const Color(0xFFE8EEF5)),
                  _chip(
                      _tr('Late In', 'देर से आए'),
                      '${lateCount}x • ${lateMinsTotal}m',
                      const Color(0xFFB45309),
                      const Color(0xFFFEF3C7)),
                  _chip(
                      _tr('Early Out', 'जल्दी गए'),
                      '${earlyCount}x • ${earlyMinsTotal}m',
                      const Color(0xFFB91C1C),
                      const Color(0xFFFEE2E2)),
                  _chip('OT', '${slip.totalOvertimeMinutes}m',
                      const Color(0xFF6D28D9), const Color(0xFFEDE9FE)),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (canLogTx && !isMonthLocked)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: _teal),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        onAddEntry();
                      },
                      icon: const Icon(Icons.add_card_rounded, size: 18),
                      label: Text(_tr('Add Entry', 'एंट्री जोड़ें')),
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
                      final text = _buildWhatsAppSummary(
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
                      Navigator.of(ctx).pop();
                      onToast(
                        _tr('Copied WhatsApp summary for ${emp.fullName}.',
                            '${emp.fullName} का WhatsApp सारांश कॉपी हुआ।'),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('WhatsApp'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  children: [
                    if (activeLoan != null)
                      _LoanLedgerCard(
                        store: store,
                        payrollService: payrollService,
                        loan: activeLoan,
                        monthKey: monthKey,
                        isMonthLocked: isMonthLocked,
                        isAdmin: isAdmin,
                        loggedBy: loggedBy,
                        onToast: onToast,
                      ),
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
                      _tr('Advances, Bonuses & Adjustments',
                          'एडवांस, बोनस और समायोजन'),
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
                          style: const TextStyle(
                              fontSize: 12, color: Colors.black54),
                        ),
                      )
                    else
                      for (final tx in empTransactions) ...[
                        Builder(
                          builder: (context) {
                            final accent = _txColor(tx.type, tx.amount);
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: accent.withValues(alpha: 0.35),
                                ),
                              ),
                              child: ListTile(
                                dense: true,
                                leading: CircleAvatar(
                                  radius: 16,
                                  backgroundColor:
                                      accent.withValues(alpha: 0.14),
                                  foregroundColor: accent,
                                  child: const Icon(
                                      Icons.receipt_long_rounded,
                                      size: 16),
                                ),
                                title: Text(
                                  '${tx.type.toUpperCase()} • ₹${tx.amount.toStringAsFixed(0)}',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: accent,
                                  ),
                                ),
                                subtitle: Text(
                                  '${tx.date}${tx.remarks.isNotEmpty ? " • ${tx.remarks}" : ""}',
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                                trailing: (canLogTx && !isMonthLocked)
                                    ? IconButton(
                                        icon: const Icon(Icons.delete_outline,
                                            size: 19, color: Colors.red),
                                        onPressed: () async {
                                          await payrollService.deleteTransaction(
                                            store.storeId,
                                            tx.txId,
                                          );
                                          if (!ctx.mounted) return;
                                          Navigator.of(ctx).pop();
                                          onToast(_tr(
                                              'Removed transaction entry.',
                                              'प्रविष्टि हटाई गई।'));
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
                          style: const TextStyle(
                              fontSize: 12, color: Colors.black54),
                        ),
                      )
                    else
                      for (final a in sortedAtt) ...[
                        Builder(
                          builder: (context) {
                            final stColor = _statusColor(a.status);
                            final prettyDate = AttendanceService
                                .formatDateKeyWithDay(a.date)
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
                                  bottom:
                                      const BorderSide(color: _surfaceBorder),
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
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: stColor.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                      child: Text(
                                        _friendlyStatus(a.status),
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
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoanLedgerCard extends StatefulWidget {
  final StoreModel store;
  final PayrollService payrollService;
  final AdvanceLoanModel loan;
  final String monthKey;
  final bool isMonthLocked;
  final bool isAdmin;
  final String loggedBy;
  final void Function(String msg, {bool isError}) onToast;

  const _LoanLedgerCard({
    required this.store,
    required this.payrollService,
    required this.loan,
    required this.monthKey,
    required this.isMonthLocked,
    required this.isAdmin,
    required this.loggedBy,
    required this.onToast,
  });

  @override
  State<_LoanLedgerCard> createState() => _LoanLedgerCardState();
}

class _LoanLedgerCardState extends State<_LoanLedgerCard> {
  static const Color _teal = Color(0xFF0B5E58);
  static const Color _navy = Color(0xFF1E3A5F);
  static const Color _surfaceBorder = Color(0xFFD6E2DF);

  late final TextEditingController _recoveryCtrl;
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
    _recoveryCtrl = TextEditingController(
      text: widget.loan.defaultMonthlyRecovery.toStringAsFixed(0),
    );
    _cashCtrl = TextEditingController(text: '0');
    _rateCtrl = TextEditingController(
      text: widget.loan.annualInterestRate.toStringAsFixed(1),
    );
    _waiverCtrl = TextEditingController(text: '0');
  }

  @override
  void dispose() {
    _recoveryCtrl.dispose();
    _cashCtrl.dispose();
    _rateCtrl.dispose();
    _waiverCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<LoanMonthEntry>>(
      stream: widget.payrollService
          .streamLoanLedger(widget.store.storeId, widget.loan.loanId),
      builder: (context, snap) {
        final ledger = snap.data ?? const <LoanMonthEntry>[];
        LoanMonthEntry? currentEntry;
        for (final e in ledger) {
          if (e.monthKey == widget.monthKey) currentEntry = e;
        }
        if (!_hydratedMonth) {
          _hydratedMonth = true;
          if (currentEntry != null) {
            _recoveryCtrl.text =
                currentEntry.recoveryDeducted.toStringAsFixed(0);
            _cashCtrl.text = currentEntry.cashRepaid.toStringAsFixed(0);
            _rateCtrl.text =
                currentEntry.interestRateApplied.toStringAsFixed(1);
            _waiverCtrl.text = currentEntry.waiverAmount.toStringAsFixed(0);
            _skipInterest = currentEntry.interestSkipped;
          }
        }

        final balanceDue = ledger.isNotEmpty
            ? ledger.last.closingBalance
            : widget.loan.principalAmount;
        final canEdit = widget.isAdmin && !widget.isMonthLocked && !_saving;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _surfaceBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _tr('Loan Account (${widget.loan.status.toUpperCase()})',
                              'लोन खाता (${widget.loan.status.toUpperCase()})'),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                            color: _navy,
                          ),
                        ),
                        Text(
                          'Principal ₹${widget.loan.principalAmount.toStringAsFixed(0)} • Balance ₹${balanceDue.toStringAsFixed(0)}',
                          style: const TextStyle(
                              fontSize: 12, color: Colors.black54),
                        ),
                      ],
                    ),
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
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _recoveryCtrl,
                      enabled: canEdit,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: _tr('Salary Ded (₹)', 'वेतन कटौती (₹)'),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _cashCtrl,
                      enabled: canEdit,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: _tr('Cash Paid (₹)', 'नकद जमा (₹)'),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _rateCtrl,
                      enabled: canEdit && !_skipInterest,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: _tr('Rate % p.a.', 'ब्याज %'),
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
                      decoration: InputDecoration(
                        labelText: _tr('Waiver (₹)', 'छूट / माफ़ी (₹)'),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                activeTrackColor: _teal,
                title: Text(
                  _tr('Skip / Waive Interest This Month',
                      'इस महीने ब्याज माफ़ करें'),
                  style: const TextStyle(fontSize: 12.5),
                ),
                value: _skipInterest,
                onChanged: canEdit
                    ? (v) => setState(() => _skipInterest = v)
                    : null,
              ),
              const SizedBox(height: 6),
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
                                  topUpAdded: currentEntry?.topUpAdded ?? 0.0,
                                  recoveryDeducted:
                                      double.tryParse(_recoveryCtrl.text) ??
                                          0.0,
                                  cashRepaid:
                                      double.tryParse(_cashCtrl.text) ?? 0.0,
                                  waiverAmount:
                                      double.tryParse(_waiverCtrl.text) ?? 0.0,
                                  annualInterestRate:
                                      double.tryParse(_rateCtrl.text) ??
                                          widget.loan.annualInterestRate,
                                  skipInterest: _skipInterest,
                                  remarks: currentEntry?.remarks ?? '',
                                  loggedBy: widget.loggedBy,
                                );
                                widget.onToast(_tr(
                                    'Updated ${widget.monthKey} loan ledger.',
                                    '${widget.monthKey} लोन लेज़र अपडेट हुआ।'));
                              } finally {
                                if (mounted) setState(() => _saving = false);
                              }
                            }
                          : null,
                      child: Text(_tr('Save Month Terms', 'मासिक नियम सेव करें')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: canEdit && balanceDue > 0
                        ? () async {
                            setState(() => _saving = true);
                            try {
                              await widget.payrollService.closeLoanWithWaiver(
                                store: widget.store,
                                loan: widget.loan,
                                monthKey: widget.monthKey,
                                waiverAmount: balanceDue,
                                additionalCashRepaid: 0.0,
                                remarks: 'Final settlement waiver',
                                loggedBy: widget.loggedBy,
                              );
                              widget.onToast(_tr(
                                  'Waived ₹${balanceDue.toStringAsFixed(0)} and closed loan.',
                                  '₹${balanceDue.toStringAsFixed(0)} माफ़ कर लोन बंद किया।'));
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
        );
      },
    );
  }
}
