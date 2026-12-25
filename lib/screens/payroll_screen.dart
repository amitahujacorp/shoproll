import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/attendance_model.dart';
import '../models/employee_model.dart';
import '../models/payroll_models.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
import '../services/attendance_service.dart';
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
  final PayrollService _payrollService = PayrollService();
  final StoreService _storeService = StoreService();

  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  bool _includeTestAccounts = false;
  bool _locking = false;

  bool get _isAdmin => widget.currentUser.role == 'admin';
  bool get _canLogTx => _isAdmin || widget.store.allowManagerTransactions;

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red.shade700 : const Color(0xFF0B5E58),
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
              const Expanded(child: Text('Advance / Bonus / Adjust')),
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
                  initialValue: selectedEmp.uid,
                  decoration: const InputDecoration(
                    labelText: 'Employee',
                    border: OutlineInputBorder(),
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
                  initialValue: txType,
                  decoration: const InputDecoration(
                    labelText: 'Entry Type',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'advance', child: Text('Advance (-)')),
                    DropdownMenuItem(value: 'bonus', child: Text('Bonus (+)')),
                    DropdownMenuItem(
                        value: 'deduction', child: Text('Deduction (-)')),
                    DropdownMenuItem(
                      value: 'adjustment',
                      child: Text('Adjustment (+ or -)'),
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
                  decoration: const InputDecoration(
                    labelText: 'Amount (₹)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: dateCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Date (YYYY-MM-DD)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: remarksCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Remarks (Optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                      if (amt == 0.0) {
                        _toast('Enter a non-zero amount.', isError: true);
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
                      _toast('Saved entry for ${selectedEmp.fullName}.');
                    },
              child: Text(saving ? 'Saving...' : 'Save Entry'),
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
    final poolUsed = sortedAtt.fold<int>(
      0,
      (sum, a) => sum + a.lateMinutes + a.earlyLeaveMinutes + a.breakMinutes,
    );
    final poolLeft = (slip.graceMinutesAllowed - poolUsed)
        .clamp(0, slip.graceMinutesAllowed);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.94,
        builder: (ctx, scrollCtrl) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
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
                          '${emp.fullName} • $monthKey',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Net ₹${slip.netPayable.toStringAsFixed(0)} • Pool Used ${poolUsed}m / Left ${poolLeft}m (of ${slip.graceMinutesAllowed}m)',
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
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (_canLogTx && !isMonthLocked)
                    FilledButton.tonalIcon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _openAddTransactionDialog(
                          monthKey: monthKey,
                          employees: [emp],
                          preselected: emp,
                        );
                      },
                      icon: const Icon(Icons.add_card_rounded, size: 18),
                      label: const Text('Add Entry'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () => _payrollService.printOrDownloadPayslipPdf(
                      store: widget.store,
                      slip: slip,
                      empTransactions: empTransactions,
                    ),
                    icon: const Icon(Icons.picture_as_pdf_rounded, size: 18),
                    label: const Text('PDF Slip'),
                  ),
                ],
              ),
              const Divider(height: 18),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  children: [
                    const Text(
                      'Advances, Bonuses & Adjustments',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    const SizedBox(height: 6),
                    if (empTransactions.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: Text(
                          'No entries logged for this month.',
                          style: TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                      )
                    else
                      for (final tx in empTransactions)
                        Card(
                          elevation: 0,
                          margin: const EdgeInsets.only(bottom: 6),
                          color: const Color(0xFFF6F9F8),
                          child: ListTile(
                            dense: true,
                            title: Text(
                              '${tx.type.toUpperCase()} • ₹${tx.amount.toStringAsFixed(0)}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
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
                                      await _payrollService.deleteTransaction(
                                        widget.store.storeId,
                                        tx.txId,
                                      );
                                      if (!ctx.mounted) return;
                                      Navigator.of(ctx).pop();
                                      _toast('Removed transaction entry.');
                                    },
                                  )
                                : null,
                          ),
                        ),
                    const SizedBox(height: 8),
                    const Text(
                      'Daily Attendance Record',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    const SizedBox(height: 6),
                    if (sortedAtt.isEmpty)
                      const Text(
                        'No attendance records for this month.',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      )
                    else
                      for (final a in sortedAtt)
                        Card(
                          elevation: 0,
                          margin: const EdgeInsets.only(bottom: 6),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: const BorderSide(color: Color(0xFFE0E8E5)),
                          ),
                          child: ListTile(
                            dense: true,
                            title: Text(
                              '${AttendanceService.formatDateKeyWithDay(a.date)} • ${a.status.toUpperCase()}${a.isManualOverride ? " (Manual)" : ""}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              'In ${a.punchInTime != null ? AttendanceService.formatTime24(a.punchInTime!) : "--:--"} • Out ${a.punchOutTime != null ? AttendanceService.formatTime24(a.punchOutTime!) : "Auto"} • Net ${a.workedHours.toStringAsFixed(1)}h • Brk ${a.breakMinutes}m • Late ${a.lateMinutes}m • Early ${a.earlyLeaveMinutes}m • OT ${a.overtimeMinutes}m',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ),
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
        _toast('Unlocked $monthKey payroll.');
      } else {
        await _payrollService.lockMonthPayroll(
          storeId: widget.store.storeId,
          monthKey: monthKey,
          slips: slips,
          lockedBy: widget.currentUser.username,
        );
        _toast('Locked $monthKey payroll snapshot.');
      }
    } catch (e) {
      _toast('Lock action failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _locking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final monthKey = PayrollService.formatMonthKey(_selectedMonth);
    final now = DateTime.now();
    final isCurrentMonth =
        _selectedMonth.year == now.year && _selectedMonth.month == now.month;

    return StreamBuilder<List<EmployeeModel>>(
      stream: _storeService.streamEmployees(widget.store.storeId),
      builder: (context, empSnap) {
        final employees = (empSnap.data ?? const <EmployeeModel>[])
            .where((e) => _includeTestAccounts || !e.isTestAccount)
            .toList();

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

                            return ListView(
                              padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
                              children: [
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
                                              onPressed: () => _changeMonth(-1),
                                            ),
                                            Expanded(
                                              child: Column(
                                                children: [
                                                  Text(
                                                    'Payroll • $monthKey',
                                                    style: const TextStyle(
                                                      fontSize: 16,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                  Text(
                                                    isMonthLocked
                                                        ? 'LOCKED SNAPSHOT'
                                                        : 'LIVE MONTHLY FIXED',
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
                                        const SizedBox(height: 6),
                                        Text(
                                          'Total Net Payable: ₹${totalNet.toStringAsFixed(0)} (${slips.length} staff)',
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF0B5E58),
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: [
                                            if (_canLogTx && !isMonthLocked)
                                              FilledButton.tonalIcon(
                                                onPressed: () =>
                                                    _openAddTransactionDialog(
                                                  monthKey: monthKey,
                                                  employees: employees,
                                                ),
                                                icon: const Icon(
                                                    Icons.add_card_rounded,
                                                    size: 18),
                                                label: const Text(
                                                    'Advance / Adjust'),
                                              ),
                                            if (_isAdmin)
                                              FilledButton.tonalIcon(
                                                onPressed: _locking
                                                    ? null
                                                    : () => _toggleLockMonth(
                                                          monthKey: monthKey,
                                                          isCurrentlyLocked:
                                                              isMonthLocked,
                                                          slips: slips,
                                                        ),
                                                icon: Icon(
                                                  isMonthLocked
                                                      ? Icons.lock_open_rounded
                                                      : Icons.lock_rounded,
                                                  size: 18,
                                                ),
                                                label: Text(
                                                  isMonthLocked
                                                      ? 'Unlock Month'
                                                      : 'Lock Month',
                                                ),
                                              ),
                                            OutlinedButton.icon(
                                              onPressed: () => _payrollService
                                                  .printMasterMonthlyRegisterPdf(
                                                store: widget.store,
                                                monthKey: monthKey,
                                                slips: slips,
                                              ),
                                              icon: const Icon(
                                                  Icons.picture_as_pdf_rounded,
                                                  size: 18),
                                              label: const Text('Register PDF'),
                                            ),
                                            OutlinedButton.icon(
                                              onPressed: () => _payrollService
                                                  .shareMonthlyCsvExport(
                                                store: widget.store,
                                                monthKey: monthKey,
                                                slips: slips,
                                              ),
                                              icon: const Icon(
                                                  Icons.table_chart_outlined,
                                                  size: 18),
                                              label: const Text('CSV'),
                                            ),
                                          ],
                                        ),
                                        SwitchListTile(
                                          contentPadding: EdgeInsets.zero,
                                          title: const Text(
                                            'Include TEST accounts',
                                            style: TextStyle(fontSize: 13),
                                          ),
                                          value: _includeTestAccounts,
                                          onChanged: (v) => setState(
                                            () => _includeTestAccounts = v,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                for (final slip in slips) ...[
                                  Card(
                                    elevation: 0,
                                    margin: const EdgeInsets.only(bottom: 8),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      side: const BorderSide(
                                          color: Color(0xFFDCE5E2)),
                                    ),
                                    child: ListTile(
                                      onTap: () {
                                        final emp = empByUid[slip.uid];
                                        if (emp == null) return;
                                        _openStaffMonthlyRecordSheet(
                                          emp: emp,
                                          slip: slip,
                                          monthKey: monthKey,
                                          isMonthLocked: isMonthLocked,
                                          empAttendance: allAtt
                                              .where((a) => a.uid == slip.uid)
                                              .toList(),
                                          empTransactions: allTx
                                              .where((t) => t.uid == slip.uid)
                                              .toList(),
                                        );
                                      },
                                      title: Text(
                                        '${slip.employeeName} (@${slip.username})',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold),
                                      ),
                                      subtitle: Text(
                                        'P:${slip.presentDays} • H:${slip.halfDays} • Off:${slip.paidOffDays} • Ab:${slip.absentDays} • Net:${slip.totalNetWorkedHours.toStringAsFixed(1)}h • OT:${slip.totalOvertimeMinutes}m\nBase ₹${slip.earnedBasePay.toStringAsFixed(0)} • Adv ₹${slip.advanceTotal.toStringAsFixed(0)} • Ded ₹${slip.deductionTotal.toStringAsFixed(0)}',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      isThreeLine: true,
                                      trailing: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            '₹${slip.netPayable.toStringAsFixed(0)}',
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF0B5E58),
                                            ),
                                          ),
                                          InkWell(
                                            onTap: () => _payrollService
                                                .printOrDownloadPayslipPdf(
                                              store: widget.store,
                                              slip: slip,
                                              empTransactions: allTx
                                                  .where((t) => t.uid == slip.uid)
                                                  .toList(),
                                            ),
                                            child: const Text(
                                              'PDF Slip',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: Color(0xFF0B5E58),
                                                decoration:
                                                    TextDecoration.underline,
                                              ),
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
        );
      },
    );
  }
}
