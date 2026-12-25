import 'package:flutter/material.dart';
import '../models/attendance_model.dart';
import '../models/employee_model.dart';
import '../models/payroll_models.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
import '../services/attendance_service.dart';
import '../services/payroll_service.dart';
import '../services/store_service.dart';
import '../widgets/staff_monthly_record_sheet.dart';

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
  String _searchQuery = '';

  bool get _isAdmin => widget.currentUser.role == 'admin';
  bool get _canLogTransactions =>
      _isAdmin ||
      (widget.currentUser.role == 'manager' &&
          widget.store.allowManagerTransactions);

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

  void _prevMonth() {
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1);
    });
  }

  void _nextMonth() {
    final now = DateTime.now();
    if (_selectedMonth.year == now.year && _selectedMonth.month == now.month) {
      return;
    }
    setState(() {
      _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + 1);
    });
  }

  ShiftModel? _resolveShift(EmployeeModel emp, List<ShiftModel> shifts) {
    for (final s in shifts) {
      if (s.shiftId == emp.shiftId) return s;
    }
    return shifts.isNotEmpty ? shifts.first : null;
  }

  void _openStaffRecord(EmployeeModel emp, String monthKey) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StaffMonthlyRecordSheet(
        store: widget.store,
        employee: emp,
        initialMonthKey: monthKey,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final monthKey = PayrollService.formatMonthKey(_selectedMonth);

    return StreamBuilder<List<ShiftModel>>(
      stream: _storeService.streamShifts(widget.store.storeId),
      builder: (context, shiftSnap) {
        final shifts = shiftSnap.data ?? const <ShiftModel>[];

        return StreamBuilder<List<EmployeeModel>>(
          stream: _storeService.streamEmployees(widget.store.storeId),
          builder: (context, empSnap) {
            final allEmployees = empSnap.data ?? const <EmployeeModel>[];
            final visibleStaff = allEmployees.where((e) {
              if (!_includeTestAccounts && e.isTestAccount) return false;
              if (!_isAdmin && e.uid != widget.currentUser.uid) {
                return e.role != 'admin';
              }
              return true;
            }).toList();

            final empByUid = <String, EmployeeModel>{
              for (final e in visibleStaff) e.uid: e,
            };

            return StreamBuilder<LockedSlipMap>(
              stream: _payrollService.streamLockedMonthSnapshots(
                widget.store.storeId,
                monthKey,
              ),
              builder: (context, lockSnap) {
                final lockedSnapshots =
                    lockSnap.data ?? const <String, MonthlyPayslipSummary>{};
                final isMonthLocked = lockedSnapshots.isNotEmpty;

                return StreamBuilder<List<AttendanceModel>>(
                  stream: _payrollService.streamMonthlyAttendance(
                    widget.store.storeId,
                    monthKey,
                  ),
                  builder: (context, attSnap) {
                    final monthAtt = attSnap.data ?? const <AttendanceModel>[];

                    return StreamBuilder<DayOverrideMap>(
                      stream: _payrollService.streamMonthlyDayOverrides(
                        widget.store.storeId,
                        monthKey,
                      ),
                      builder: (context, ovSnap) {
                        final dayOverrides = ovSnap.data ??
                            const <String, Map<String, dynamic>>{};

                        return StreamBuilder<List<StaffTransactionModel>>(
                          stream: _payrollService.streamMonthlyTransactions(
                            widget.store.storeId,
                            monthKey,
                          ),
                          builder: (context, txSnap) {
                            final monthTx =
                                txSnap.data ?? const <StaffTransactionModel>[];

                            final summaries = <MonthlyPayslipSummary>[
                              for (final emp in visibleStaff)
                                (isMonthLocked &&
                                        lockedSnapshots.containsKey(emp.uid))
                                    ? lockedSnapshots[emp.uid]!
                                    : _payrollService.calculateEmployeePayroll(
                                        store: widget.store,
                                        emp: emp,
                                        shift: _resolveShift(emp, shifts),
                                        monthKey: monthKey,
                                        allAttendance: monthAtt,
                                        allTransactions: monthTx,
                                        dayOverrides: dayOverrides,
                                      ),
                            ];

                            final filteredSummaries = summaries.where((s) {
                              if (_searchQuery.isEmpty) return true;
                              return s.employeeName
                                  .toLowerCase()
                                  .contains(_searchQuery.toLowerCase());
                            }).toList();

                            double totalNetPayroll = 0.0;
                            double totalAdvances = 0.0;
                            double totalExtraAndOt = 0.0;
                            for (final s in summaries) {
                              totalNetPayroll += s.netPayable;
                              totalAdvances += s.advanceTotal;
                              totalExtraAndOt +=
                                  s.overtimePay + s.weeklyOffExtraPay;
                            }

                            return Scaffold(
                              backgroundColor: Colors.transparent,
                              floatingActionButton: _canLogTransactions &&
                                      !isMonthLocked &&
                                      visibleStaff.isNotEmpty
                                  ? FloatingActionButton.extended(
                                      onPressed: () => _openAddTransactionSheet(
                                        visibleStaff,
                                        summaries,
                                      ),
                                      icon: const Icon(Icons.add_card_rounded),
                                      label: const Text('Advance / Adjust'),
                                    )
                                  : null,
                              body: ListView(
                                padding:
                                    const EdgeInsets.fromLTRB(12, 12, 12, 88),
                                children: [
                                  _buildMonthHeaderCard(
                                    monthKey: monthKey,
                                    isMonthLocked: isMonthLocked,
                                    allSummaries: summaries,
                                    totalNet: totalNetPayroll,
                                    totalAdvances: totalAdvances,
                                    totalOt: totalExtraAndOt,
                                    staffCount: summaries.length,
                                  ),
                                  const SizedBox(height: 10),
                                  for (final slip in filteredSummaries)
                                    _buildPayslipCard(
                                      monthKey: monthKey,
                                      emp: empByUid[slip.uid],
                                      slip: slip,
                                      empTx: monthTx
                                          .where((t) => t.uid == slip.uid)
                                          .toList(),
                                    ),
                                  if (monthTx.isNotEmpty) ...[
                                    const SizedBox(height: 14),
                                    _buildTransactionsLedgerCard(
                                      monthTx,
                                      isMonthLocked: isMonthLocked,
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
  }

  Widget _buildMonthHeaderCard({
    required String monthKey,
    required bool isMonthLocked,
    required List<MonthlyPayslipSummary> allSummaries,
    required double totalNet,
    required double totalAdvances,
    required double totalOt,
    required int staffCount,
  }) {
    final now = DateTime.now();
    final isCurrentMonth =
        _selectedMonth.year == now.year && _selectedMonth.month == now.month;
    final activeMode = widget.store.effectivePayrollTypeForMonth(monthKey);

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFDCE5E2)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: _prevMonth,
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        'Payroll ($monthKey • ${activeMode.toUpperCase()})',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        isMonthLocked
                            ? 'FINALIZED & LOCKED SNAPSHOT'
                            : '$staffCount staff • Open Month',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: isMonthLocked
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: isMonthLocked
                              ? const Color(0xFF1E3A5F)
                              : Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: isCurrentMonth ? null : _nextMonth,
                ),
              ],
            ),
            if (_isAdmin) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  if (isMonthLocked)
                    OutlinedButton.icon(
                      onPressed: () async {
                        await _payrollService.unlockMonthPayroll(
                            widget.store.storeId, monthKey);
                        _toast('Unlocked $monthKey payroll');
                      },
                      icon: const Icon(Icons.lock_open_rounded, size: 16),
                      label: const Text('Unlock Month'),
                    )
                  else
                    FilledButton.tonalIcon(
                      onPressed: () async {
                        await _payrollService.lockMonthPayroll(
                          storeId: widget.store.storeId,
                          monthKey: monthKey,
                          slips: allSummaries,
                          lockedBy: widget.currentUser.fullName,
                        );
                        _toast('Locked & finalized $monthKey payroll snapshot!');
                      },
                      icon: const Icon(Icons.lock_outline_rounded, size: 16),
                      label: const Text('Lock Month'),
                    ),
                  OutlinedButton.icon(
                    onPressed: allSummaries.isEmpty
                        ? null
                        : () => _payrollService.printMasterMonthlyRegisterPdf(
                              store: widget.store,
                              monthKey: monthKey,
                              slips: allSummaries,
                            ),
                    icon: const Icon(Icons.summarize_outlined, size: 16),
                    label: const Text('Register PDF'),
                  ),
                  OutlinedButton.icon(
                    onPressed: allSummaries.isEmpty
                        ? null
                        : () => _payrollService.shareMonthlyCsvExport(
                              store: widget.store,
                              monthKey: monthKey,
                              slips: allSummaries,
                            ),
                    icon: const Icon(Icons.table_chart_outlined, size: 16),
                    label: const Text('CSV'),
                  ),
                ],
              ),
              const Divider(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _kpiTile(
                      'Net Payroll',
                      '₹${totalNet.toStringAsFixed(0)}',
                      const Color(0xFF0B5E58),
                    ),
                  ),
                  Expanded(
                    child: _kpiTile(
                      'Advances',
                      '₹${totalAdvances.toStringAsFixed(0)}',
                      const Color(0xFFC2410C),
                    ),
                  ),
                  Expanded(
                    child: _kpiTile(
                      'OT + Off Work',
                      '₹${totalOt.toStringAsFixed(0)}',
                      const Color(0xFF1E3A5F),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              onChanged: (v) => setState(() => _searchQuery = v.trim()),
              decoration: InputDecoration(
                hintText: 'Search staff payslip...',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
            ),
            Row(
              children: [
                Checkbox(
                  value: _includeTestAccounts,
                  onChanged: (v) =>
                      setState(() => _includeTestAccounts = v ?? false),
                ),
                const Text('Include Test Accounts',
                    style: TextStyle(fontSize: 12)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _kpiTile(String label, String val, Color color) {
    return Column(
      children: [
        Text(
          val,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.black54)),
      ],
    );
  }

  Widget _buildPayslipCard({
    required String monthKey,
    required EmployeeModel? emp,
    required MonthlyPayslipSummary slip,
    required List<StaffTransactionModel> empTx,
  }) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFDCE5E2)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            slip.employeeName,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (slip.isTestAccount)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.amber.shade100,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'TEST',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.amber.shade900,
                                ),
                              ),
                            ),
                          if (slip.missingPunchOutCount > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.red.shade50,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '${slip.missingPunchOutCount} Missing Out (Capped)',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.red.shade800,
                                ),
                              ),
                            ),
                        ],
                      ),
                      Text(
                        slip.payrollModeUsed == 'hourly'
                            ? 'Net Worked: ${slip.totalNetWorkedHours.toStringAsFixed(1)}h • Rate ₹${slip.hourlyBaseRate.toStringAsFixed(1)}/hr'
                            : 'Payable: ${slip.payableDays.toStringAsFixed(1)}/${slip.divisorDays} days • Base ₹${slip.monthlyBaseSalary.toStringAsFixed(0)}/mo',
                        style: const TextStyle(
                            fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '₹${slip.netPayable.toStringAsFixed(0)}',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: slip.netPayable >= 0
                            ? const Color(0xFF0B5E58)
                            : Colors.red.shade700,
                      ),
                    ),
                    const Text(
                      'Net Payable',
                      style: TextStyle(fontSize: 10, color: Colors.black54),
                    ),
                  ],
                ),
              ],
            ),
            const Divider(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  'Earned: ₹${slip.earnedBasePay.toStringAsFixed(0)}',
                  style: const TextStyle(fontSize: 12),
                ),
                if (slip.weeklyOffExtraPay > 0)
                  Text(
                    '+Off Work: ₹${slip.weeklyOffExtraPay.toStringAsFixed(0)} (${slip.weeklyOffExtraHours.toStringAsFixed(1)}h)',
                    style: TextStyle(
                        fontSize: 12, color: Colors.deepPurple.shade700),
                  ),
                if (slip.overtimePay > 0)
                  Text(
                    '+OT: ₹${slip.overtimePay.toStringAsFixed(0)} (${slip.totalOvertimeMinutes}m)',
                    style: const TextStyle(
                        fontSize: 12, color: Color(0xFF1E3A5F)),
                  ),
                if (slip.bonusTotal > 0)
                  Text(
                    '+Bonus/Adj: ₹${slip.bonusTotal.toStringAsFixed(0)}',
                    style: const TextStyle(
                        fontSize: 12, color: Color(0xFF15803D)),
                  ),
                if (slip.advanceTotal > 0)
                  Text(
                    '-Advance: ₹${slip.advanceTotal.toStringAsFixed(0)}',
                    style: const TextStyle(
                        fontSize: 12, color: Color(0xFFC2410C)),
                  ),
                if (slip.shortfallPenalty > 0)
                  Text(
                    '-Shortfall: ₹${slip.shortfallPenalty.toStringAsFixed(0)} (${slip.chargeableShortfallMinutes}m)',
                    style: TextStyle(fontSize: 12, color: Colors.red.shade700),
                  ),
                if (slip.deductionTotal > 0)
                  Text(
                    '-Ded/Adj: ₹${slip.deductionTotal.toStringAsFixed(0)}',
                    style: TextStyle(fontSize: 12, color: Colors.red.shade700),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.end,
              children: [
                if (emp != null)
                  FilledButton.tonalIcon(
                    onPressed: () => _openStaffRecord(emp, monthKey),
                    icon: const Icon(Icons.fact_check_outlined, size: 17),
                    label: const Text('Full Monthly Record'),
                  ),
                OutlinedButton.icon(
                  onPressed: () => _payrollService.printOrDownloadPayslipPdf(
                    store: widget.store,
                    slip: slip,
                    empTransactions: empTx,
                  ),
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 17),
                  label: const Text('PDF Payslip'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransactionsLedgerCard(
    List<StaffTransactionModel> txList, {
    required bool isMonthLocked,
  }) {
    return Card(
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
              'Month Advances, Bonuses & Adjustments',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const Divider(height: 16),
            for (final tx in txList)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  '${tx.employeeName} • ${tx.type.toUpperCase()}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${AttendanceService.formatDateKeyWithDay(tx.date)}${tx.remarks.isNotEmpty ? " • ${tx.remarks}" : ""}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      tx.type == 'adjustment' && tx.amount >= 0
                          ? '+₹${tx.amount.toStringAsFixed(0)}'
                          : '₹${tx.amount.toStringAsFixed(0)}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: (tx.type == 'bonus' ||
                                (tx.type == 'adjustment' && tx.amount >= 0))
                            ? const Color(0xFF15803D)
                            : const Color(0xFFC2410C),
                      ),
                    ),
                    if (_isAdmin && !isMonthLocked)
                      IconButton(
                        icon: const Icon(Icons.delete_outline_rounded,
                            size: 18, color: Colors.red),
                        onPressed: () async {
                          await _payrollService.deleteTransaction(
                              widget.store.storeId, tx.txId);
                          _toast('Deleted entry');
                        },
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _openAddTransactionSheet(
    List<EmployeeModel> staff,
    List<MonthlyPayslipSummary> summaries,
  ) {
    String selectedUid = staff.first.uid;
    String type = 'advance';
    bool adjustmentIsCredit = true;
    final amountCtrl = TextEditingController();
    final remarksCtrl = TextEditingController();
    DateTime txDate = DateTime.now();
    bool saving = false;

    MonthlyPayslipSummary? currentSlipFor(String uid) {
      for (final s in summaries) {
        if (s.uid == uid) return s;
      }
      return null;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final activeSlip = currentSlipFor(selectedUid);
          final currentNet = activeSlip?.netPayable ?? 0.0;
          final rem10 = currentNet % 10;
          final roundUp10 = rem10 > 0 ? (10 - rem10) : 0.0;
          final rem50 = currentNet % 50;
          final roundUp50 = rem50 > 0 ? (50 - rem50) : 0.0;

          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Advance, Bonus or Final Adjustment',
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.bold),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: selectedUid,
                    decoration: const InputDecoration(
                      labelText: 'Select Staff Member',
                      border: OutlineInputBorder(),
                    ),
                    items: staff
                        .map((e) => DropdownMenuItem(
                              value: e.uid,
                              child: Text(e.fullName),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModalState(() => selectedUid = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: type,
                    decoration: const InputDecoration(
                      labelText: 'Entry Type',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'advance',
                        child: Text('Cash Advance (Deducted from Salary)'),
                      ),
                      DropdownMenuItem(
                        value: 'bonus',
                        child: Text('Bonus / Incentive (Added to Salary)'),
                      ),
                      DropdownMenuItem(
                        value: 'adjustment',
                        child: Text(
                            'Final Adjustment (Round-Off / Penalty Waiver)'),
                      ),
                      DropdownMenuItem(
                        value: 'deduction',
                        child: Text('Other Deduction (Deducted from Salary)'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setModalState(() => type = v);
                    },
                  ),
                  if (type == 'adjustment') ...[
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
                            'Current Net Payable: ₹${currentNet.toStringAsFixed(0)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: Color(0xFF0B5E58),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if (roundUp10 > 0)
                                ActionChip(
                                  label: Text(
                                      'Round to ₹${(currentNet + roundUp10).toStringAsFixed(0)} (+₹${roundUp10.toStringAsFixed(0)})'),
                                  onPressed: () {
                                    setModalState(() {
                                      adjustmentIsCredit = true;
                                      amountCtrl.text =
                                          roundUp10.toStringAsFixed(0);
                                      remarksCtrl.text = 'Payroll Round-Off';
                                    });
                                  },
                                ),
                              if (roundUp50 > 0 && roundUp50 != roundUp10)
                                ActionChip(
                                  label: Text(
                                      'Round to ₹${(currentNet + roundUp50).toStringAsFixed(0)} (+₹${roundUp50.toStringAsFixed(0)})'),
                                  onPressed: () {
                                    setModalState(() {
                                      adjustmentIsCredit = true;
                                      amountCtrl.text =
                                          roundUp50.toStringAsFixed(0);
                                      remarksCtrl.text = 'Payroll Round-Off';
                                    });
                                  },
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment<bool>(
                          value: true,
                          label: Text('+ Add / Waive Penalty'),
                        ),
                        ButtonSegment<bool>(
                          value: false,
                          label: Text('- Deduct Adjustment'),
                        ),
                      ],
                      selected: {adjustmentIsCredit},
                      onSelectionChanged: (s) {
                        setModalState(() => adjustmentIsCredit = s.first);
                      },
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Amount (₹) *',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: txDate,
                        firstDate: DateTime(2025),
                        lastDate: DateTime.now().add(const Duration(days: 7)),
                      );
                      if (picked != null) {
                        setModalState(() => txDate = picked);
                      }
                    },
                    icon: const Icon(Icons.calendar_today_rounded, size: 17),
                    label: Text(
                        'Date: ${AttendanceService.formatDateWithDay(txDate)}'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: remarksCtrl,
                    decoration: InputDecoration(
                      labelText: type == 'adjustment'
                          ? 'Remark (Required for Adjustment) *'
                          : 'Remarks (Optional)',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed: saving
                              ? null
                              : () async {
                                  final rawAmt =
                                      double.tryParse(amountCtrl.text) ?? 0.0;
                                  if (rawAmt <= 0) {
                                    _toast(
                                        'Enter a valid amount greater than 0.',
                                        isError: true);
                                    return;
                                  }
                                  if (type == 'adjustment' &&
                                      remarksCtrl.text.trim().isEmpty) {
                                    _toast(
                                        'Please enter a remark for the adjustment.',
                                        isError: true);
                                    return;
                                  }
                                  setModalState(() => saving = true);
                                  final emp = staff.firstWhere(
                                    (e) => e.uid == selectedUid,
                                    orElse: () => staff.first,
                                  );
                                  final finalAmount = (type == 'adjustment' &&
                                          !adjustmentIsCredit)
                                      ? -rawAmt
                                      : rawAmt;

                                  await _payrollService.addTransaction(
                                    store: widget.store,
                                    employee: emp,
                                    type: type,
                                    amount: finalAmount,
                                    dateKey:
                                        AttendanceService.formatDateKey(txDate),
                                    remarks: remarksCtrl.text,
                                    loggedBy: widget.currentUser.fullName,
                                  );
                                  if (!ctx.mounted) return;
                                  Navigator.of(ctx).pop();
                                  _toast(
                                      'Saved ₹${rawAmt.toStringAsFixed(0)} $type for ${emp.fullName}');
                                },
                          icon: const Icon(Icons.check_rounded),
                          label: Text(saving ? 'Saving...' : 'Save Entry'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
