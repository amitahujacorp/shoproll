import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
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

class TodayFloorScreen extends StatefulWidget {
  final EmployeeModel currentUser;
  final StoreModel store;

  const TodayFloorScreen({
    super.key,
    required this.currentUser,
    required this.store,
  });

  @override
  State<TodayFloorScreen> createState() => _TodayFloorScreenState();
}

class _TodayFloorScreenState extends State<TodayFloorScreen> {
  final AttendanceService _attService = AttendanceService();
  final StoreService _storeService = StoreService();
  final PayrollService _payrollService = PayrollService();

  DateTime _selectedDate = DateTime.now();
  String _statusFilter = 'all';
  bool _punchBusy = false;
  Timer? _liveTicker;

  bool get _isAdmin => widget.currentUser.role == 'admin';
  bool get _isAdminOrMgr =>
      widget.currentUser.role == 'admin' || widget.currentUser.role == 'manager';
  bool get _canEditPunches =>
      _isAdmin ||
      (widget.currentUser.role == 'manager' &&
          widget.store.allowManagerPunchEdits);

  bool get _isToday {
    final now = DateTime.now();
    return _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
  }

  @override
  void initState() {
    super.initState();
    _liveTicker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _liveTicker?.cancel();
    super.dispose();
  }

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

  String _fmtTime(DateTime? dt) {
    if (dt == null) return '--:--';
    return AttendanceService.formatTime24(dt);
  }

  String _fmt24Hour(int h, int m) {
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  Future<TimeOfDay?> _pickTime24(BuildContext ctx, TimeOfDay initial) {
    return showTimePicker(
      context: ctx,
      initialTime: initial,
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }

  ShiftModel _resolveShiftFor(EmployeeModel emp, List<ShiftModel> shifts) {
    for (final s in shifts) {
      if (s.shiftId == emp.shiftId) return s;
    }
    return shifts.isNotEmpty
        ? shifts.first
        : const ShiftModel(shiftId: 'default', name: 'Regular Shift');
  }

  Widget _buildMiniAvatar(EmployeeModel emp, Color accent) {
    Uint8List? bytes;
    if (emp.photoBase64 != null && emp.photoBase64!.isNotEmpty) {
      try {
        bytes = base64Decode(emp.photoBase64!);
      } catch (_) {
        bytes = null;
      }
    }

    return CircleAvatar(
      radius: 19,
      backgroundColor: accent.withValues(alpha: 0.14),
      backgroundImage: bytes != null ? MemoryImage(bytes) : null,
      child: bytes == null
          ? Text(
              emp.fullName.isNotEmpty ? emp.fullName[0].toUpperCase() : 'S',
              style: TextStyle(fontWeight: FontWeight.bold, color: accent),
            )
          : null,
    );
  }

  Future<void> _handlePunchIn(ShiftModel shift) async {
    setState(() => _punchBusy = true);
    final res = await _attService.punchIn(
      employee: widget.currentUser,
      store: widget.store,
      shift: shift,
    );
    if (!mounted) return;
    setState(() => _punchBusy = false);
    _toast(res.message, isError: !res.success);
  }

  Future<void> _handlePunchOut(
    ShiftModel shift,
    AttendanceModel existingRecord,
  ) async {
    setState(() => _punchBusy = true);
    final res = await _attService.punchOut(
      employee: widget.currentUser,
      store: widget.store,
      shift: shift,
      existingRecord: existingRecord,
    );
    if (!mounted) return;
    setState(() => _punchBusy = false);
    _toast(res.message, isError: !res.success);
  }

  Future<void> _handleToggleBreak(AttendanceModel record) async {
    setState(() => _punchBusy = true);
    final res = await _attService.toggleBreak(
      storeId: widget.store.storeId,
      record: record,
    );
    if (!mounted) return;
    setState(() => _punchBusy = false);
    _toast(res.message, isError: !res.success);
  }

  void _openOvertimeAdjustDialog(EmployeeModel emp, AttendanceModel rec) {
    final minsCtrl = TextEditingController(
      text: rec.pendingOvertimeMinutes.toString(),
    );
    final remarkCtrl = TextEditingController(text: rec.remarks);
    bool saving = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final currentMins =
              (int.tryParse(minsCtrl.text) ?? 0).clamp(0, 600);
          final estRupees = (currentMins / 60.0) * emp.otHourlyRate;

          return AlertDialog(
            title: Row(
              children: [
                Expanded(child: Text('Overtime Approval — ${emp.fullName}')),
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
                  Text(
                    'Date: ${AttendanceService.formatDateKeyWithDay(rec.date)} • Detected Extra: +${rec.pendingOvertimeMinutes} mins',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      IconButton.outlined(
                        onPressed: () {
                          final next = (currentMins - 15).clamp(0, 600);
                          minsCtrl.text = next.toString();
                          setDialogState(() {});
                        },
                        icon: const Icon(Icons.remove_rounded),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: minsCtrl,
                          textAlign: TextAlign.center,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          onChanged: (_) => setDialogState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Approved OT Mins',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        onPressed: () {
                          final next = (currentMins + 15).clamp(0, 600);
                          minsCtrl.text = next.toString();
                          setDialogState(() {});
                        },
                        icon: const Icon(Icons.add_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE6F4F1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Approved Payout: $currentMins mins → ₹${estRupees.toStringAsFixed(0)} (@ ₹${emp.otHourlyRate.toStringAsFixed(1)}/hr)',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: Color(0xFF0B5E58),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: remarkCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Approval Note (Optional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving
                    ? null
                    : () async {
                        setDialogState(() => saving = true);
                        await _attService.rejectOvertime(
                          storeId: widget.store.storeId,
                          recordId: rec.recordId,
                        );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        _toast('Rejected overtime for ${emp.fullName}');
                      },
                child: const Text('Reject (0m)',
                    style: TextStyle(color: Colors.red)),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        setDialogState(() => saving = true);
                        await _attService.approveOrAdjustOvertime(
                          storeId: widget.store.storeId,
                          recordId: rec.recordId,
                          approvedMinutes: currentMins,
                          remarkNote: remarkCtrl.text,
                        );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        _toast(
                            'Approved $currentMins mins OT for ${emp.fullName}');
                      },
                child: Text(saving ? 'Saving...' : 'Approve $currentMins m'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dateKey = AttendanceService.formatDateKey(_selectedDate);
    final monthKey = dateKey.substring(0, 7);

    return StreamBuilder<List<ShiftModel>>(
      stream: _storeService.streamShifts(widget.store.storeId),
      builder: (context, shiftSnap) {
        final shifts = shiftSnap.data ?? const <ShiftModel>[];
        final myShift = _resolveShiftFor(widget.currentUser, shifts);

        return StreamBuilder<ShopDayOverrideModel?>(
          stream: _attService.streamDayOverride(widget.store.storeId, dateKey),
          builder: (context, ovSnap) {
            final dayOverride = ovSnap.data;

            return StreamBuilder<List<AttendanceModel>>(
              stream:
                  _attService.streamDailyAttendance(widget.store.storeId, dateKey),
              builder: (context, attSnap) {
                final dailyRecords = attSnap.data ?? const <AttendanceModel>[];
                final recByUid = <String, AttendanceModel>{
                  for (final r in dailyRecords) r.uid: r,
                };

                final myTodayRecord = recByUid[widget.currentUser.uid];

                if (!_isAdminOrMgr) {
                  return StreamBuilder<List<AttendanceModel>>(
                    stream: _payrollService.streamMonthlyAttendance(
                      widget.store.storeId,
                      monthKey,
                    ),
                    builder: (context, mAttSnap) {
                      return StreamBuilder<List<StaffTransactionModel>>(
                        stream: _payrollService.streamMonthlyTransactions(
                          widget.store.storeId,
                          monthKey,
                        ),
                        builder: (context, mTxSnap) {
                          return StreamBuilder<DayOverrideMap>(
                            stream: _payrollService.streamMonthlyDayOverrides(
                              widget.store.storeId,
                              monthKey,
                            ),
                            builder: (context, mOvSnap) {
                              final liveSlip =
                                  _payrollService.calculateEmployeePayroll(
                                store: widget.store,
                                emp: widget.currentUser,
                                shift: myShift,
                                monthKey: monthKey,
                                allAttendance: mAttSnap.data ?? const [],
                                allTransactions: mTxSnap.data ?? const [],
                                dayOverrides: mOvSnap.data ?? const {},
                                includeLiveTodayShift: true,
                              );

                              return ListView(
                                padding: const EdgeInsets.all(14),
                                children: [
                                  _buildSelfPunchCard(
                                    myShift,
                                    myTodayRecord,
                                    dayOverride,
                                  ),
                                  const SizedBox(height: 12),
                                  _buildEmployeeLiveEarningsCard(liveSlip),
                                ],
                              );
                            },
                          );
                        },
                      );
                    },
                  );
                }

                return StreamBuilder<List<EmployeeModel>>(
                  stream: _storeService.streamEmployees(widget.store.storeId),
                  builder: (context, empSnap) {
                    final allEmployees =
                        empSnap.data ?? const <EmployeeModel>[];
                    final activeStaff = allEmployees.where((e) {
                      if (e.status == 'separated') {
                        if (e.lastWorkingDate != null &&
                            e.lastWorkingDate!.isNotEmpty &&
                            dateKey.compareTo(e.lastWorkingDate!) <= 0) {
                          return true;
                        }
                        return false;
                      }
                      if (e.status == 'long_leave') {
                        if (e.leaveStartDate != null &&
                            e.leaveEndDate != null &&
                            e.leaveStartDate!.isNotEmpty &&
                            e.leaveEndDate!.isNotEmpty &&
                            dateKey.compareTo(e.leaveStartDate!) >= 0 &&
                            dateKey.compareTo(e.leaveEndDate!) <= 0) {
                          return false;
                        }
                      }
                      return true;
                    }).toList();

                    int onFloorCount = 0;
                    int completedCount = 0;
                    int missingOutCount = 0;
                    int lateCount = 0;
                    int notInCount = 0;

                    for (final emp in activeStaff) {
                      final rec = recByUid[emp.uid];
                      if (rec == null || rec.punchInTime == null) {
                        if (rec == null || rec.status == 'absent') {
                          notInCount++;
                        }
                      } else if (rec.isClockedIn) {
                        if (_isToday) {
                          onFloorCount++;
                        } else {
                          missingOutCount++;
                        }
                        if (rec.lateMinutes > 0) lateCount++;
                      } else {
                        completedCount++;
                        if (rec.lateMinutes > 0) lateCount++;
                      }
                    }

                    final filteredStaff = activeStaff.where((emp) {
                      final rec = recByUid[emp.uid];
                      switch (_statusFilter) {
                        case 'on_floor':
                          return rec != null && rec.isClockedIn;
                        case 'late':
                          return rec != null && rec.lateMinutes > 0;
                        case 'not_in':
                          return rec == null ||
                              (rec.punchInTime == null &&
                                  rec.status == 'absent');
                        default:
                          return true;
                      }
                    }).toList();

                    return ListView(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
                      children: [
                        _buildSelfPunchCard(myShift, myTodayRecord, dayOverride),
                        const SizedBox(height: 12),
                        _buildDateAndOverrideBar(dateKey, dayOverride),
                        const SizedBox(height: 10),
                        _buildFloorSummaryCard(
                          total: activeStaff.length,
                          onFloor: _isToday ? onFloorCount : missingOutCount,
                          firstStatLabel: _isToday ? 'On Floor' : 'Missing Out',
                          firstStatColor: _isToday
                              ? const Color(0xFF15803D)
                              : Colors.red.shade700,
                          completed: completedCount,
                          late: lateCount,
                          notIn: notInCount,
                        ),
                        const SizedBox(height: 10),
                        for (final emp in filteredStaff)
                          _buildStaffFloorRow(
                            emp: emp,
                            shift: _resolveShiftFor(emp, shifts),
                            rec: recByUid[emp.uid],
                            dateKey: dateKey,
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
  }

  Widget _buildEmployeeLiveEarningsCard(MonthlyPayslipSummary slip) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFDCE5E2)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.account_balance_wallet_rounded,
                    color: Color(0xFF0B5E58), size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'My Earnings Till Now (${slip.monthKey})',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE6F4F1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    slip.payrollModeUsed.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0B5E58),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFE6F4F1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Estimated Net Earned',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                      Text(
                        'Includes live shift & paid offs',
                        style: TextStyle(fontSize: 10, color: Colors.black45),
                      ),
                    ],
                  ),
                  Text(
                    '₹${slip.netPayable.toStringAsFixed(0)}',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0B5E58),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _timeBox(
                    'NET HOURS',
                    '${slip.totalNetWorkedHours.toStringAsFixed(1)}h',
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _timeBox(
                    'PAYABLE DAYS',
                    slip.payableDays.toStringAsFixed(1),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _timeBox(
                    'ADVANCES',
                    '₹${slip.advanceTotal.toStringAsFixed(0)}',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelfPunchCard(
    ShiftModel shift,
    AttendanceModel? todayRec,
    ShopDayOverrideModel? dayOverride,
  ) {
    final now = DateTime.now();
    final isClockedIn = todayRec != null && todayRec.isClockedIn;
    final isCompleted = todayRec != null && todayRec.isCompleted;
    final isOnBreak = todayRec != null && todayRec.isOnBreak;

    int liveBreakMins = todayRec?.breakMinutes ?? 0;
    if (isOnBreak && todayRec.activeBreakStartTime != null) {
      liveBreakMins +=
          now.difference(todayRec.activeBreakStartTime!).inMinutes.clamp(0, 300);
    }

    String liveDurationText = '--';
    if (todayRec != null && todayRec.punchInTime != null) {
      final end = todayRec.punchOutTime ?? now;
      final netMins =
          (end.difference(todayRec.punchInTime!).inMinutes - liveBreakMins)
              .clamp(0, 1440);
      final h = netMins ~/ 60;
      final m = netMins % 60;
      liveDurationText = '${h}h ${m}m';
    }

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFDCE5E2)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _buildMiniAvatar(widget.currentUser, const Color(0xFF0B5E58)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${widget.currentUser.fullName} • ${AttendanceService.formatDateWithDay(now)}',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${shift.name} (${shift.formattedWindow})',
                        style: const TextStyle(
                            fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: isOnBreak
                        ? Colors.amber.shade100
                        : (isClockedIn
                            ? const Color(0xFFDCFCE7)
                            : (isCompleted
                                ? const Color(0xFFDBEAFE)
                                : Colors.grey.shade200)),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    isOnBreak
                        ? 'ON BREAK'
                        : (isClockedIn
                            ? 'ON FLOOR'
                            : (isCompleted ? 'SHIFT DONE' : 'NOT PUNCHED')),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isOnBreak
                          ? Colors.amber.shade900
                          : (isClockedIn
                              ? const Color(0xFF15803D)
                              : (isCompleted
                                  ? const Color(0xFF1E3A5F)
                                  : Colors.black54)),
                    ),
                  ),
                ),
              ],
            ),
            if (dayOverride != null) ...[
              const SizedBox(height: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade300),
                ),
                child: Text(
                  '${dayOverride.summaryLabel}${dayOverride.reason.isNotEmpty ? " (${dayOverride.reason})" : ""}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.amber.shade900,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _timeBox('PUNCH IN', _fmtTime(todayRec?.punchInTime)),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _timeBox('BREAK', '${liveBreakMins}m'),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _timeBox('PUNCH OUT', _fmtTime(todayRec?.punchOutTime)),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _timeBox('NET HRS', liveDurationText),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (!isClockedIn && !isCompleted)
              FilledButton.icon(
                onPressed: _punchBusy ? null : () => _handlePunchIn(shift),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF15803D),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: const Icon(Icons.login_rounded),
                label: Text(
                  _punchBusy ? 'Checking GPS...' : 'Punch In Now',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold),
                ),
              )
            else if (isClockedIn)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _punchBusy
                          ? null
                          : () => _handleToggleBreak(todayRec),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        foregroundColor: Colors.amber.shade900,
                        side: BorderSide(color: Colors.amber.shade700),
                      ),
                      icon: Icon(
                        isOnBreak
                            ? Icons.play_arrow_rounded
                            : Icons.free_breakfast_rounded,
                        size: 20,
                      ),
                      label: Text(
                        isOnBreak ? 'End Break' : 'Start Break',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _punchBusy
                          ? null
                          : () => _handlePunchOut(shift, todayRec),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFC2410C),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      icon: const Icon(Icons.logout_rounded, size: 20),
                      label: Text(
                        _punchBusy ? 'Checking...' : 'Punch Out',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                ],
              )
            else
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFE6F4F1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  todayRec.hasPendingOvertime
                      ? 'Shift completed • ${todayRec.workedHours}h net • +${todayRec.pendingOvertimeMinutes}m OT awaiting approval'
                      : 'Shift completed • ${todayRec.workedHours}h net${todayRec.overtimeMinutes > 0 ? " • +${todayRec.overtimeMinutes}m OT" : ""}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0B5E58),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _timeBox(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF6F9F8),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2ECE9)),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.bold,
              color: Colors.black54,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _buildDateAndOverrideBar(
    String dateKey,
    ShopDayOverrideModel? dayOverride,
  ) {
    final now = DateTime.now();
    final isFutureDate =
        DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day)
            .isAfter(DateTime(now.year, now.month, now.day));

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFDCE5E2)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: () {
                setState(() {
                  _selectedDate =
                      _selectedDate.subtract(const Duration(days: 1));
                });
              },
            ),
            Expanded(
              child: InkWell(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _selectedDate,
                    firstDate: DateTime(2025),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                  );
                  if (picked != null) {
                    setState(() => _selectedDate = picked);
                  }
                },
                child: Column(
                  children: [
                    Text(
                      _isToday
                          ? 'Floor (${AttendanceService.formatDateWithDay(_selectedDate)})'
                          : isFutureDate
                              ? 'Scheduled (${AttendanceService.formatDateWithDay(_selectedDate)})'
                              : 'Log (${AttendanceService.formatDateWithDay(_selectedDate)})',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    Text(
                      dayOverride != null
                          ? dayOverride.summaryLabel
                          : 'Normal Store Hours • Tap for Calendar',
                      style: TextStyle(
                        fontSize: 11,
                        color: dayOverride != null
                            ? Colors.deepOrange.shade800
                            : Colors.black54,
                        fontWeight: dayOverride != null
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: () {
                setState(() {
                  _selectedDate = _selectedDate.add(const Duration(days: 1));
                });
              },
            ),
            if (_isAdmin)
              TextButton.icon(
                onPressed: () => _openDayOverrideDialog(dateKey, dayOverride),
                icon: const Icon(Icons.store_mall_directory_outlined, size: 17),
                label: const Text('Timing', style: TextStyle(fontSize: 12)),
              ),
          ],
        ),
      ),
    );
  }

  void _openDayOverrideDialog(
    String dateKey,
    ShopDayOverrideModel? existing,
  ) {
    String mode = (existing == null || existing.type == 'normal')
        ? 'normal'
        : (existing.type == 'holiday' ? 'holiday' : 'custom_hours');

    bool hasLateOpen = existing?.hasLateOpen ?? false;
    int openH = existing?.actualOpenHour ?? 11;
    int openM = existing?.actualOpenMinute ?? 0;

    bool hasCustomClose = existing?.hasCustomClose ?? false;
    int closeH = existing?.actualCloseHour ?? 19;
    int closeM = existing?.actualCloseMinute ?? 0;

    final reasonCtrl = TextEditingController(text: existing?.reason ?? '');

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isAmClose = hasCustomClose && closeH < 12;

          return AlertDialog(
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    'Shop Timing (${AttendanceService.formatDateKeyWithDay(dateKey)})',
                    style: const TextStyle(fontSize: 16),
                  ),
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
                    value: mode,
                    decoration: const InputDecoration(
                      labelText: 'Day Schedule Mode',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'normal',
                        child: Text('Normal Shift Hours (Default)'),
                      ),
                      DropdownMenuItem(
                        value: 'custom_hours',
                        child:
                            Text('Custom Opening / Closing Hours (Combined)'),
                      ),
                      DropdownMenuItem(
                        value: 'holiday',
                        child: Text('Full Paid Store Holiday (Festival/Bandh)'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setDialogState(() {
                          mode = v;
                          if (mode == 'custom_hours' &&
                              !hasLateOpen &&
                              !hasCustomClose) {
                            hasLateOpen = true;
                          }
                        });
                      }
                    },
                  ),
                  if (mode == 'custom_hours') ...[
                    const SizedBox(height: 12),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: hasLateOpen,
                      title: const Text(
                        'Shop Opened Late',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Waives late arrival penalties before actual open time',
                        style: TextStyle(fontSize: 11),
                      ),
                      onChanged: (v) =>
                          setDialogState(() => hasLateOpen = v ?? false),
                    ),
                    if (hasLateOpen)
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await _pickTime24(
                            ctx,
                            TimeOfDay(hour: openH, minute: openM),
                          );
                          if (picked != null) {
                            setDialogState(() {
                              openH = picked.hour;
                              openM = picked.minute;
                            });
                          }
                        },
                        icon: const Icon(Icons.access_time_rounded, size: 17),
                        label: Text(
                            'Actual Opening Time: ${_fmt24Hour(openH, openM)}'),
                      ),
                    const Divider(height: 16),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: hasCustomClose,
                      title: const Text(
                        'Shop Closed Early or Late',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Credits early-closure hours or shifts OT start to late close',
                        style: TextStyle(fontSize: 11),
                      ),
                      onChanged: (v) =>
                          setDialogState(() => hasCustomClose = v ?? false),
                    ),
                    if (hasCustomClose) ...[
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await _pickTime24(
                            ctx,
                            TimeOfDay(hour: closeH, minute: closeM),
                          );
                          if (picked != null) {
                            setDialogState(() {
                              closeH = picked.hour;
                              closeM = picked.minute;
                            });
                          }
                        },
                        icon: const Icon(Icons.access_time_rounded, size: 17),
                        label: Text(
                            'Actual Closing Time: ${_fmt24Hour(closeH, closeM)}'),
                      ),
                      if (isAmClose)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'Note: ${_fmt24Hour(closeH, closeM)} is morning (00:00–11:59). For evening, choose 18:00–22:00.',
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.red.shade700,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ],
                  if (mode != 'normal') ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: reasonCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Reason (e.g. Rain, Festival, Stock Audit)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () async {
                  await _attService.saveDayOverride(
                    widget.store.storeId,
                    ShopDayOverrideModel(
                      date: dateKey,
                      monthKey: dateKey.substring(0, 7),
                      type: mode,
                      hasLateOpen: mode == 'custom_hours' ? hasLateOpen : false,
                      actualOpenHour:
                          (mode == 'custom_hours' && hasLateOpen) ? openH : null,
                      actualOpenMinute:
                          (mode == 'custom_hours' && hasLateOpen) ? openM : null,
                      hasCustomClose:
                          mode == 'custom_hours' ? hasCustomClose : false,
                      actualCloseHour: (mode == 'custom_hours' && hasCustomClose)
                          ? closeH
                          : null,
                      actualCloseMinute:
                          (mode == 'custom_hours' && hasCustomClose)
                              ? closeM
                              : null,
                      reason: reasonCtrl.text,
                    ),
                  );
                  if (!ctx.mounted) return;
                  Navigator.of(ctx).pop();
                  _toast('Updated store timing for $dateKey');
                },
                child: const Text('Save Timing'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildFloorSummaryCard({
    required int total,
    required int onFloor,
    required String firstStatLabel,
    required Color firstStatColor,
    required int completed,
    required int late,
    required int notIn,
  }) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFDCE5E2)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _statTile(
                    firstStatLabel,
                    '$onFloor/$total',
                    firstStatColor,
                    'on_floor',
                  ),
                ),
                Expanded(
                  child: _statTile(
                    'Done',
                    '$completed',
                    const Color(0xFF1E3A5F),
                    'all',
                  ),
                ),
                Expanded(
                  child: _statTile(
                    'Late',
                    '$late',
                    const Color(0xFFC2410C),
                    'late',
                  ),
                ),
                Expanded(
                  child: _statTile(
                    'Not In',
                    '$notIn',
                    Colors.red.shade700,
                    'not_in',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statTile(String label, String val, Color color, String filterKey) {
    final active = _statusFilter == filterKey;
    return InkWell(
      onTap: () => setState(() {
        _statusFilter = active ? 'all' : filterKey;
      }),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: active ? color.withValues(alpha: 0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          children: [
            Text(
              val,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(label,
                style: const TextStyle(fontSize: 11, color: Colors.black54)),
          ],
        ),
      ),
    );
  }

  Widget _buildStaffFloorRow({
    required EmployeeModel emp,
    required ShiftModel shift,
    required AttendanceModel? rec,
    required String dateKey,
  }) {
    String statusText = 'NOT IN';
    Color statusColor = Colors.black45;
    String subLine =
        '${shift.name}${emp.isTestAccount ? " • TEST USER" : ""}';

    if (rec != null) {
      if (rec.status == 'paid_off') {
        statusText = 'PAID OFF';
        statusColor = const Color(0xFF1E3A5F);
        subLine = rec.remarks.isNotEmpty ? rec.remarks : 'Weekly Paid Off';
      } else if (rec.status == 'leave') {
        statusText = 'LEAVE';
        statusColor = Colors.deepPurple;
        subLine = rec.remarks.isNotEmpty ? rec.remarks : 'Approved Leave';
      } else if (rec.status == 'absent') {
        statusText = 'ABSENT';
        statusColor = Colors.red.shade700;
        subLine = rec.remarks.isNotEmpty ? rec.remarks : 'Marked Absent';
      } else if (rec.isOnBreak && _isToday) {
        statusText = 'ON BREAK';
        statusColor = Colors.amber.shade900;
        subLine =
            'In: ${_fmtTime(rec.punchInTime)} • Break: ${rec.breakMinutes}m';
      } else if (rec.isClockedIn) {
        if (_isToday) {
          statusText = 'ON FLOOR';
          statusColor = const Color(0xFF15803D);
        } else {
          statusText = 'MISSING OUT';
          statusColor = Colors.red.shade700;
        }
        subLine =
            'In: ${_fmtTime(rec.punchInTime)}${rec.breakMinutes > 0 ? " • Brk ${rec.breakMinutes}m" : ""}${rec.lateMinutes > 0 ? " • Late ${rec.lateMinutes}m" : ""}';
      } else if (rec.isCompleted) {
        statusText = rec.status == 'half_day' ? 'HALF DAY' : 'DONE';
        statusColor = rec.status == 'half_day'
            ? const Color(0xFFC2410C)
            : const Color(0xFF1E3A5F);
        subLine =
            '${_fmtTime(rec.punchInTime)}–${_fmtTime(rec.punchOutTime)} (${rec.workedHours}h)${rec.lateMinutes > 0 ? " • L:${rec.lateMinutes}m" : ""}${rec.earlyLeaveMinutes > 0 ? " • E:${rec.earlyLeaveMinutes}m" : ""}${rec.overtimeMinutes > 0 ? " • OT:${rec.overtimeMinutes}m" : ""}';
      }
    }

    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFDCE5E2)),
      ),
      child: ListTile(
        leading: _buildMiniAvatar(emp, statusColor),
        title: Row(
          children: [
            Expanded(
              child: Text(
                emp.fullName,
                style:
                    const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                statusText,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: statusColor,
                ),
              ),
            ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(subLine, style: const TextStyle(fontSize: 12)),
            if (rec != null && rec.hasPendingOvertime && _isAdminOrMgr)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: ActionChip(
                  avatar: const Icon(Icons.more_time_rounded,
                      size: 15, color: Color(0xFFC2410C)),
                  label: Text(
                    'Review +${rec.pendingOvertimeMinutes}m OT',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFC2410C),
                    ),
                  ),
                  onPressed: () => _openOvertimeAdjustDialog(emp, rec),
                ),
              ),
          ],
        ),
        trailing: _canEditPunches
            ? IconButton(
                tooltip: 'Edit / Manual Attendance',
                icon: const Icon(Icons.edit_calendar_outlined, size: 20),
                onPressed: () =>
                    _openManualAttendanceDialog(emp, shift, rec, dateKey),
              )
            : null,
      ),
    );
  }

  void _openManualAttendanceDialog(
    EmployeeModel emp,
    ShiftModel shift,
    AttendanceModel? existing,
    String dateKey,
  ) {
    String status = existing?.status ?? 'present';
    TimeOfDay? inTime = existing?.punchInTime != null
        ? TimeOfDay.fromDateTime(existing!.punchInTime!)
        : TimeOfDay(hour: shift.startHour, minute: shift.startMinute);
    TimeOfDay? outTime = existing?.punchOutTime != null
        ? TimeOfDay.fromDateTime(existing!.punchOutTime!)
        : null;
    final breakCtrl = TextEditingController(
      text: (existing?.breakMinutes ?? 0).toString(),
    );
    final remarksCtrl = TextEditingController(text: existing?.remarks ?? '');

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              Expanded(
                child: Text(
                  '${emp.fullName} (${AttendanceService.formatDateKeyWithDay(dateKey)})',
                  style: const TextStyle(fontSize: 16),
                ),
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
              children: [
                DropdownButtonFormField<String>(
                  value: status,
                  decoration: const InputDecoration(
                    labelText: 'Attendance Status',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'present', child: Text('Present')),
                    DropdownMenuItem(
                        value: 'half_day', child: Text('Half Day')),
                    DropdownMenuItem(
                        value: 'paid_off', child: Text('Weekly Paid Off')),
                    DropdownMenuItem(
                        value: 'leave', child: Text('Approved Paid Leave')),
                    DropdownMenuItem(value: 'absent', child: Text('Absent')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => status = v);
                  },
                ),
                if (status == 'present' || status == 'half_day') ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final picked = await _pickTime24(
                              ctx,
                              inTime ?? const TimeOfDay(hour: 10, minute: 0),
                            );
                            if (picked != null) {
                              setDialogState(() => inTime = picked);
                            }
                          },
                          child: Text(inTime == null
                              ? 'Set In'
                              : 'In: ${_fmt24Hour(inTime!.hour, inTime!.minute)}'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final picked = await _pickTime24(
                              ctx,
                              outTime ?? const TimeOfDay(hour: 21, minute: 0),
                            );
                            if (picked != null) {
                              setDialogState(() => outTime = picked);
                            }
                          },
                          child: Text(outTime == null
                              ? 'Set Out'
                              : 'Out: ${_fmt24Hour(outTime!.hour, outTime!.minute)}'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: breakCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Break Duration (minutes)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: remarksCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Remarks (e.g. Forgot phone / Approved leave)',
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
              onPressed: () async {
                final parts = dateKey.split('-');
                final y = int.parse(parts[0]);
                final m = int.parse(parts[1]);
                final d = int.parse(parts[2]);

                DateTime? pIn;
                DateTime? pOut;
                if ((status == 'present' || status == 'half_day') &&
                    inTime != null) {
                  pIn = DateTime(y, m, d, inTime!.hour, inTime!.minute);
                }
                if ((status == 'present' || status == 'half_day') &&
                    outTime != null) {
                  pOut = DateTime(y, m, d, outTime!.hour, outTime!.minute);
                }

                await _attService.saveManualAttendance(
                  store: widget.store,
                  targetEmployee: emp,
                  shift: shift,
                  dateKey: dateKey,
                  status: status,
                  punchIn: pIn,
                  punchOut: pOut,
                  breakMinutes: int.tryParse(breakCtrl.text) ?? 0,
                  remarks: remarksCtrl.text,
                );
                if (!ctx.mounted) return;
                Navigator.of(ctx).pop();
                _toast('Updated attendance for ${emp.fullName}');
              },
              child: const Text('Save Entry'),
            ),
          ],
        ),
      ),
    );
  }
}
