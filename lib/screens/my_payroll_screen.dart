import 'package:flutter/material.dart';
import '../models/attendance_model.dart';
import '../models/employee_model.dart';
import '../models/payroll_models.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
import '../services/attendance_service.dart';
import '../services/payroll_service.dart';
import '../services/store_service.dart';

class MyPayrollScreen extends StatefulWidget {
  final EmployeeModel employee;
  final StoreModel store;

  const MyPayrollScreen({
    super.key,
    required this.employee,
    required this.store,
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

  void _changeMonth(int delta) {
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + delta);
    final now = DateTime.now();
    if (next.year > now.year ||
        (next.year == now.year && next.month > now.month)) {
      return;
    }
    setState(() => _selectedMonth = next);
  }

  String _maskMoney(double value) {
    if (!_revealAmounts) return '₹••••';
    return '₹${value.toStringAsFixed(0)}';
  }

  String _friendlyStatusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'present':
        return 'Present';
      case 'half_day':
        return 'Half Day';
      case 'absent':
        return 'Absent';
      case 'paid_off':
        return 'Paid Off';
      case 'leave':
        return 'Paid Leave';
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
        : 'Not Punched Out';

    final parts = <String>[
      'Punch In $inStr',
      'Punch Out $outStr',
      'Worked ${a.workedHours.toStringAsFixed(1)}h',
      if (a.breakMinutes > 0) 'Break ${a.breakMinutes}m',
      if (a.lateMinutes > 0) 'Late Arrival ${a.lateMinutes}m',
      if (a.earlyLeaveMinutes > 0) 'Left Early ${a.earlyLeaveMinutes}m',
      if (a.overtimeMinutes > 0) 'Overtime ${a.overtimeMinutes}m',
      if (a.isManualOverride) 'Edited by Admin',
    ];
    return parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final monthKey = PayrollService.formatMonthKey(_selectedMonth);
    final now = DateTime.now();
    final isCurrentMonth =
        _selectedMonth.year == now.year && _selectedMonth.month == now.month;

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
                    final overrides =
                        ovSnap.data ?? const <String, Map<String, dynamic>>{};

                    return StreamBuilder<List<StaffTransactionModel>>(
                      stream: _payrollService.streamMonthlyTransactions(
                        widget.store.storeId,
                        monthKey,
                      ),
                      builder: (context, txSnap) {
                        final myTx =
                            (txSnap.data ?? const <StaffTransactionModel>[])
                                .where((t) => t.uid == widget.employee.uid)
                                .toList();

                        final slip = lockedMap[widget.employee.uid] ??
                            _payrollService.calculateEmployeePayroll(
                              store: widget.store,
                              emp: widget.employee,
                              shift: myShift,
                              monthKey: monthKey,
                              allAttendance: myAtt,
                              allTransactions: myTx,
                              dayOverrides: overrides,
                              isMonthLocked: isMonthLocked,
                            );

                        final attendedEquivalent =
                            slip.presentDays + (slip.halfDays * 0.5);
                        final minDays =
                            widget.store.minDaysForFullGracePool.clamp(1, 31);
                        final isPoolUnlocked = attendedEquivalent >= minDays;
                        final daysRemaining =
                            (minDays - attendedEquivalent).clamp(0.0, 31.0);

                        final lateMinsTotal = myAtt.fold<int>(
                          0,
                          (sum, a) => sum + a.lateMinutes,
                        );
                        final earlyMinsTotal = myAtt.fold<int>(
                          0,
                          (sum, a) => sum + a.earlyLeaveMinutes,
                        );
                        final breakMinsTotal = myAtt.fold<int>(
                          0,
                          (sum, a) => sum + a.breakMinutes,
                        );
                        final graceUsed =
                            lateMinsTotal + earlyMinsTotal + breakMinsTotal;
                        final graceLimit = slip.graceMinutesAllowed;
                        final graceLeft =
                            (graceLimit - graceUsed).clamp(0, graceLimit);
                        final graceProgress = graceLimit > 0
                            ? (graceUsed / graceLimit).clamp(0.0, 1.0)
                            : 0.0;

                        final extraHours =
                            (slip.totalNetWorkedHours - (slip.presentDays * 8))
                                .clamp(0.0, 999.0);

                        return ListView(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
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
                                crossAxisAlignment: CrossAxisAlignment.stretch,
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
                                    child: Column(
                                      children: [
                                        Row(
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
                                                    'My Attendance • $monthKey',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 17,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 10,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: Colors.white
                                                          .withValues(
                                                              alpha: 0.18),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              99),
                                                    ),
                                                    child: Text(
                                                      isMonthLocked
                                                          ? 'LOCKED PAYSLIP'
                                                          : 'MONTHLY FIXED',
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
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
                                      ],
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(14),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: [
                                            _countPill(
                                              'Present: ${slip.presentDays}',
                                              const Color(0xFF0F766E),
                                              const Color(0xFFCCFBF1),
                                            ),
                                            _countPill(
                                              'Half Day: ${slip.halfDays}',
                                              const Color(0xFFB45309),
                                              const Color(0xFFFEF3C7),
                                            ),
                                            _countPill(
                                              'Absent: ${slip.absentDays}',
                                              const Color(0xFFB91C1C),
                                              const Color(0xFFFEE2E2),
                                            ),
                                            _countPill(
                                              'Late Arrivals: ${lateMinsTotal}m',
                                              const Color(0xFFB45309),
                                              const Color(0xFFFEF3C7),
                                            ),
                                            _countPill(
                                              'Early Departures: ${earlyMinsTotal}m',
                                              const Color(0xFFB91C1C),
                                              const Color(0xFFFEE2E2),
                                            ),
                                            _countPill(
                                              'Extra Hrs: ${extraHours.toStringAsFixed(1)}h',
                                              _navy,
                                              const Color(0xFFE8EEF5),
                                            ),
                                            _countPill(
                                              'Overtime: ${slip.totalOvertimeMinutes}m',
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
                                              color: const Color(0xFFFCD34D),
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  const Icon(
                                                    Icons.hourglass_bottom_rounded,
                                                    size: 18,
                                                    color: Color(0xFFB45309),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      isPoolUnlocked
                                                          ? 'Grace Pool Active: ${graceLeft}m left of ${graceLimit}m'
                                                          : 'Be present ${daysRemaining % 1 == 0 ? daysRemaining.toInt() : daysRemaining.toStringAsFixed(1)} more days to activate ${graceLimit}m grace minutes',
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 13.5,
                                                        color:
                                                            Color(0xFF78350F),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 8),
                                              ClipRRect(
                                                borderRadius:
                                                    BorderRadius.circular(99),
                                                child: LinearProgressIndicator(
                                                  value: isPoolUnlocked
                                                      ? graceProgress
                                                      : (attendedEquivalent /
                                                              minDays)
                                                          .clamp(0.0, 1.0),
                                                  minHeight: 7,
                                                  backgroundColor:
                                                      const Color(0xFFE5E7EB),
                                                  valueColor:
                                                      const AlwaysStoppedAnimation<
                                                          Color>(
                                                    Color(0xFFD97706),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                'Progress: ${attendedEquivalent % 1 == 0 ? attendedEquivalent.toInt() : attendedEquivalent.toStringAsFixed(1)} / $minDays days (Half day = 0.5) • Grace Used: ${graceUsed}m (Late ${lateMinsTotal}m + Early ${earlyMinsTotal}m + Break ${breakMinsTotal}m)',
                                                style: const TextStyle(
                                                  fontSize: 11.5,
                                                  color: Color(0xFF78350F),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                'Net Payable: ${_maskMoney(slip.netPayable)}',
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.bold,
                                                  color: _navy,
                                                ),
                                              ),
                                            ),
                                            TextButton.icon(
                                              onPressed: () => setState(() =>
                                                  _revealAmounts =
                                                      !_revealAmounts),
                                              icon: Icon(
                                                _revealAmounts
                                                    ? Icons.visibility_off_rounded
                                                    : Icons.visibility_rounded,
                                                size: 18,
                                              ),
                                              label: Text(_revealAmounts
                                                  ? 'Hide Amounts'
                                                  : 'Show Amounts'),
                                            ),
                                          ],
                                        ),
                                        OutlinedButton.icon(
                                          onPressed: () => _payrollService
                                              .printOrDownloadPayslipPdf(
                                            store: widget.store,
                                            slip: slip,
                                            empTransactions: myTx,
                                          ),
                                          icon: const Icon(
                                              Icons.picture_as_pdf_rounded),
                                          label: const Text(
                                              'Download PDF Payslip'),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              'Daily Attendance Log',
                              style: TextStyle(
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
                                child: const Text(
                                  'No attendance records for this month yet.',
                                  style: TextStyle(color: Colors.black54),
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
                                      margin: const EdgeInsets.only(bottom: 8),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(12),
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
                                                color:
                                                    stColor.withValues(alpha: 0.14),
                                                borderRadius:
                                                    BorderRadius.circular(99),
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
