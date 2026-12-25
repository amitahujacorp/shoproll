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
                        final poolLimit = slip.graceMinutesAllowed > 0
                            ? slip.graceMinutesAllowed
                            : widget.store.defaultMonthlyGraceMinutes;
                        final remainingPool =
                            (poolLimit - totalPoolUsed).clamp(0, poolLimit);
                        final extraHoursWorked =
                            (slip.totalNetWorkedHours + slip.weeklyOffExtraHours)
                                .toStringAsFixed(1);

                        return ListView(
                          padding: const EdgeInsets.all(14),
                          children: [
                            Card(
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: const BorderSide(color: Color(0xFFDCE5E2)),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        IconButton(
                                          icon: const Icon(
                                              Icons.chevron_left_rounded),
                                          onPressed: () => _changeMonth(-1),
                                        ),
                                        Expanded(
                                          child: Column(
                                            children: [
                                              Text(
                                                canViewEarnings
                                                    ? 'My Payroll ($monthKey)'
                                                    : 'My Attendance ($monthKey)',
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              Text(
                                                lockedSlip != null
                                                    ? 'LOCKED'
                                                    : 'MONTHLY FIXED',
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color: Colors.black54,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          icon: const Icon(
                                              Icons.chevron_right_rounded),
                                          onPressed: isCurrentMonth
                                              ? null
                                              : () => _changeMonth(1),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 12,
                                      runSpacing: 6,
                                      children: [
                                        Text('Present: ${slip.presentDays}'),
                                        Text('Half Day: ${slip.halfDays}'),
                                        Text('Absent: ${slip.absentDays}'),
                                        Text('Extra Hrs: ${extraHoursWorked}h'),
                                        Text(
                                            'Overtime: ${slip.totalOvertimeMinutes}m'),
                                      ],
                                    ),
                                    const Divider(height: 18),
                                    const Text(
                                      'Monthly Grace Pool',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Used Today: ${usedTodayPool}m  •  Total Used: ${totalPoolUsed}m  •  Left: ${remainingPool}m (of ${poolLimit}m)',
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                    if (canViewEarnings) ...[
                                      const Divider(height: 18),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          const Text(
                                            'Net Payable',
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          FilledButton.tonalIcon(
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
                                                  ? 'Hide'
                                                  : 'Show Amounts',
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        _money(slip.netPayable),
                                        style: const TextStyle(
                                          fontSize: 24,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF0B5E58),
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      OutlinedButton.icon(
                                        onPressed: () => _payrollService
                                            .printOrDownloadPayslipPdf(
                                          store: widget.store,
                                          slip: slip,
                                          empTransactions: empTx,
                                        ),
                                        icon: const Icon(
                                            Icons.picture_as_pdf_rounded),
                                        label:
                                            const Text('Download PDF Payslip'),
                                      ),
                                    ],
                                  ],
                                ),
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
