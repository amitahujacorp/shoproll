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

  ShiftModel? _resolveShift(List<ShiftModel> shifts) {
    for (final s in shifts) {
      if (s.shiftId == widget.employee.shiftId) return s;
    }
    return shifts.isNotEmpty ? shifts.first : null;
  }

  String _money(double val) =>
      _revealAmounts ? '₹${val.toStringAsFixed(0)}' : '₹••••';

  Widget _statChip(String label, String value, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          color: fg,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final monthKey = PayrollService.formatMonthKey(_selectedMonth);
    final now = DateTime.now();
    final todayKey = AttendanceService.formatDateKey(now);
    final isCurrentMonth =
        _selectedMonth.year == now.year && _selectedMonth.month == now.month;
    final canViewEarnings = widget.store.showEarningsToEmployees;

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
            final lockedMap =
                lockSnap.data ?? const <String, MonthlyPayslipSummary>{};
            final isMonthLocked = lockedMap.isNotEmpty;

            return StreamBuilder<List<AttendanceModel>>(
              stream: _payrollService.streamMonthlyAttendance(
                widget.store.storeId,
                monthKey,
              ),
              builder: (context, attSnap) {
                final allAtt = attSnap.data ?? const <AttendanceModel>[];
                final empAtt =
                    allAtt.where((a) => a.uid == widget.employee.uid).toList();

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
                        final empTx = (txSnap.data ??
                                const <StaffTransactionModel>[])
                            .where((t) => t.uid == widget.employee.uid)
                            .toList();

                        final lockedSlip = lockedMap[widget.employee.uid];
                        final slip = lockedSlip ??
                            _payrollService.calculateEmployeePayroll(
                              store: widget.store,
                              emp: widget.employee,
                              shift: _resolveShift(shifts),
                              monthKey: monthKey,
                              allAttendance: allAtt,
                              allTransactions: empTx,
                              dayOverrides: overrides,
                              isMonthLocked: isMonthLocked,
                            );

                        int usedTodayPool = 0;
                        int totalPoolUsed = 0;
                        for (final a in empAtt) {
                          final dayPool = a.lateMinutes +
                              a.earlyLeaveMinutes +
                              a.breakMinutes;
                          totalPoolUsed += dayPool;
                          if (a.date == todayKey) usedTodayPool += dayPool;
                        }

                        final targetPoolMinutes =
                            widget.employee.monthlyGraceMinutes > 0
                                ? widget.employee.monthlyGraceMinutes
                                : widget.store.defaultMonthlyGraceMinutes;
                        final minDays =
                            widget.store.minDaysForFullGracePool.clamp(1, 31);
                        final attendedEquivalent =
                            slip.presentDays + (slip.halfDays * 0.5);
                        final isPoolUnlocked = attendedEquivalent >= minDays;
                        final daysRemaining =
                            (minDays - attendedEquivalent).clamp(0.0, 31.0);
                        final daysRemainingLabel = daysRemaining % 1 == 0
                            ? daysRemaining.toInt().toString()
                            : daysRemaining.toStringAsFixed(1);

                        final remainingPool = (targetPoolMinutes - totalPoolUsed)
                            .clamp(0, targetPoolMinutes);
                        final unlockRatio =
                            (attendedEquivalent / minDays).clamp(0.0, 1.0);
                        final usageRatio = targetPoolMinutes > 0
                            ? (totalPoolUsed / targetPoolMinutes)
                                .clamp(0.0, 1.0)
                            : 0.0;

                        final extraHoursWorked =
                            (slip.totalNetWorkedHours + slip.weeklyOffExtraHours)
                                .toStringAsFixed(1);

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
                                        10, 12, 10, 16),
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
                                                    canViewEarnings
                                                        ? 'My Payroll • $monthKey'
                                                        : 'My Attendance • $monthKey',
                                                    textAlign: TextAlign.center,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 17,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 3),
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
                                                      lockedSlip != null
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
                                        if (canViewEarnings) ...[
                                          const SizedBox(height: 8),
                                          Text(
                                            _money(slip.netPayable),
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 30,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          FilledButton.tonalIcon(
                                            style: FilledButton.styleFrom(
                                              backgroundColor: Colors.white24,
                                              foregroundColor: Colors.white,
                                            ),
                                            onPressed: () => setState(
                                              () => _revealAmounts =
                                                  !_revealAmounts,
                                            ),
                                            icon: Icon(
                                              _revealAmounts
                                                  ? Icons.visibility_off_rounded
                                                  : Icons.visibility_rounded,
                                              size: 18,
                                            ),
                                            label: Text(
                                              _revealAmounts
                                                  ? 'Hide Amounts'
                                                  : 'Show Amounts',
                                            ),
                                          ),
                                        ],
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
                                            _statChip(
                                              'Present',
                                              '${slip.presentDays}',
                                              const Color(0xFF0F766E),
                                              const Color(0xFFCCFBF1),
                                            ),
                                            _statChip(
                                              'Half Day',
                                              '${slip.halfDays}',
                                              const Color(0xFFB45309),
                                              const Color(0xFFFEF3C7),
                                            ),
                                            _statChip(
                                              'Absent',
                                              '${slip.absentDays}',
                                              const Color(0xFFB91C1C),
                                              const Color(0xFFFEE2E2),
                                            ),
                                            _statChip(
                                              'Extra Hrs',
                                              '${extraHoursWorked}h',
                                              _navy,
                                              const Color(0xFFE8EEF5),
                                            ),
                                            _statChip(
                                              'Overtime',
                                              '${slip.totalOvertimeMinutes}m',
                                              const Color(0xFF6D28D9),
                                              const Color(0xFFEDE9FE),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 14),
                                        Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: isPoolUnlocked
                                                ? const Color(0xFFE6F4F1)
                                                : const Color(0xFFFFFBEB),
                                            borderRadius:
                                                BorderRadius.circular(14),
                                            border: Border.all(
                                              color: isPoolUnlocked
                                                  ? const Color(0xFFB7DFD7)
                                                  : const Color(0xFFFDE68A),
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Icon(
                                                    isPoolUnlocked
                                                        ? Icons
                                                            .verified_rounded
                                                        : Icons
                                                            .hourglass_bottom_rounded,
                                                    size: 18,
                                                    color: isPoolUnlocked
                                                        ? _teal
                                                        : const Color(
                                                            0xFFB45309),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      isPoolUnlocked
                                                          ? 'Grace Pool Unlocked (${targetPoolMinutes}m)'
                                                          : 'Be present $daysRemainingLabel more days to activate ${targetPoolMinutes}m grace minutes',
                                                      style: TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 13,
                                                        color: isPoolUnlocked
                                                            ? _teal
                                                            : const Color(
                                                                0xFF92400E),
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
                                                      ? usageRatio
                                                      : unlockRatio,
                                                  minHeight: 7,
                                                  backgroundColor:
                                                      Colors.black12,
                                                  valueColor:
                                                      AlwaysStoppedAnimation<
                                                          Color>(
                                                    isPoolUnlocked
                                                        ? (usageRatio >= 1.0
                                                            ? const Color(
                                                                0xFFB91C1C)
                                                            : _teal)
                                                        : const Color(
                                                            0xFFD97706),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(height: 8),
                                              Text(
                                                isPoolUnlocked
                                                    ? 'Used Today: ${usedTodayPool}m  •  Total Used: ${totalPoolUsed}m  •  Remaining: ${remainingPool}m'
                                                    : 'Progress: ${attendedEquivalent % 1 == 0 ? attendedEquivalent.toInt() : attendedEquivalent.toStringAsFixed(1)} / $minDays days (Half day = 0.5)  •  Pool Used So Far: ${totalPoolUsed}m',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.black87,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (canViewEarnings) ...[
                                          const SizedBox(height: 12),
                                          OutlinedButton.icon(
                                            style: OutlinedButton.styleFrom(
                                              minimumSize:
                                                  const Size.fromHeight(44),
                                              foregroundColor: _teal,
                                              side: const BorderSide(
                                                  color: _teal),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                            ),
                                            onPressed: () => _payrollService
                                                .printOrDownloadPayslipPdf(
                                              store: widget.store,
                                              slip: slip,
                                              empTransactions: empTx,
                                            ),
                                            icon: const Icon(
                                                Icons.picture_as_pdf_rounded),
                                            label: const Text(
                                                'Download PDF Payslip'),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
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
}
