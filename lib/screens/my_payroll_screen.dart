import 'dart:async';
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

class _PayrollBundle {
  final List<ShiftModel> shifts;
  final LockedSlipMap lockedMap;
  final List<AttendanceModel> attendance;
  final List<StaffTransactionModel> transactions;
  final DayOverrideMap overrides;

  const _PayrollBundle({
    required this.shifts,
    required this.lockedMap,
    required this.attendance,
    required this.transactions,
    required this.overrides,
  });
}

class _MyPayrollScreenState extends State<MyPayrollScreen> {
  final PayrollService _payrollService = PayrollService();
  final StoreService _storeService = StoreService();

  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  bool _revealAmounts = false;

  late String _activeMonthKey;
  StreamController<_PayrollBundle>? _bundleController;
  List<StreamSubscription<dynamic>> _subs = const [];

  @override
  void initState() {
    super.initState();
    _activeMonthKey = PayrollService.formatMonthKey(_selectedMonth);
    _bindMonthStream(_activeMonthKey);
  }

  Future<void> _cancelSubscriptions() async {
    final currentSubs = _subs;
    _subs = const [];
    for (final sub in currentSubs) {
      await sub.cancel();
    }
    final ctrl = _bundleController;
    _bundleController = null;
    if (ctrl != null && !ctrl.isClosed) {
      await ctrl.close();
    }
  }

  void _bindMonthStream(String monthKey) {
    final storeId = widget.store.storeId;
    final shiftsStream = _storeService.streamShifts(storeId);
    final lockStream =
        _payrollService.streamLockedMonthSnapshots(storeId, monthKey);
    final attStream = _payrollService.streamMonthlyAttendance(storeId, monthKey);
    final txStream =
        _payrollService.streamMonthlyTransactions(storeId, monthKey);
    final ovStream =
        _payrollService.streamMonthlyDayOverrides(storeId, monthKey);

    List<ShiftModel> shifts = const [];
    LockedSlipMap lockedMap = const {};
    List<AttendanceModel> attendance = const [];
    List<StaffTransactionModel> transactions = const [];
    DayOverrideMap overrides = const {};

    final controller = StreamController<_PayrollBundle>.broadcast();
    _bundleController = controller;

    void emit() {
      if (!controller.isClosed) {
        controller.add(
          _PayrollBundle(
            shifts: shifts,
            lockedMap: lockedMap,
            attendance: attendance,
            transactions: transactions,
            overrides: overrides,
          ),
        );
      }
    }

    _subs = [
      shiftsStream.listen((v) {
        shifts = v;
        emit();
      }),
      lockStream.listen((v) {
        lockedMap = v;
        emit();
      }),
      attStream.listen((v) {
        attendance = v;
        emit();
      }),
      txStream.listen((v) {
        transactions = v;
        emit();
      }),
      ovStream.listen((v) {
        overrides = v;
        emit();
      }),
    ];
  }

  Future<void> _changeMonth(int delta) async {
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + delta);
    final nextKey = PayrollService.formatMonthKey(next);
    final monthChanged = nextKey != _activeMonthKey;

    if (monthChanged) {
      await _cancelSubscriptions();
      if (!mounted) return;
      _activeMonthKey = nextKey;
      _bindMonthStream(nextKey);
    }

    if (!mounted) return;
    setState(() => _selectedMonth = next);
  }

  @override
  void dispose() {
    unawaited(_cancelSubscriptions());
    super.dispose();
  }

  String _money(double val) =>
      _revealAmounts ? '₹${val.toStringAsFixed(0)}' : '₹••••';

  ShiftModel? _resolveShift(List<ShiftModel> shifts) {
    for (final s in shifts) {
      if (s.shiftId == widget.employee.shiftId) return s;
    }
    return shifts.isNotEmpty ? shifts.first : null;
  }

  @override
  Widget build(BuildContext context) {
    final monthKey = _activeMonthKey;
    final now = DateTime.now();
    final isCurrentMonth =
        _selectedMonth.year == now.year && _selectedMonth.month == now.month;
    final canViewEarnings = widget.store.showEarningsToEmployees;

    return StreamBuilder<_PayrollBundle>(
      stream: _bundleController?.stream,
      builder: (context, snap) {
        final bundle = snap.data;
        final empAtt = (bundle?.attendance ?? const <AttendanceModel>[])
            .where((a) => a.uid == widget.employee.uid)
            .toList();
        final monthTx = (bundle?.transactions ?? const <StaffTransactionModel>[])
            .where((t) => t.uid == widget.employee.uid)
            .toList();

        final totalBreakMins = empAtt.fold<int>(
          0,
          (sum, a) => sum + a.breakMinutes,
        );

        final lockedSlip = bundle?.lockedMap[widget.employee.uid];
        final slip = lockedSlip ??
            _payrollService.calculateEmployeePayroll(
              store: widget.store,
              emp: widget.employee,
              shift: _resolveShift(bundle?.shifts ?? const []),
              monthKey: monthKey,
              allAttendance: bundle?.attendance ?? const [],
              allTransactions: monthTx,
              dayOverrides: bundle?.overrides ?? const {},
            );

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
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left_rounded),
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
                                    ? 'FINALIZED & LOCKED'
                                    : 'Mode: ${slip.payrollModeUsed.toUpperCase()}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: lockedSlip != null
                                      ? const Color(0xFF15803D)
                                      : Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right_rounded),
                          onPressed:
                              isCurrentMonth ? null : () => _changeMonth(1),
                        ),
                      ],
                    ),
                    if (canViewEarnings) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE6F4F1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Net Payable',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0B5E58),
                                  ),
                                ),
                                FilledButton.tonalIcon(
                                  onPressed: () => setState(
                                    () => _revealAmounts = !_revealAmounts,
                                  ),
                                  icon: Icon(
                                    _revealAmounts
                                        ? Icons.visibility_off_rounded
                                        : Icons.visibility_rounded,
                                    size: 18,
                                  ),
                                  label: Text(
                                    _revealAmounts ? 'Hide' : 'Show Amounts',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _money(slip.netPayable),
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0B5E58),
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Today\'s shift settles automatically after punch-out & shop closing time.',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      children: [
                        Text('Present: ${slip.presentDays}'),
                        Text('Half Days: ${slip.halfDays}'),
                        Text('Absent: ${slip.absentDays}'),
                        Text('Paid Offs & Holidays: ${slip.paidOffDays}'),
                        Text(
                          'Net Hrs: ${slip.totalNetWorkedHours.toStringAsFixed(1)}h',
                        ),
                        Text('Break Minutes: ${totalBreakMins}m'),
                        Text('Late Minutes: ${slip.totalLateMinutes}m'),
                        Text(
                          'Early Leave Minutes: ${slip.totalEarlyLeaveMinutes}m',
                        ),
                        Text('Late Penalty Mins: ${slip.chargeableShortfallMinutes}m'),
                        Text('OT: ${slip.totalOvertimeMinutes}m'),
                      ],
                    ),
                    if (canViewEarnings) ...[
                      const Divider(height: 18),
                      _row('Base Earned', _money(slip.earnedBasePay)),
                      _row(
                        'OT + Weekly Off Extra',
                        _money(slip.overtimePay + slip.weeklyOffExtraPay),
                      ),
                      _row('Bonus / Adj+', _money(slip.bonusTotal)),
                      _row('Advances Taken', '-${_money(slip.advanceTotal)}'),
                      _row(
                        'Shortfall / Deductions',
                        '-${_money(slip.shortfallPenalty + slip.deductionTotal)}',
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _payrollService.printOrDownloadPayslipPdf(
                          store: widget.store,
                          slip: slip,
                          empTransactions: monthTx,
                        ),
                        icon: const Icon(Icons.picture_as_pdf_rounded),
                        label: const Text('Download PDF Payslip'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (canViewEarnings && monthTx.isNotEmpty) ...[
              const SizedBox(height: 10),
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: Color(0xFFDCE5E2)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Advances, Bonuses & Adjustments',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const Divider(),
                      for (final tx in monthTx)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(
                            '${tx.type.toUpperCase()} • ${AttendanceService.formatDateKeyWithDay(tx.date)}',
                          ),
                          subtitle:
                              tx.remarks.isNotEmpty ? Text(tx.remarks) : null,
                          trailing: Text(
                            _money(tx.amount),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _row(String label, String val) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13)),
          Text(
            val,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
