import 'package:flutter/material.dart';
import '../models/advance_loan_model.dart';
import '../models/attendance_model.dart';
import '../models/employee_model.dart';
import '../models/payroll_models.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
import '../services/locale_service.dart';
import '../services/payroll_service.dart';
import '../services/store_service.dart';
import '../widgets/capsule_guide_sheet.dart';
import '../widgets/payroll_month_record_sheet.dart';
import '../widgets/payroll_transaction_dialog.dart';
import 'my_payroll_screen.dart';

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
  bool get _canViewOthersPayroll =>
      _isAdmin || widget.store.allowManagerOthersPayroll;
  bool get _canLogTx =>
      _isAdmin ||
      (widget.store.allowManagerTransactions &&
          widget.store.allowManagerOthersPayroll);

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
          store: widget.store,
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
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(
        '$label $value',
        style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_canViewOthersPayroll) {
      return MyPayrollScreen(
        employee: widget.currentUser,
        store: widget.store,
      );
    }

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
                .where((e) => _isAdmin || e.role != 'admin')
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

                                return StreamBuilder<List<AdvanceLoanModel>>(
                                  stream: _isAdmin
                                      ? _payrollService.streamStoreLoans(
                                          widget.store.storeId)
                                      : const Stream.empty(),
                                  initialData: const <AdvanceLoanModel>[],
                                  builder: (context, loanSnap) {
                                    final loans = loanSnap.data ??
                                        const <AdvanceLoanModel>[];
                                    final sortedLoans = [...loans]
                                      ..sort((a, b) =>
                                          b.issueDate.compareTo(a.issueDate));
                                    final loanByUid =
                                        <String, AdvanceLoanModel>{};
                                    if (_isAdmin) {
                                      for (final l in sortedLoans) {
                                        if (l.issueMonthKey.isNotEmpty &&
                                            l.issueMonthKey.compareTo(monthKey) >
                                                0) {
                                          continue;
                                        }
                                        final existing = loanByUid[l.uid];
                                        if (existing == null) {
                                          loanByUid[l.uid] = l;
                                        } else if (existing.status == 'closed' &&
                                            l.status != 'closed') {
                                          loanByUid[l.uid] = l;
                                        }
                                      }
                                    }

                                    final slips = <MonthlyPayslipSummary>[];
                                    for (final emp in employees) {
                                      final locked = lockedMap[emp.uid];
                                      if (locked != null) {
                                        slips.add(locked);
                                      } else {
                                        slips.add(
                                          _payrollService
                                              .calculateEmployeePayroll(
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
                                          sum +
                                          s.overtimePay +
                                          s.weeklyOffExtraPay,
                                    );
                                    final totalAdv = slips.fold<double>(
                                      0,
                                      (sum, s) => sum + s.advanceTotal,
                                    );

                                    final showBottomActionBar = _canLogTx &&
                                        !isMonthLocked &&
                                        employees.isNotEmpty;

                                    return Scaffold(
                                      backgroundColor: Colors.transparent,
                                      bottomNavigationBar: showBottomActionBar
                                          ? SafeArea(
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.fromLTRB(
                                                        12, 8, 12, 8),
                                                decoration: const BoxDecoration(
                                                  color: Colors.white,
                                                  border: Border(
                                                    top: BorderSide(
                                                        color: _surfaceBorder),
                                                  ),
                                                ),
                                                child: FilledButton.icon(
                                                  style: FilledButton.styleFrom(
                                                    backgroundColor: _teal,
                                                    minimumSize:
                                                        const Size.fromHeight(
                                                            46),
                                                  ),
                                                  onPressed: () =>
                                                      PayrollTransactionDialog
                                                          .show(
                                                    context: context,
                                                    store: widget.store,
                                                    currentUser:
                                                        widget.currentUser,
                                                    payrollService:
                                                        _payrollService,
                                                    monthKey: monthKey,
                                                    employees: employees,
                                                    onToast: _toast,
                                                  ),
                                                  icon: const Icon(
                                                      Icons.add_card_rounded),
                                                  label: Text(
                                                    _tr(
                                                      'Add Advance / Deduction',
                                                      'एडवांस / कटौती जोड़ें',
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            )
                                          : null,
                                      body: ListView(
                                        padding: const EdgeInsets.fromLTRB(
                                            12, 12, 12, 32),
                                        children: [
                                          Container(
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius:
                                                  BorderRadius.circular(18),
                                              border: Border.all(
                                                  color: _surfaceBorder),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: _teal.withValues(
                                                      alpha: 0.06),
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
                                                  decoration:
                                                      const BoxDecoration(
                                                    gradient: LinearGradient(
                                                      colors: [_teal, _navy],
                                                      begin: Alignment.topLeft,
                                                      end: Alignment
                                                          .bottomRight,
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
                                                              color:
                                                                  Colors.white,
                                                            ),
                                                            onPressed: () =>
                                                                _changeMonth(
                                                                    -1),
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
                                                                    fontSize:
                                                                        17,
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
                                                                    horizontal:
                                                                        10,
                                                                    vertical:
                                                                        2,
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
                                                              color:
                                                                  isCurrentMonth
                                                                      ? Colors
                                                                          .white30
                                                                      : Colors
                                                                          .white,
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
                                                      const SizedBox(height: 4),
                                                      Wrap(
                                                        alignment: WrapAlignment
                                                            .center,
                                                        spacing: 6,
                                                        runSpacing: 4,
                                                        children: [
                                                          Text(
                                                            '${_tr("Total Net Payable", "कुल देय राशि")} • ${slips.length} ${_tr("staff", "स्टाफ़")}',
                                                            style:
                                                                const TextStyle(
                                                              color:
                                                                  Colors.white70,
                                                              fontSize: 12,
                                                            ),
                                                          ),
                                                          if (totalNet < 0)
                                                            Container(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .symmetric(
                                                                horizontal: 8,
                                                                vertical: 2,
                                                              ),
                                                              decoration:
                                                                  BoxDecoration(
                                                                color: const Color(
                                                                    0xFFFEF3C7),
                                                                borderRadius:
                                                                    BorderRadius
                                                                        .circular(
                                                                            99),
                                                              ),
                                                              child: Text(
                                                                _tr(
                                                                    'Adv Exceeds Earned',
                                                                    'एडवांस वेतन से अधिक'),
                                                                style:
                                                                    const TextStyle(
                                                                  color: Color(
                                                                      0xFF92400E),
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
                                                    ],
                                                  ),
                                                ),
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.all(14),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .stretch,
                                                    children: [
                                                      Row(
                                                        children: [
                                                          Expanded(
                                                            child:
                                                                _miniMetricChip(
                                                              _tr('Base',
                                                                  'बेस'),
                                                              '₹${totalBase.toStringAsFixed(0)}',
                                                              _teal,
                                                              const Color(
                                                                  0xFFE6F4F1),
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                              width: 6),
                                                          Expanded(
                                                            child:
                                                                _miniMetricChip(
                                                              'OT+Off',
                                                              '₹${totalExtra.toStringAsFixed(0)}',
                                                              _navy,
                                                              const Color(
                                                                  0xFFE8EEF5),
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                              width: 6),
                                                          Expanded(
                                                            child:
                                                                _miniMetricChip(
                                                              _tr('Adv',
                                                                  'एडवांस'),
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
                                                            FilledButton
                                                                .tonalIcon(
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
                                                              store:
                                                                  widget.store,
                                                              monthKey:
                                                                  monthKey,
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
                                                              store:
                                                                  widget.store,
                                                              monthKey:
                                                                  monthKey,
                                                              slips: slips,
                                                            ),
                                                            icon: const Icon(
                                                                Icons
                                                                    .table_chart_outlined,
                                                                size: 18),
                                                            label: const Text(
                                                                'CSV'),
                                                          ),
                                                          TextButton.icon(
                                                            onPressed: () =>
                                                                CapsuleGuideSheet
                                                                    .show(
                                                                        context),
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
                                                        activeTrackColor:
                                                            _teal,
                                                        title: Text(
                                                          _tr(
                                                              'Include TEST accounts',
                                                              'TEST अकाउंट दिखाएं'),
                                                          style:
                                                              const TextStyle(
                                                                  fontSize:
                                                                      13),
                                                        ),
                                                        value:
                                                            _includeTestAccounts,
                                                        onChanged: (v) =>
                                                            setState(() =>
                                                                _includeTestAccounts =
                                                                    v),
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
                                                    .where((a) =>
                                                        a.uid == slip.uid)
                                                    .toList();
                                                final empTx = allTx
                                                    .where((t) =>
                                                        t.uid == slip.uid)
                                                    .toList();

                                                final lateCount = empAtt
                                                    .where((a) =>
                                                        a.lateMinutes > 0)
                                                    .length;
                                                final lateMins =
                                                    empAtt.fold<int>(
                                                  0,
                                                  (sum, a) =>
                                                      sum + a.lateMinutes,
                                                );
                                                final earlyCount = empAtt
                                                    .where((a) =>
                                                        a.earlyLeaveMinutes >
                                                        0)
                                                    .length;
                                                final earlyMins =
                                                    empAtt.fold<int>(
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
                                                    (nameCounts[slip
                                                                .employeeName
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
                                                        BorderRadius.circular(
                                                            16),
                                                    border: Border.all(
                                                        color: _surfaceBorder),
                                                  ),
                                                  child: InkWell(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            16),
                                                    onTap: () {
                                                      final emp =
                                                          empByUid[slip.uid];
                                                      if (emp == null) return;
                                                      PayrollMonthRecordSheet
                                                          .show(
                                                        context: context,
                                                        store: widget.store,
                                                        payrollService:
                                                            _payrollService,
                                                        loggedBy: widget
                                                            .currentUser
                                                            .username,
                                                        canLogTx: _canLogTx,
                                                        isAdmin: _isAdmin,
                                                        emp: emp,
                                                        slip: slip,
                                                        monthKey: monthKey,
                                                        isMonthLocked:
                                                            isMonthLocked,
                                                        activeLoan: _isAdmin
                                                            ? loanByUid[emp.uid]
                                                            : null,
                                                        empAttendance: empAtt,
                                                        empTransactions: empTx,
                                                        onAddEntry: () =>
                                                            PayrollTransactionDialog
                                                                .show(
                                                          context: context,
                                                          store: widget.store,
                                                          currentUser: widget
                                                              .currentUser,
                                                          payrollService:
                                                              _payrollService,
                                                          monthKey: monthKey,
                                                          employees: [emp],
                                                          preselected: emp,
                                                          onToast: _toast,
                                                        ),
                                                        onToast: _toast,
                                                      );
                                                    },
                                                    child: Padding(
                                                      padding:
                                                          const EdgeInsets.all(
                                                              14),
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
                                                                      spacing:
                                                                          6,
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
                                                                            padding: const EdgeInsets.symmetric(
                                                                              horizontal: 6,
                                                                              vertical: 2,
                                                                            ),
                                                                            decoration: BoxDecoration(
                                                                              color: const Color(0xFFE8EEF5),
                                                                              borderRadius: BorderRadius.circular(6),
                                                                            ),
                                                                            child: Text(
                                                                              '@${slip.username}',
                                                                              style: const TextStyle(
                                                                                fontSize: 10,
                                                                                fontWeight: FontWeight.bold,
                                                                                color: _navy,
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
                                                                      fontSize:
                                                                          19,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .bold,
                                                                      color:
                                                                          _teal,
                                                                    ),
                                                                  ),
                                                                  const SizedBox(
                                                                      height:
                                                                          4),
                                                                  OutlinedButton
                                                                      .icon(
                                                                    onPressed: () =>
                                                                        _payrollService
                                                                            .printOrDownloadPayslipPdf(
                                                                      store: widget
                                                                          .store,
                                                                      slip:
                                                                          slip,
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
                                                                        vertical:
                                                                            4,
                                                                      ),
                                                                      foregroundColor:
                                                                          _navy,
                                                                      side:
                                                                          const BorderSide(
                                                                        color:
                                                                            _surfaceBorder,
                                                                      ),
                                                                    ),
                                                                    icon:
                                                                        const Icon(
                                                                      Icons
                                                                          .picture_as_pdf_rounded,
                                                                      size:
                                                                          14,
                                                                    ),
                                                                    label:
                                                                        Text(
                                                                      _tr(
                                                                          'PDF Slip',
                                                                          'PDF पर्ची'),
                                                                      style:
                                                                          const TextStyle(
                                                                        fontSize:
                                                                            11,
                                                                        fontWeight:
                                                                            FontWeight.w600,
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
                                                          const SizedBox(
                                                              height: 8),
                                                          Row(
                                                            children: [
                                                              Expanded(
                                                                child: Text(
                                                                  '${_tr("Base", "बेस")} ₹${slip.earnedBasePay.toStringAsFixed(0)} • ${_tr("Adv", "एडवांस")} ₹${slip.advanceTotal.toStringAsFixed(0)} • ${_tr("Ded", "कटौती")} ₹${(slip.deductionTotal + slip.shortfallPenalty).toStringAsFixed(0)}',
                                                                  style:
                                                                      const TextStyle(
                                                                    fontSize:
                                                                        12,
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
                                                          const SizedBox(
                                                              height: 6),
                                                          ClipRRect(
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        99),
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
      },
    );
  }
}
