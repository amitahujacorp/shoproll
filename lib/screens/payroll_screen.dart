import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/attendance_model.dart';
import '../models/employee_model.dart';
import '../models/payroll_models.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
import '../services/attendance_service.dart';
import '../services/locale_service.dart';
import '../services/payroll_service.dart';
import '../services/store_service.dart';

class PayrollScreen extends StatefulWidget {
  final EmployeeModel currentUser;
  final StoreModel store;

  const PayrollScreen({
    super.key,
    required this.currentUser,
    required this.store,
  });

  @override
  State<PayrollScreen> createState() => _PayrollScreenState();
}

class _PayrollScreenState extends State<PayrollScreen> {
  static const Color _teal = Color(0xFF0B5E58);
  static const Color _navy = Color(0xFF1E3A5F);
  static const Color _surfaceBorder = Color(0xFFD6E2DF);

  final PayrollService _payrollService = PayrollService();
  final StoreService _storeService = StoreService();

  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  bool _includeTestAccounts = false;
  bool _locking = false;

  String _tr(String en, String hi) => appLocaleController.tr(en, hi);

  bool get _isAdmin => widget.currentUser.role == 'admin';
  bool get _canLogTx => _isAdmin || widget.store.allowManagerTransactions;

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red.shade700 : _teal,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _changeMonth(int delta) {
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + delta);
    final now = DateTime.now();
    if (next.year > now.year ||
        (next.year == now.year && next.month > now.month)) {
      return;
    }
    setState(() => _selectedMonth = next);
  }

  ShiftModel? _resolveShift(EmployeeModel emp, List<ShiftModel> shifts) {
    for (final s in shifts) {
      if (s.shiftId == emp.shiftId) return s;
    }
    return shifts.isNotEmpty ? shifts.first : null;
  }

  String _friendlyStatusLabel(String status) {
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

  Color _statusColor(String status) {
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

  Color _txColor(String type, double amount) {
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

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  void _showCapsuleGuideSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        child: ListView(
          shrinkWrap: true,
          children: [
            Text(
              _tr('Attendance Capsule Guide', 'अटेंडेंस कार्ड का मतलब'),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: _navy,
              ),
            ),
            const SizedBox(height: 10),
            _guideRow(
              'P (Present)',
              _tr('Full qualifying shift worked (1.0 day).',
                  'पूरा दिन काम किया (1.0 दिन गिना जाता है)।'),
            ),
            _guideRow(
              'H (Half Day)',
              _tr('Partial shift (counts as 0.5 day).',
                  'आधा दिन (0.5 दिन गिना जाता है)।'),
            ),
            _guideRow(
              'Off (Paid Off)',
              _tr('Scheduled weekly paid rest day (no punch-in needed).',
                  'हफ़्ते की तय पेड छुट्टी (पंच-इन ज़रूरी नहीं)।'),
            ),
            _guideRow(
              'Ab (Absent)',
              _tr('Working day with no attendance or approved leave.',
                  'बिना हाज़िरी या छुट्टी वाला कार्यदिवस।'),
            ),
            _guideRow(
              'Net (Net Hrs)',
              _tr('Total worked hours from Punch In to Out minus breaks.',
                  'ब्रेक घटाकर कुल काम के घंटे।'),
            ),
            _guideRow(
              'Late In',
              _tr('Times (Nx) & total minutes (Ym) arrived after shift start.',
                  'कितनी बार (Nx) और कितने मिनट (Ym) देर से आए।'),
            ),
            _guideRow(
              'Early Out',
              _tr('Times (Nx) & total minutes (Ym) left before shift end.',
                  'कितनी बार (Nx) और कितने मिनट (Ym) जल्दी गए।'),
            ),
            _guideRow(
              'OT (Overtime)',
              _tr('Admin-approved extra minutes worked.',
                  'मंज़ूर अतिरिक्त समय।'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _guideRow(String title, String desc) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
            child: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w700, color: _teal),
            ),
          ),
          Expanded(child: Text(desc, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }

  String _buildWhatsAppSummary({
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
        '${widget.store.storeName} - वेतन पर्ची ($monthKey)',
        'कर्मचारी: ${slip.employeeName} (@${slip.username})',
        'हाज़िरी: P ${slip.presentDays} | H ${slip.halfDays} | Off ${slip.paidOffDays} | Ab ${slip.absentDays}',
        'Net: ${slip.totalNetWorkedHours.toStringAsFixed(1)}h | Late In: ${lateCount}x (${lateMins}m) | Early Out: ${earlyCount}x (${earlyMins}m) | OT: ${slip.totalOvertimeMinutes}m',
        'बेस: Rs ${slip.earnedBasePay.toStringAsFixed(0)} | OT+Off: Rs ${(slip.overtimePay + slip.weeklyOffExtraPay).toStringAsFixed(0)}',
        'एडवांस: Rs ${slip.advanceTotal.toStringAsFixed(0)} | कटौती: Rs ${dedTotal.toStringAsFixed(0)}',
        'कुल देय (Net Payable): Rs ${slip.netPayable.toStringAsFixed(0)}',
      ].join('\n');
    }

    return [
      '${widget.store.storeName} - Payslip ($monthKey)',
      'Staff: ${slip.employeeName} (@${slip.username})',
      'Attendance: P ${slip.presentDays} | H ${slip.halfDays} | Off ${slip.paidOffDays} | Ab ${slip.absentDays}',
      'Net: ${slip.totalNetWorkedHours.toStringAsFixed(1)}h | Late In: ${lateCount}x (${lateMins}m) | Early Out: ${earlyCount}x (${earlyMins}m) | OT: ${slip.totalOvertimeMinutes}m',
      'Base: Rs ${slip.earnedBasePay.toStringAsFixed(0)} | OT+Off: Rs ${(slip.overtimePay + slip.weeklyOffExtraPay).toStringAsFixed(0)}',
      'Adv: Rs ${slip.advanceTotal.toStringAsFixed(0)} | Ded: Rs ${dedTotal.toStringAsFixed(0)}',
      'Net Payable: Rs ${slip.netPayable.toStringAsFixed(0)}',
    ].join('\n');
  }

  void _openAddTransactionDialog({
    required String monthKey,
    required List<EmployeeModel> employees,
    EmployeeModel? preselected,
    double? suggestedRoundOff,
  }) {
    if (!_canLogTx || employees.isEmpty) return;

    EmployeeModel selectedEmp = preselected ?? employees.first;
    String txType = suggestedRoundOff != null ? 'adjustment' : 'advance';
    final amountCtrl = TextEditingController(
      text: suggestedRoundOff != null
          ? suggestedRoundOff.toStringAsFixed(0)
          : '',
    );
    final remarksCtrl = TextEditingController(
      text: suggestedRoundOff != null ? 'Month-end payout round-off' : '',
    );
    final todayStr = AttendanceService.formatDateKey(DateTime.now());
    final dateCtrl = TextEditingController(
      text: monthKey == todayStr.substring(0, 7) ? todayStr : '$monthKey-28',
    );
    bool saving = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              Expanded(
                child: Text(_tr('Add Advance / Bonus / Adjust',
                    'एडवांस / बोनस / समायोजन जोड़ें')),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  value: selectedEmp.uid,
                  decoration: InputDecoration(
                    labelText: _tr('Employee', 'कर्मचारी'),
                    border: const OutlineInputBorder(),
                  ),
                  items: employees
                      .map(
                        (e) => DropdownMenuItem(
                          value: e.uid,
                          child: Text('${e.fullName} (@${e.username})'),
                        ),
                      )
                      .toList(),
                  onChanged: (uid) {
                    if (uid == null) return;
                    setDialogState(() {
                      selectedEmp = employees.firstWhere((e) => e.uid == uid);
                    });
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: txType,
                  decoration: InputDecoration(
                    labelText: _tr('Entry Type', 'प्रविष्टि प्रकार'),
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    DropdownMenuItem(
                        value: 'advance',
                        child: Text(_tr('Advance (-)', 'एडवांस (-)'))),
                    DropdownMenuItem(
                        value: 'bonus',
                        child: Text(_tr('Bonus (+)', 'बोनस (+)'))),
                    DropdownMenuItem(
                        value: 'deduction',
                        child: Text(_tr('Deduction (-)', 'कटौती (-)'))),
                    DropdownMenuItem(
                      value: 'adjustment',
                      child:
                          Text(_tr('Adjustment (+ or -)', 'समायोजन (+ या -)')),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => txType = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'^-?\d*\.?\d*')),
                  ],
                  decoration: InputDecoration(
                    labelText: _tr('Amount (₹)', 'राशि (₹)'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: dateCtrl,
                  decoration: InputDecoration(
                    labelText: _tr('Date (YYYY-MM-DD)', 'तारीख (YYYY-MM-DD)'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: remarksCtrl,
                  decoration: InputDecoration(
                    labelText: _tr('Remarks (Optional)', 'टिप्पणी (वैकल्पिक)'),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(_tr('Cancel', 'रद्द करें')),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                      if (amt == 0.0) {
                        _toast(
                          _tr('Enter a non-zero amount.',
                              'शून्य से अधिक राशि दर्ज करें।'),
                          isError: true,
                        );
                        return;
                      }
                      setDialogState(() => saving = true);
                      await _payrollService.addTransaction(
                        store: widget.store,
                        employee: selectedEmp,
                        type: txType,
                        amount: amt,
                        dateKey: dateCtrl.text.trim(),
                        remarks: remarksCtrl.text.trim(),
                        loggedBy: widget.currentUser.username,
                      );
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                      _toast(_tr('Saved entry for ${selectedEmp.fullName}.',
                          '${selectedEmp.fullName} के लिए एंट्री सेव हुई।'));
                    },
              child: Text(saving
                  ? _tr('Saving...', 'सेव हो रहा है...')
                  : _tr('Save Entry', 'सेव करें')),
            ),
          ],
        ),
      ),
    );
  }

  void _openStaffMonthlyRecordSheet({
    required EmployeeModel emp,
    required MonthlyPayslipSummary slip,
    required String monthKey,
    required bool isMonthLocked,
    required List<AttendanceModel> empAttendance,
    required List<StaffTransactionModel> empTransactions,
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
    final minDays = widget.store.minDaysForFullGracePool.clamp(1, 31);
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
        initialChildSize: 0.84,
        minChildSize: 0.5,
        maxChildSize: 0.95,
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
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                emp.fullName,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                '@${emp.username}${emp.mobileNumber.isNotEmpty ? " • ${emp.mobileNumber}" : ""} • $monthKey',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '₹${slip.netPayable.toStringAsFixed(0)}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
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
                  _miniMetricChip(
                    'P',
                    '${slip.presentDays}',
                    const Color(0xFF0F766E),
                    const Color(0xFFCCFBF1),
                  ),
                  _miniMetricChip(
                    'H',
                    '${slip.halfDays}',
                    const Color(0xFFB45309),
                    const Color(0xFFFEF3C7),
                  ),
                  _miniMetricChip(
                    'Off',
                    '${slip.paidOffDays}',
                    const Color(0xFF1D4ED8),
                    const Color(0xFFDBEAFE),
                  ),
                  _miniMetricChip(
                    'Ab',
                    '${slip.absentDays}',
                    const Color(0xFFB91C1C),
                    const Color(0xFFFEE2E2),
                  ),
                  _miniMetricChip(
                    'Net',
                    '${slip.totalNetWorkedHours.toStringAsFixed(1)}h',
                    _navy,
                    const Color(0xFFE8EEF5),
                  ),
                  _miniMetricChip(
                    _tr('Late In', 'देर से आए'),
                    '${lateCount}x • ${lateMinsTotal}m',
                    const Color(0xFFB45309),
                    const Color(0xFFFEF3C7),
                  ),
                  _miniMetricChip(
                    _tr('Early Out', 'जल्दी गए'),
                    '${earlyCount}x • ${earlyMinsTotal}m',
                    const Color(0xFFB91C1C),
                    const Color(0xFFFEE2E2),
                  ),
                  _miniMetricChip(
                    'OT',
                    '${slip.totalOvertimeMinutes}m',
                    const Color(0xFF6D28D9),
                    const Color(0xFFEDE9FE),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (_canLogTx && !isMonthLocked)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: _teal),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _openAddTransactionDialog(
                          monthKey: monthKey,
                          employees: [emp],
                          preselected: emp,
                        );
                      },
                      icon: const Icon(Icons.add_card_rounded, size: 18),
                      label: Text(_tr('Add Entry', 'एंट्री जोड़ें')),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _payrollService.printOrDownloadPayslipPdf(
                      store: widget.store,
                      slip: slip,
                      empTransactions: empTransactions,
                    ),
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                    label: Text(_tr('PDF Slip', 'PDF पर्ची')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final text = _buildWhatsAppSummary(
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
                      _toast(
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
                                  backgroundColor: accent.withValues(alpha: 0.14),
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
                                trailing: (_canLogTx && !isMonthLocked)
                                    ? IconButton(
                                        icon: const Icon(Icons.delete_outline,
                                            size: 19, color: Colors.red),
                                        onPressed: () async {
                                          await _payrollService
                                              .deleteTransaction(
                                            widget.store.storeId,
                                            tx.txId,
                                          );
                                          if (!ctx.mounted) return;
                                          Navigator.of(ctx).pop();
                                          _toast(_tr(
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
                                        _friendlyStatusLabel(a.status),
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

  Future<void> _toggleLockMonth({
    required String monthKey,
    required bool isCurrentlyLocked,
    required List<MonthlyPayslipSummary> slips,
  }) async {
    if (!_isAdmin || _locking) return;
    setState(() => _locking = true);
    try {
      if (isCurrentlyLocked) {
        await _payrollService.unlockMonthPayroll(widget.store.storeId, monthKey);
        _toast(_tr('Unlocked $monthKey payroll.',
            '$monthKey का पेरोल अनलॉक किया गया।'));
      } else {
        await _payrollService.lockMonthPayroll(
          storeId: widget.store.storeId,
          monthKey: monthKey,
          slips: slips,
          lockedBy: widget.currentUser.username,
        );
        _toast(_tr('Locked $monthKey payroll snapshot.',
            '$monthKey का पेरोल लॉक किया गया।'));
      }
    } catch (e) {
      _toast('Lock action failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _locking = false);
    }
  }

  Widget _miniMetricChip(String label, String value, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label $value',
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final monthKey = PayrollService.formatMonthKey(_selectedMonth);
    final now = DateTime.now();
    final isCurrentMonth =
        _selectedMonth.year == now.year && _selectedMonth.month == now.month;

    return ValueListenableBuilder<Locale>(
      valueListenable: appLocaleController,
      builder: (context, locale, _) {
        return StreamBuilder<List<EmployeeModel>>(
          stream: _storeService.streamEmployees(widget.store.storeId),
          builder: (context, empSnap) {
            final employees = (empSnap.data ?? const <EmployeeModel>[])
                .where((e) => _includeTestAccounts || !e.isTestAccount)
                .toList();

            final nameCounts = <String, int>{};
            for (final e in employees) {
              final key = e.fullName.trim().toLowerCase();
              nameCounts[key] = (nameCounts[key] ?? 0) + 1;
            }

            return StreamBuilder<List<ShiftModel>>(
              stream: _storeService.streamShifts(widget.store.storeId),
              builder: (context, shiftSnap) {
                final shifts = shiftSnap.data ?? const <ShiftModel>[];

                return StreamBuilder<LockedSlipMap>(
                  stream: _payrollService.streamLockedMonthSnapshots(
                    widget.store.storeId,
                    monthKey,
                  ),
                  builder: (context, lockSnap) {
                    final lockedMap = lockSnap.data ??
                        const <String, MonthlyPayslipSummary>{};
                    final isMonthLocked = lockedMap.isNotEmpty;

                    return StreamBuilder<List<AttendanceModel>>(
                      stream: _payrollService.streamMonthlyAttendance(
                        widget.store.storeId,
                        monthKey,
                      ),
                      builder: (context, attSnap) {
                        final allAtt =
                            attSnap.data ?? const <AttendanceModel>[];

                        return StreamBuilder<DayOverrideMap>(
                          stream: _payrollService.streamMonthlyDayOverrides(
                            widget.store.storeId,
                            monthKey,
                          ),
                          builder: (context, ovSnap) {
                            final overrides = ovSnap.data ??
                                const <String, Map<String, dynamic>>{};

                            return StreamBuilder<List<StaffTransactionModel>>(
                              stream: _payrollService.streamMonthlyTransactions(
                                widget.store.storeId,
                                monthKey,
                              ),
                              builder: (context, txSnap) {
                                final allTx = txSnap.data ??
                                    const <StaffTransactionModel>[];

                                final slips = <MonthlyPayslipSummary>[];
                                for (final emp in employees) {
                                  final locked = lockedMap[emp.uid];
                                  if (locked != null) {
                                    slips.add(locked);
                                  } else {
                                    slips.add(
                                      _payrollService.calculateEmployeePayroll(
                                        store: widget.store,
                                        emp: emp,
                                        shift: _resolveShift(emp, shifts),
                                        monthKey: monthKey,
                                        allAttendance: allAtt,
                                        allTransactions: allTx,
                                        dayOverrides: overrides,
                                        isMonthLocked: isMonthLocked,
                                      ),
                                    );
                                  }
                                }

                                final empByUid = <String, EmployeeModel>{
                                  for (final e in employees) e.uid: e,
                                };

                                final totalNet = slips.fold<double>(
                                  0,
                                  (sum, s) => sum + s.netPayable,
                                );
                                final totalBase = slips.fold<double>(
                                  0,
                                  (sum, s) => sum + s.earnedBasePay,
                                );
                                final totalExtra = slips.fold<double>(
                                  0,
                                  (sum, s) =>
                                      sum + s.overtimePay + s.weeklyOffExtraPay,
                                );
                                final totalAdv = slips.fold<double>(
                                  0,
                                  (sum, s) => sum + s.advanceTotal,
                                );

                                return Scaffold(
                                  backgroundColor: Colors.transparent,
                                  floatingActionButton: (_canLogTx &&
                                          !isMonthLocked &&
                                          employees.isNotEmpty)
                                      ? FloatingActionButton.extended(
                                          backgroundColor: _teal,
                                          foregroundColor: Colors.white,
                                          onPressed: () =>
                                              _openAddTransactionDialog(
                                            monthKey: monthKey,
                                            employees: employees,
                                          ),
                                          icon:
                                              const Icon(Icons.add_card_rounded),
                                          label: Text(_tr(
                                              'Add Advance', 'एडवांस जोड़ें')),
                                        )
                                      : null,
                                  body: ListView(
                                    padding: const EdgeInsets.fromLTRB(
                                        12, 12, 12, 88),
                                    children: [
                                      Container(
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(18),
                                          border:
                                              Border.all(color: _surfaceBorder),
                                          boxShadow: [
                                            BoxShadow(
                                              color:
                                                  _teal.withValues(alpha: 0.06),
                                              blurRadius: 16,
                                              offset: const Offset(0, 6),
                                            ),
                                          ],
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.fromLTRB(
                                                      10, 12, 10, 16),
                                              decoration: const BoxDecoration(
                                                gradient: LinearGradient(
                                                  colors: [_teal, _navy],
                                                  begin: Alignment.topLeft,
                                                  end: Alignment.bottomRight,
                                                ),
                                                borderRadius:
                                                    BorderRadius.vertical(
                                                  top: Radius.circular(17),
                                                ),
                                              ),
                                              child: Column(
                                                children: [
                                                  Row(
                                                    children: [
                                                      IconButton(
                                                        icon: const Icon(
                                                          Icons
                                                              .chevron_left_rounded,
                                                          color: Colors.white,
                                                        ),
                                                        onPressed: () =>
                                                            _changeMonth(-1),
                                                      ),
                                                      Expanded(
                                                        child: Column(
                                                          children: [
                                                            Text(
                                                              '${_tr("Payroll", "पेरोल")} • $monthKey',
                                                              style:
                                                                  const TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontSize: 17,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                              ),
                                                            ),
                                                            const SizedBox(
                                                                height: 3),
                                                            Container(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .symmetric(
                                                                horizontal: 10,
                                                                vertical: 2,
                                                              ),
                                                              decoration:
                                                                  BoxDecoration(
                                                                color: Colors
                                                                    .white
                                                                    .withValues(
                                                                        alpha:
                                                                            0.18),
                                                                borderRadius:
                                                                    BorderRadius
                                                                        .circular(
                                                                            99),
                                                              ),
                                                              child: Text(
                                                                isMonthLocked
                                                                    ? _tr(
                                                                        'LOCKED SNAPSHOT',
                                                                        'लॉक रिकॉर्ड')
                                                                    : _tr(
                                                                        'LIVE MONTHLY FIXED',
                                                                        'लाइव मासिक वेतन'),
                                                                style:
                                                                    const TextStyle(
                                                                  color: Colors
                                                                      .white,
                                                                  fontSize:
                                                                      10.5,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                ),
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                      IconButton(
                                                        icon: Icon(
                                                          Icons
                                                              .chevron_right_rounded,
                                                          color: isCurrentMonth
                                                              ? Colors.white30
                                                              : Colors.white,
                                                        ),
                                                        onPressed:
                                                            isCurrentMonth
                                                                ? null
                                                                : () =>
                                                                    _changeMonth(
                                                                        1),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 8),
                                                  Text(
                                                    '₹${totalNet.toStringAsFixed(0)}',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 30,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                  Text(
                                                    '${_tr("Total Net Payable", "कुल देय राशि")} • ${slips.length} ${_tr("staff", "स्टाफ़")}',
                                                    style: const TextStyle(
                                                      color: Colors.white70,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Padding(
                                              padding: const EdgeInsets.all(14),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Expanded(
                                                        child: _miniMetricChip(
                                                          _tr('Base', 'बेस'),
                                                          '₹${totalBase.toStringAsFixed(0)}',
                                                          _teal,
                                                          const Color(
                                                              0xFFE6F4F1),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 6),
                                                      Expanded(
                                                        child: _miniMetricChip(
                                                          'OT+Off',
                                                          '₹${totalExtra.toStringAsFixed(0)}',
                                                          _navy,
                                                          const Color(
                                                              0xFFE8EEF5),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 6),
                                                      Expanded(
                                                        child: _miniMetricChip(
                                                          _tr('Adv', 'एडवांस'),
                                                          '₹${totalAdv.toStringAsFixed(0)}',
                                                          const Color(
                                                              0xFFB45309),
                                                          const Color(
                                                              0xFFFEF3C7),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 12),
                                                  Wrap(
                                                    spacing: 8,
                                                    runSpacing: 8,
                                                    children: [
                                                      if (_isAdmin)
                                                        FilledButton.tonalIcon(
                                                          onPressed: _locking
                                                              ? null
                                                              : () =>
                                                                  _toggleLockMonth(
                                                                    monthKey:
                                                                        monthKey,
                                                                    isCurrentlyLocked:
                                                                        isMonthLocked,
                                                                    slips:
                                                                        slips,
                                                                  ),
                                                          icon: Icon(
                                                            isMonthLocked
                                                                ? Icons
                                                                    .lock_open_rounded
                                                                : Icons
                                                                    .lock_rounded,
                                                            size: 18,
                                                          ),
                                                          label: Text(
                                                            isMonthLocked
                                                                ? _tr(
                                                                    'Unlock Month',
                                                                    'महीना अनलॉक करें')
                                                                : _tr(
                                                                    'Lock Month',
                                                                    'महीना लॉक करें'),
                                                          ),
                                                        ),
                                                      OutlinedButton.icon(
                                                        onPressed: () =>
                                                            _payrollService
                                                                .printMasterMonthlyRegisterPdf(
                                                          store: widget.store,
                                                          monthKey: monthKey,
                                                          slips: slips,
                                                        ),
                                                        icon: const Icon(
                                                            Icons
                                                                .picture_as_pdf_rounded,
                                                            size: 18),
                                                        label: Text(_tr(
                                                            'Register PDF',
                                                            'रजिस्टर PDF')),
                                                      ),
                                                      OutlinedButton.icon(
                                                        onPressed: () =>
                                                            _payrollService
                                                                .shareMonthlyCsvExport(
                                                          store: widget.store,
                                                          monthKey: monthKey,
                                                          slips: slips,
                                                        ),
                                                        icon: const Icon(
                                                            Icons
                                                                .table_chart_outlined,
                                                            size: 18),
                                                        label:
                                                            const Text('CSV'),
                                                      ),
                                                      TextButton.icon(
                                                        onPressed:
                                                            _showCapsuleGuideSheet,
                                                        icon: const Icon(
                                                            Icons
                                                                .help_outline_rounded,
                                                            size: 18),
                                                        label: Text(_tr(
                                                            'P / Off / Net Guide',
                                                            'P / Off / Net का मतलब')),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 6),
                                                  SwitchListTile(
                                                    contentPadding:
                                                        EdgeInsets.zero,
                                                    activeTrackColor: _teal,
                                                    title: Text(
                                                      _tr(
                                                          'Include TEST accounts',
                                                          'TEST अकाउंट दिखाएं'),
                                                      style: const TextStyle(
                                                          fontSize: 13),
                                                    ),
                                                    value: _includeTestAccounts,
                                                    onChanged: (v) => setState(
                                                      () =>
                                                          _includeTestAccounts =
                                                              v,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      for (final slip in slips) ...[
                                        Builder(
                                          builder: (context) {
                                            final empAtt = allAtt
                                                .where((a) => a.uid == slip.uid)
                                                .toList();
                                            final empTx = allTx
                                                .where((t) => t.uid == slip.uid)
                                                .toList();

                                            final lateCount = empAtt
                                                .where((a) => a.lateMinutes > 0)
                                                .length;
                                            final lateMins = empAtt.fold<int>(
                                              0,
                                              (sum, a) => sum + a.lateMinutes,
                                            );
                                            final earlyCount = empAtt
                                                .where((a) =>
                                                    a.earlyLeaveMinutes > 0)
                                                .length;
                                            final earlyMins = empAtt.fold<int>(
                                              0,
                                              (sum, a) =>
                                                  sum + a.earlyLeaveMinutes,
                                            );
                                            final poolUsed = lateMins +
                                                earlyMins +
                                                empAtt.fold<int>(
                                                  0,
                                                  (sum, a) =>
                                                      sum + a.breakMinutes,
                                                );
                                            final graceLimit =
                                                slip.graceMinutesAllowed;
                                            final poolRatio = graceLimit > 0
                                                ? (poolUsed / graceLimit)
                                                    .clamp(0.0, 1.0)
                                                : 0.0;

                                            final hasDuplicateName =
                                                (nameCounts[slip.employeeName
                                                            .trim()
                                                            .toLowerCase()] ??
                                                        0) >
                                                    1;

                                            return Container(
                                              margin: const EdgeInsets.only(
                                                  bottom: 10),
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                                border: Border.all(
                                                    color: _surfaceBorder),
                                              ),
                                              child: InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(16),
                                                onTap: () {
                                                  final emp =
                                                      empByUid[slip.uid];
                                                  if (emp == null) return;
                                                  _openStaffMonthlyRecordSheet(
                                                    emp: emp,
                                                    slip: slip,
                                                    monthKey: monthKey,
                                                    isMonthLocked:
                                                        isMonthLocked,
                                                    empAttendance: empAtt,
                                                    empTransactions: empTx,
                                                  );
                                                },
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.all(14),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .stretch,
                                                    children: [
                                                      Row(
                                                        children: [
                                                          CircleAvatar(
                                                            radius: 20,
                                                            backgroundColor:
                                                                const Color(
                                                                    0xFFE6F4F1),
                                                            foregroundColor:
                                                                _teal,
                                                            child: Text(
                                                              _initials(slip
                                                                  .employeeName),
                                                              style:
                                                                  const TextStyle(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                              ),
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                              width: 10),
                                                          Expanded(
                                                            child: Column(
                                                              crossAxisAlignment:
                                                                  CrossAxisAlignment
                                                                      .start,
                                                              children: [
                                                                Wrap(
                                                                  spacing: 6,
                                                                  crossAxisAlignment:
                                                                      WrapCrossAlignment
                                                                          .center,
                                                                  children: [
                                                                    Text(
                                                                      slip.employeeName,
                                                                      style:
                                                                          const TextStyle(
                                                                        fontSize:
                                                                            15,
                                                                        fontWeight:
                                                                            FontWeight.bold,
                                                                      ),
                                                                    ),
                                                                    if (hasDuplicateName)
                                                                      Container(
                                                                        padding: const EdgeInsets
                                                                            .symmetric(
                                                                          horizontal:
                                                                              6,
                                                                          vertical:
                                                                              2,
                                                                        ),
                                                                        decoration:
                                                                            BoxDecoration(
                                                                          color: const Color(
                                                                              0xFFE8EEF5),
                                                                          borderRadius:
                                                                              BorderRadius.circular(6),
                                                                        ),
                                                                        child:
                                                                            Text(
                                                                          '@${slip.username}',
                                                                          style:
                                                                              const TextStyle(
                                                                            fontSize:
                                                                                10,
                                                                            fontWeight:
                                                                                FontWeight.bold,
                                                                            color:
                                                                                _navy,
                                                                          ),
                                                                        ),
                                                                      ),
                                                                  ],
                                                                ),
                                                                Text(
                                                                  '@${slip.username}',
                                                                  style:
                                                                      const TextStyle(
                                                                    fontSize:
                                                                        12,
                                                                    color: Colors
                                                                        .black54,
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                          Column(
                                                            crossAxisAlignment:
                                                                CrossAxisAlignment
                                                                    .end,
                                                            children: [
                                                              Text(
                                                                '₹${slip.netPayable.toStringAsFixed(0)}',
                                                                style:
                                                                    const TextStyle(
                                                                  fontSize: 19,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .bold,
                                                                  color: _teal,
                                                                ),
                                                              ),
                                                              const SizedBox(
                                                                  height: 4),
                                                              OutlinedButton
                                                                  .icon(
                                                                onPressed: () =>
                                                                    _payrollService
                                                                        .printOrDownloadPayslipPdf(
                                                                  store: widget
                                                                      .store,
                                                                  slip: slip,
                                                                  empTransactions:
                                                                      empTx,
                                                                ),
                                                                style: OutlinedButton
                                                                    .styleFrom(
                                                                  visualDensity:
                                                                      VisualDensity
                                                                          .compact,
                                                                  padding:
                                                                      const EdgeInsets
                                                                          .symmetric(
                                                                    horizontal:
                                                                        10,
                                                                    vertical: 4,
                                                                  ),
                                                                  foregroundColor:
                                                                      _navy,
                                                                  side:
                                                                      const BorderSide(
                                                                    color:
                                                                        _surfaceBorder,
                                                                  ),
                                                                ),
                                                                icon: const Icon(
                                                                  Icons
                                                                      .picture_as_pdf_rounded,
                                                                  size: 14,
                                                                ),
                                                                label: Text(
                                                                  _tr(
                                                                      'PDF Slip',
                                                                      'PDF पर्ची'),
                                                                  style:
                                                                      const TextStyle(
                                                                    fontSize:
                                                                        11,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w600,
                                                                  ),
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ],
                                                      ),
                                                      const SizedBox(
                                                          height: 10),
                                                      Wrap(
                                                        spacing: 6,
                                                        runSpacing: 6,
                                                        children: [
                                                          _miniMetricChip(
                                                            'P',
                                                            '${slip.presentDays}',
                                                            const Color(
                                                                0xFF0F766E),
                                                            const Color(
                                                                0xFFCCFBF1),
                                                          ),
                                                          _miniMetricChip(
                                                            'H',
                                                            '${slip.halfDays}',
                                                            const Color(
                                                                0xFFB45309),
                                                            const Color(
                                                                0xFFFEF3C7),
                                                          ),
                                                          _miniMetricChip(
                                                            'Off',
                                                            '${slip.paidOffDays}',
                                                            const Color(
                                                                0xFF1D4ED8),
                                                            const Color(
                                                                0xFFDBEAFE),
                                                          ),
                                                          _miniMetricChip(
                                                            'Ab',
                                                            '${slip.absentDays}',
                                                            const Color(
                                                                0xFFB91C1C),
                                                            const Color(
                                                                0xFFFEE2E2),
                                                          ),
                                                          _miniMetricChip(
                                                            'Net',
                                                            '${slip.totalNetWorkedHours.toStringAsFixed(1)}h',
                                                            _navy,
                                                            const Color(
                                                                0xFFE8EEF5),
                                                          ),
                                                          _miniMetricChip(
                                                            _tr('Late In',
                                                                'देर से आए'),
                                                            '${lateCount}x • ${lateMins}m',
                                                            const Color(
                                                                0xFFB45309),
                                                            const Color(
                                                                0xFFFEF3C7),
                                                          ),
                                                          _miniMetricChip(
                                                            _tr('Early Out',
                                                                'जल्दी गए'),
                                                            '${earlyCount}x • ${earlyMins}m',
                                                            const Color(
                                                                0xFFB91C1C),
                                                            const Color(
                                                                0xFFFEE2E2),
                                                          ),
                                                          _miniMetricChip(
                                                            'OT',
                                                            '${slip.totalOvertimeMinutes}m',
                                                            const Color(
                                                                0xFF6D28D9),
                                                            const Color(
                                                                0xFFEDE9FE),
                                                          ),
                                                        ],
                                                      ),
                                                      const SizedBox(height: 8),
                                                      Row(
                                                        children: [
                                                          Expanded(
                                                            child: Text(
                                                              '${_tr("Base", "बेस")} ₹${slip.earnedBasePay.toStringAsFixed(0)} • ${_tr("Adv", "एडवांस")} ₹${slip.advanceTotal.toStringAsFixed(0)} • ${_tr("Ded", "कटौती")} ₹${(slip.deductionTotal + slip.shortfallPenalty).toStringAsFixed(0)}',
                                                              style:
                                                                  const TextStyle(
                                                                fontSize: 12,
                                                                color: Colors
                                                                    .black54,
                                                              ),
                                                            ),
                                                          ),
                                                          Text(
                                                            _tr('Month Record',
                                                                'पूरा रिकॉर्ड'),
                                                            style:
                                                                const TextStyle(
                                                              fontSize: 12,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .bold,
                                                              color: _teal,
                                                            ),
                                                          ),
                                                          const Icon(
                                                            Icons
                                                                .chevron_right_rounded,
                                                            size: 18,
                                                            color: _teal,
                                                          ),
                                                        ],
                                                      ),
                                                      const SizedBox(height: 6),
                                                      ClipRRect(
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(99),
                                                        child:
                                                            LinearProgressIndicator(
                                                          value: poolRatio,
                                                          minHeight: 4,
                                                          backgroundColor:
                                                              const Color(
                                                                  0xFFE2E8F0),
                                                          valueColor:
                                                              AlwaysStoppedAnimation<
                                                                  Color>(
                                                            poolRatio >= 1.0
                                                                ? const Color(
                                                                    0xFFB91C1C)
                                                                : poolRatio >=
                                                                        0.75
                                                                    ? const Color(
                                                                        0xFFB45309)
                                                                    : _teal,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              },
                            );
                          },
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}
