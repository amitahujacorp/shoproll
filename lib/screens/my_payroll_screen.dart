import 'package:flutter/material.dart';
import '../models/attendance_model.dart';
import '../models/employee_model.dart';
import '../models/payroll_models.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
import '../services/attendance_service.dart';
import '../services/locale_service.dart';
import '../services/payroll_service.dart';
import '../services/store_service.dart';

class MyPayrollScreen extends StatefulWidget {
  final EmployeeModel employee;
  final StoreModel store;
  final String appVersion;

  const MyPayrollScreen({
    super.key,
    required this.employee,
    required this.store,
    this.appVersion = 'v0.7.0',
  });

  @override
  State<MyPayrollScreen> createState() => _MyPayrollScreenState();
}

class _MyPayrollScreenState extends State<MyPayrollScreen> {
  static const Color _teal = Color(0xFF0B5E58);
  static const Color _navy = Color(0xFF1E3A5F);
  static const Color _surfaceBorder = Color(0xFFD6E2DF);

  final PayrollService _payrollService = PayrollService();
  final StoreService _storeService = StoreService();

  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  bool _revealAmounts = false;

  String _tr(String en, String hi) => appLocaleController.tr(en, hi);

  bool get _canViewPayslip =>
      widget.employee.role == 'manager' ||
      widget.employee.role == 'admin' ||
      widget.store.showEarningsToEmployees;

  void _changeMonth(int delta) {
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + delta);
    final now = DateTime.now();
    if (next.year > now.year ||
        (next.year == now.year && next.month > now.month)) {
      return;
    }
    setState(() {
      _selectedMonth = next;
      _revealAmounts = false;
    });
  }

  String _maskMoney(double value) {
    if (!_revealAmounts) return '₹••••';
    return '₹${value.toStringAsFixed(0)}';
  }

  String _friendlyStatusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'present':
        return _tr('Present', 'उपस्थित');
      case 'half_day':
        return _tr('Half Day', 'आधा दिन');
      case 'absent':
        return _tr('Absent', 'अनुपस्थित');
      case 'paid_off':
        return _tr('Paid Off', 'पेड छुट्टी');
      case 'leave':
        return _tr('Paid Leave', 'मंज़ूर छुट्टी');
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

  String _formatAttendanceDetail(AttendanceModel a) {
    final inStr = a.punchInTime != null
        ? AttendanceService.formatTime24(a.punchInTime!)
        : '--:--';
    final outStr = a.punchOutTime != null
        ? AttendanceService.formatTime24(a.punchOutTime!)
        : _tr('Not Punched Out', 'आउट नहीं हुआ');

    final parts = <String>[
      '${_tr("In", "इन")} $inStr',
      '${_tr("Out", "आउट")} $outStr',
      '${_tr("Net", "नेट")} ${a.workedHours.toStringAsFixed(1)}h',
      if (a.breakMinutes > 0) '${_tr("Break", "ब्रेक")} ${a.breakMinutes}m',
      if (a.lateMinutes > 0) '${_tr("Late In", "देर से आए")} ${a.lateMinutes}m',
      if (a.earlyLeaveMinutes > 0)
        '${_tr("Early Out", "जल्दी गए")} ${a.earlyLeaveMinutes}m',
      if (a.overtimeMinutes > 0)
        '${_tr("Overtime", "ओवरटाइम")} ${a.overtimeMinutes}m',
      if (a.isManualOverride) _tr('Edited by Admin', 'एडमिन ने बदला'),
    ];
    return parts.join(' • ');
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

  @override
  Widget build(BuildContext context) {
    final monthKey = PayrollService.formatMonthKey(_selectedMonth);
    final now = DateTime.now();
    final isCurrentMonth =
        _selectedMonth.year == now.year && _selectedMonth.month == now.month;

    return ValueListenableBuilder<Locale>(
      valueListenable: appLocaleController,
      builder: (context, locale, _) {
        return StreamBuilder<List<ShiftModel>>(
          stream: _storeService.streamShifts(widget.store.storeId),
          builder: (context, shiftSnap) {
            final shifts = shiftSnap.data ?? const <ShiftModel>[];
            ShiftModel? myShift;
            for (final s in shifts) {
              if (s.shiftId == widget.employee.shiftId) {
                myShift = s;
                break;
              }
            }
            myShift ??= shifts.isNotEmpty ? shifts.first : null;

            return StreamBuilder<LockedSlipMap>(
              stream: _payrollService.streamLockedMonthSnapshots(
                widget.store.storeId,
                monthKey,
              ),
              builder: (context, lockSnap) {
                final lockedMap =
                    lockSnap.data ?? const <String, MonthlyPayslipSummary>{};
                final isMonthLocked = lockedMap.isNotEmpty;

                return StreamBuilder<List<AttendanceModel>>(
                  stream: _payrollService.streamMonthlyAttendance(
                    widget.store.storeId,
                    monthKey,
                  ),
                  builder: (context, attSnap) {
                    final myAtt = (attSnap.data ?? const <AttendanceModel>[])
                        .where((a) => a.uid == widget.employee.uid)
                        .toList()
                      ..sort((a, b) => b.date.compareTo(a.date));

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
                            final allMyTx =
                                (txSnap.data ?? const <StaffTransactionModel>[])
                                    .where((t) => t.uid == widget.employee.uid)
                                    .toList();
                            final myVisibleTx = allMyTx
                                .where(
                                    (t) => !t.txId.startsWith('loan_rec_'))
                                .toList();

                            final slip = lockedMap[widget.employee.uid] ??
                                _payrollService.calculateEmployeePayroll(
                                  store: widget.store,
                                  emp: widget.employee,
                                  shift: myShift,
                                  monthKey: monthKey,
                                  allAttendance: myAtt,
                                  allTransactions: allMyTx,
                                  dayOverrides: overrides,
                                  isMonthLocked: isMonthLocked,
                                );

                            final lateCount =
                                myAtt.where((a) => a.lateMinutes > 0).length;
                            final lateMinsTotal = myAtt.fold<int>(
                              0,
                              (sum, a) => sum + a.lateMinutes,
                            );
                            final earlyCount = myAtt
                                .where((a) => a.earlyLeaveMinutes > 0)
                                .length;
                            final earlyMinsTotal = myAtt.fold<int>(
                              0,
                              (sum, a) => sum + a.earlyLeaveMinutes,
                            );
                            final breakMinsTotal = myAtt.fold<int>(
                              0,
                              (sum, a) => sum + a.breakMinutes,
                            );

                            final attendedEquivalent =
                                slip.presentDays + (slip.halfDays * 0.5);
                            final minDays = widget.store.minDaysForFullGracePool
                                .clamp(1, 31);
                            final isPoolUnlocked =
                                attendedEquivalent >= minDays;
                            final daysRemaining = (minDays - attendedEquivalent)
                                .clamp(0.0, 31.0);
                            final graceUsed = lateMinsTotal +
                                earlyMinsTotal +
                                breakMinsTotal;
                            final graceLimit = slip.graceMinutesAllowed;
                            final graceLeft =
                                (graceLimit - graceUsed).clamp(0, graceLimit);
                            final graceProgress = graceLimit > 0
                                ? (graceUsed / graceLimit).clamp(0.0, 1.0)
                                : 0.0;

                            return ListView(
                              padding:
                                  const EdgeInsets.fromLTRB(12, 12, 12, 32),
                              children: [
                                Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(color: _surfaceBorder),
                                    boxShadow: [
                                      BoxShadow(
                                        color: _teal.withValues(alpha: 0.06),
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
                                        padding: const EdgeInsets.fromLTRB(
                                            10, 14, 10, 16),
                                        decoration: const BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: [_teal, _navy],
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                          ),
                                          borderRadius: BorderRadius.vertical(
                                            top: Radius.circular(17),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            IconButton(
                                              icon: const Icon(
                                                Icons.chevron_left_rounded,
                                                color: Colors.white,
                                              ),
                                              onPressed: () => _changeMonth(-1),
                                            ),
                                            Expanded(
                                              child: Column(
                                                children: [
                                                  Text(
                                                    '${widget.employee.fullName} • $monthKey',
                                                    textAlign: TextAlign.center,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 16,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 3),
                                                  Text(
                                                    '@${widget.employee.username} • ${widget.appVersion}',
                                                    style: const TextStyle(
                                                      color: Colors.white70,
                                                      fontSize: 11.5,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            IconButton(
                                              icon: Icon(
                                                Icons.chevron_right_rounded,
                                                color: isCurrentMonth
                                                    ? Colors.white30
                                                    : Colors.white,
                                              ),
                                              onPressed: isCurrentMonth
                                                  ? null
                                                  : () => _changeMonth(1),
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
                                            Align(
                                              alignment: Alignment.centerLeft,
                                              child: TextButton.icon(
                                                onPressed:
                                                    _showCapsuleGuideSheet,
                                                icon: const Icon(
                                                    Icons.help_outline_rounded,
                                                    size: 18),
                                                label: Text(_tr(
                                                    'What do P / Off / Net mean?',
                                                    'P / Off / Net का मतलब')),
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 6,
                                              children: [
                                                _countPill(
                                                  'P: ${slip.presentDays}',
                                                  const Color(0xFF0F766E),
                                                  const Color(0xFFCCFBF1),
                                                ),
                                                _countPill(
                                                  'H: ${slip.halfDays}',
                                                  const Color(0xFFB45309),
                                                  const Color(0xFFFEF3C7),
                                                ),
                                                _countPill(
                                                  'Off: ${slip.paidOffDays}',
                                                  const Color(0xFF1D4ED8),
                                                  const Color(0xFFDBEAFE),
                                                ),
                                                _countPill(
                                                  'Ab: ${slip.absentDays}',
                                                  const Color(0xFFB91C1C),
                                                  const Color(0xFFFEE2E2),
                                                ),
                                                _countPill(
                                                  'Net: ${slip.totalNetWorkedHours.toStringAsFixed(1)}h',
                                                  _navy,
                                                  const Color(0xFFE8EEF5),
                                                ),
                                                _countPill(
                                                  '${_tr("Late In", "देर से आए")}: ${lateCount}x • ${lateMinsTotal}m',
                                                  const Color(0xFFB45309),
                                                  const Color(0xFFFEF3C7),
                                                ),
                                                _countPill(
                                                  '${_tr("Early Out", "जल्दी गए")}: ${earlyCount}x • ${earlyMinsTotal}m',
                                                  const Color(0xFFB91C1C),
                                                  const Color(0xFFFEE2E2),
                                                ),
                                                _countPill(
                                                  'OT: ${slip.totalOvertimeMinutes}m',
                                                  const Color(0xFF6D28D9),
                                                  const Color(0xFFEDE9FE),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 12),
                                            Container(
                                              padding: const EdgeInsets.all(12),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFFFFBEB),
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                                border: Border.all(
                                                  color:
                                                      const Color(0xFFFCD34D),
                                                ),
                                              ),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    isPoolUnlocked
                                                        ? _tr(
                                                            'Grace Pool: ${graceLeft}m left of ${graceLimit}m',
                                                            'ग्रेस पूल: ${graceLimit}m में से ${graceLeft}m बाक़ी',
                                                          )
                                                        : _tr(
                                                            'Work ${daysRemaining % 1 == 0 ? daysRemaining.toInt() : daysRemaining.toStringAsFixed(1)} more days to unlock ${graceLimit}m grace pool',
                                                            '${graceLimit}m ग्रेस पूल के लिए ${daysRemaining % 1 == 0 ? daysRemaining.toInt() : daysRemaining.toStringAsFixed(1)} दिन और काम करें',
                                                          ),
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 13,
                                                      color: Color(0xFF78350F),
                                                    ),
                                                  ),
                                                  const SizedBox(height: 6),
                                                  ClipRRect(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            99),
                                                    child:
                                                        LinearProgressIndicator(
                                                      value: isPoolUnlocked
                                                          ? graceProgress
                                                          : (attendedEquivalent /
                                                                  minDays)
                                                              .clamp(0.0, 1.0),
                                                      minHeight: 7,
                                                      backgroundColor:
                                                          const Color(
                                                              0xFFE5E7EB),
                                                      valueColor:
                                                          const AlwaysStoppedAnimation<
                                                              Color>(
                                                        Color(0xFFD97706),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(height: 6),
                                                  Text(
                                                    '${_tr("Grace Used", "उपयोग किए गए ग्रेस मिनट")}: ${graceUsed}m (Late ${lateMinsTotal}m + Early ${earlyMinsTotal}m + Break ${breakMinsTotal}m)',
                                                    style: const TextStyle(
                                                      fontSize: 11.5,
                                                      color: Color(0xFF78350F),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(height: 12),
                                            if (_canViewPayslip) ...[
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      '${_tr("Net Payable", "कुल देय")}: ${_maskMoney(slip.netPayable)}',
                                                      style: const TextStyle(
                                                        fontSize: 15,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        color: _navy,
                                                      ),
                                                    ),
                                                  ),
                                                  TextButton.icon(
                                                    onPressed: () => setState(
                                                        () => _revealAmounts =
                                                            !_revealAmounts),
                                                    icon: Icon(
                                                      _revealAmounts
                                                          ? Icons
                                                              .visibility_off_rounded
                                                          : Icons
                                                              .visibility_rounded,
                                                      size: 18,
                                                    ),
                                                    label: Text(
                                                      _revealAmounts
                                                          ? _tr('Hide', 'छुपाएं')
                                                          : _tr('Show', 'दिखाएं'),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              OutlinedButton.icon(
                                                onPressed: () => _payrollService
                                                    .printOrDownloadPayslipPdf(
                                                  store: widget.store,
                                                  slip: slip,
                                                  empTransactions: myVisibleTx,
                                                ),
                                                icon: const Icon(Icons
                                                    .picture_as_pdf_rounded),
                                                label: Text(
                                                  _tr('Download PDF Payslip',
                                                      'PDF पे-स्लिप डाउनलोड करें'),
                                                ),
                                              ),
                                            ] else
                                              Container(
                                                padding: const EdgeInsets.all(12),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFF1F5F9),
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                  border: Border.all(
                                                    color:
                                                        const Color(0xFFCBD5E1),
                                                  ),
                                                ),
                                                child: Text(
                                                  _tr(
                                                    'Earnings display is currently turned off in store settings.',
                                                    'स्टोर सेटिंग्स में वेतन राशि देखना फिलहाल बंद है।',
                                                  ),
                                                  style: const TextStyle(
                                                    fontSize: 12.5,
                                                    color: _navy,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  _tr('Daily Attendance Log',
                                      'रोज़ाना हाज़िरी रिकॉर्ड'),
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: _navy,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                if (myAtt.isEmpty)
                                  Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(color: _surfaceBorder),
                                    ),
                                    child: Text(
                                      _tr('No attendance records for this month yet.',
                                          'इस महीने अभी कोई हाज़िरी नहीं है।'),
                                      style: const TextStyle(
                                          color: Colors.black54),
                                    ),
                                  )
                                else
                                  for (final a in myAtt) ...[
                                    Builder(
                                      builder: (context) {
                                        final stColor = _statusColor(a.status);
                                        final prettyDate = AttendanceService
                                            .formatDateKeyWithDay(a.date)
                                            .replaceFirst(',', ', ');
                                        return Container(
                                          margin:
                                              const EdgeInsets.only(bottom: 8),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            border: Border(
                                              left: BorderSide(
                                                  color: stColor, width: 4),
                                              top: const BorderSide(
                                                  color: _surfaceBorder),
                                              right: const BorderSide(
                                                  color: _surfaceBorder),
                                              bottom: const BorderSide(
                                                  color: _surfaceBorder),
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
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                ),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 8,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: stColor.withValues(
                                                        alpha: 0.14),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            99),
                                                  ),
                                                  child: Text(
                                                    _friendlyStatusLabel(
                                                        a.status),
                                                    style: TextStyle(
                                                      color: stColor,
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            subtitle: Padding(
                                              padding:
                                                  const EdgeInsets.only(top: 4),
                                              child: Text(
                                                _formatAttendanceDetail(a),
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  height: 1.35,
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                              ],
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

  Widget _countPill(String text, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: fg,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
