import 'package:flutter/material.dart';
import '../models/attendance_model.dart';
import '../models/employee_model.dart';
import '../models/payroll_models.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
import '../services/attendance_service.dart';
import '../services/payroll_service.dart';
import '../services/store_service.dart';

class StaffMonthlyRecordSheet extends StatefulWidget {
  final StoreModel store;
  final EmployeeModel employee;
  final String initialMonthKey;

  const StaffMonthlyRecordSheet({
    super.key,
    required this.store,
    required this.employee,
    required this.initialMonthKey,
  });

  @override
  State<StaffMonthlyRecordSheet> createState() =>
      _StaffMonthlyRecordSheetState();
}

class _StaffMonthlyRecordSheetState extends State<StaffMonthlyRecordSheet> {
  final PayrollService _payrollService = PayrollService();
  final StoreService _storeService = StoreService();
  late DateTime _selectedMonth;

  @override
  void initState() {
    super.initState();
    final parts = widget.initialMonthKey.split('-');
    final y = int.tryParse(parts.isNotEmpty ? parts[0] : '') ??
        DateTime.now().year;
    final m = int.tryParse(parts.length > 1 ? parts[1] : '') ??
        DateTime.now().month;
    _selectedMonth = DateTime(y, m);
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

  ShiftModel? _resolveShift(List<ShiftModel> shifts) {
    for (final s in shifts) {
      if (s.shiftId == widget.employee.shiftId) return s;
    }
    return shifts.isNotEmpty ? shifts.first : null;
  }

  String _fmtTime(DateTime? dt) {
    if (dt == null) return '--:--';
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'present':
        return const Color(0xFF15803D);
      case 'half_day':
        return const Color(0xFFB45309);
      case 'paid_off':
      case 'leave':
        return const Color(0xFF1E3A5F);
      case 'absent':
        return Colors.red.shade700;
      default:
        return Colors.black54;
    }
  }

  @override
  Widget build(BuildContext context) {
    final monthKey = PayrollService.formatMonthKey(_selectedMonth);
    final now = DateTime.now();
    final isCurrentMonth =
        _selectedMonth.year == now.year && _selectedMonth.month == now.month;

    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.55,
      maxChildSize: 0.96,
      expand: false,
      builder: (context, scrollCtrl) {
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFFF6F9F8),
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: StreamBuilder<List<ShiftModel>>(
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
                      final allAtt =
                          attSnap.data ?? const <AttendanceModel>[];
                      final empAtt = allAtt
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
                              final allTx = txSnap.data ??
                                  const <StaffTransactionModel>[];
                              final empTx = allTx
                                  .where((t) => t.uid == widget.employee.uid)
                                  .toList();

                              final lockedSlip =
                                  lockedMap[widget.employee.uid];
                              final slip = lockedSlip ??
                                  _payrollService.calculateEmployeePayroll(
                                    store: widget.store,
                                    emp: widget.employee,
                                    shift: _resolveShift(shifts),
                                    monthKey: monthKey,
                                    allAttendance: allAtt,
                                    allTransactions: allTx,
                                    dayOverrides: overrides,
                                  );

                              final totalBreakMins = empAtt.fold<int>(
                                0,
                                (sum, a) => sum + a.breakMinutes,
                              );

                              return ListView(
                                controller: scrollCtrl,
                                padding:
                                    const EdgeInsets.fromLTRB(16, 12, 16, 32),
                                children: [
                                  Center(
                                    child: Container(
                                      width: 40,
                                      height: 4,
                                      margin: const EdgeInsets.only(bottom: 10),
                                      decoration: BoxDecoration(
                                        color: Colors.black26,
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              widget.employee.fullName,
                                              style: const TextStyle(
                                                fontSize: 18,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            Text(
                                              '@${widget.employee.username} • ${widget.employee.role.toUpperCase()}',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: Colors.black54,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.close_rounded),
                                        onPressed: () =>
                                            Navigator.of(context).pop(),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Card(
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      side: const BorderSide(
                                          color: Color(0xFFDCE5E2)),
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
                                                onPressed: () =>
                                                    _changeMonth(-1),
                                              ),
                                              Expanded(
                                                child: Column(
                                                  children: [
                                                    Text(
                                                      'Complete Record ($monthKey)',
                                                      textAlign:
                                                          TextAlign.center,
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 15,
                                                      ),
                                                    ),
                                                    Text(
                                                      lockedSlip != null
                                                          ? 'LOCKED SNAPSHOT'
                                                          : 'LIVE (${slip.payrollModeUsed.toUpperCase()})',
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: lockedSlip !=
                                                                null
                                                            ? const Color(
                                                                0xFF1E3A5F)
                                                            : Colors.black54,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              IconButton(
                                                icon: const Icon(Icons
                                                    .chevron_right_rounded),
                                                onPressed: isCurrentMonth
                                                    ? null
                                                    : () => _changeMonth(1),
                                              ),
                                            ],
                                          ),
                                          const Divider(height: 16),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              const Text(
                                                'Net Payable',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14,
                                                ),
                                              ),
                                              Text(
                                                '₹${slip.netPayable.toStringAsFixed(0)}',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 20,
                                                  color: Color(0xFF0B5E58),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Wrap(
                                            spacing: 12,
                                            runSpacing: 6,
                                            children: [
                                              Text(
                                                  'Present: ${slip.presentDays}'),
                                              Text('Half: ${slip.halfDays}'),
                                              Text('Absent: ${slip.absentDays}'),
                                              Text(
                                                  'Paid Offs: ${slip.paidOffDays}'),
                                              Text(
                                                  'Net Hrs: ${slip.totalNetWorkedHours.toStringAsFixed(1)}h'),
                                              Text(
                                                  'Break: ${totalBreakMins}m'),
                                              Text(
                                                  'Late: ${slip.totalLateMinutes}m'),
                                              Text(
                                                  'Early Out: ${slip.totalEarlyLeaveMinutes}m'),
                                              Text(
                                                  'Shortfall: ${slip.chargeableShortfallMinutes}m'),
                                              Text(
                                                  'Approved OT: ${slip.totalOvertimeMinutes}m'),
                                            ],
                                          ),
                                          const Divider(height: 16),
                                          _kv('Base Earned',
                                              '₹${slip.earnedBasePay.toStringAsFixed(0)}'),
                                          _kv('OT + Weekly Off Extra',
                                              '₹${(slip.overtimePay + slip.weeklyOffExtraPay).toStringAsFixed(0)}'),
                                          _kv('Bonus / Adj+',
                                              '₹${slip.bonusTotal.toStringAsFixed(0)}'),
                                          _kv('Advances',
                                              '-₹${slip.advanceTotal.toStringAsFixed(0)}'),
                                          _kv('Shortfall / Deductions',
                                              '-₹${(slip.shortfallPenalty + slip.deductionTotal).toStringAsFixed(0)}'),
                                          const SizedBox(height: 10),
                                          OutlinedButton.icon(
                                            onPressed: () => _payrollService
                                                .printOrDownloadPayslipPdf(
                                              store: widget.store,
                                              slip: slip,
                                              empTransactions: empTx,
                                            ),
                                            icon: const Icon(
                                                Icons.picture_as_pdf_rounded,
                                                size: 18),
                                            label: const Text(
                                                'Download PDF Payslip'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Daily Attendance Log (${empAtt.length} entries)',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  if (empAtt.isEmpty)
                                    const Card(
                                      elevation: 0,
                                      child: Padding(
                                        padding: EdgeInsets.all(14),
                                        child: Text(
                                          'No attendance records logged for this month.',
                                          style:
                                              TextStyle(color: Colors.black54),
                                        ),
                                      ),
                                    )
                                  else
                                    for (final a in empAtt)
                                      Card(
                                        elevation: 0,
                                        margin: const EdgeInsets.symmetric(
                                            vertical: 4),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          side: const BorderSide(
                                              color: Color(0xFFDCE5E2)),
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.all(12),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment
                                                        .spaceBetween,
                                                children: [
                                                  Text(
                                                    AttendanceService
                                                        .formatDateKeyWithDay(
                                                            a.date),
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 8,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: _statusColor(
                                                              a.status)
                                                          .withValues(
                                                              alpha: 0.12),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              6),
                                                    ),
                                                    child: Text(
                                                      a.status.toUpperCase(),
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        color: _statusColor(
                                                            a.status),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                'In: ${_fmtTime(a.punchInTime)}  •  Out: ${a.isClockedIn ? "Active" : _fmtTime(a.punchOutTime)}  •  Net: ${a.workedHours.toStringAsFixed(1)}h',
                                                style: const TextStyle(
                                                    fontSize: 12),
                                              ),
                                              const SizedBox(height: 4),
                                              Wrap(
                                                spacing: 10,
                                                runSpacing: 4,
                                                children: [
                                                  Text(
                                                    'Break: ${a.breakMinutes}m',
                                                    style: const TextStyle(
                                                        fontSize: 11,
                                                        color: Colors.black54),
                                                  ),
                                                  Text(
                                                    'Late: ${a.lateMinutes}m',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color: a.lateMinutes > 0
                                                          ? Colors.red.shade700
                                                          : Colors.black54,
                                                    ),
                                                  ),
                                                  Text(
                                                    'Early Out: ${a.earlyLeaveMinutes}m',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color:
                                                          a.earlyLeaveMinutes >
                                                                  0
                                                              ? Colors
                                                                  .red.shade700
                                                              : Colors.black54,
                                                    ),
                                                  ),
                                                  Text(
                                                    'OT: ${a.overtimeMinutes}m${a.pendingOvertimeMinutes > 0 ? " (${a.pendingOvertimeMinutes}m pending)" : ""}',
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      color: Color(0xFF1E3A5F),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                  if (empTx.isNotEmpty) ...[
                                    const SizedBox(height: 12),
                                    const Text(
                                      'Advances, Bonuses & Adjustments',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Card(
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        side: const BorderSide(
                                            color: Color(0xFFDCE5E2)),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(12),
                                        child: Column(
                                          children: [
                                            for (final tx in empTx)
                                              ListTile(
                                                contentPadding: EdgeInsets.zero,
                                                dense: true,
                                                title: Text(
                                                  '${tx.type.toUpperCase()} • ${AttendanceService.formatDateKeyWithDay(tx.date)}',
                                                ),
                                                subtitle: tx.remarks.isNotEmpty
                                                    ? Text(tx.remarks)
                                                    : null,
                                                trailing: Text(
                                                  '₹${tx.amount.toStringAsFixed(0)}',
                                                  style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold),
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
                        },
                      );
                    },
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  Widget _kv(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13)),
          Text(
            value,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
