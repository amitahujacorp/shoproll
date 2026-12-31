import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/attendance_model.dart';
import '../models/employee_model.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
import '../services/attendance_service.dart';
import '../services/locale_service.dart';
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
  static const Color _teal = Color(0xFF0B5E58);
  static const Color _navy = Color(0xFF1E3A5F);
  static const Color _surfaceBorder = Color(0xFFD6E2DF);

  final AttendanceService _attService = AttendanceService();
  final StoreService _storeService = StoreService();

  DateTime _selectedDate = DateTime.now();
  String _statusFilter = 'all';
  bool _punchBusy = false;
  Timer? _liveTicker;

  String _tr(String en, String hi) => appLocaleController.tr(en, hi);

  bool get _isAdmin => widget.currentUser.role == 'admin';
  bool get _isAdminOrMgr =>
      widget.currentUser.role == 'admin' || widget.currentUser.role == 'manager';

  bool _canEditEmployee(EmployeeModel emp) {
    if (_isAdmin) return true;
    if (emp.role == 'admin') return false;
    return widget.currentUser.role == 'manager' &&
        widget.store.allowManagerPunchEdits;
  }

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
        backgroundColor: isError ? Colors.red.shade700 : _teal,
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

  bool _isOverduePastShiftEnd(ShiftModel shift, AttendanceModel? rec) {
    if (!_isToday || rec == null || !rec.isClockedIn) return false;
    final now = DateTime.now();
    final scheduledEnd = DateTime(
      now.year,
      now.month,
      now.day,
      shift.endHour,
      shift.endMinute,
    );
    return now.difference(scheduledEnd).inMinutes > 30;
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
      radius: 20,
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
    final now = DateTime.now();
    int totalBreak = existingRecord.breakMinutes;
    if (existingRecord.isOnBreak && existingRecord.activeBreakStartTime != null) {
      totalBreak += now
          .difference(existingRecord.activeBreakStartTime!)
          .inMinutes
          .clamp(0, 300);
    }

    String netSummary = '--';
    if (existingRecord.punchInTime != null) {
      final netMins =
          (now.difference(existingRecord.punchInTime!).inMinutes - totalBreak)
              .clamp(0, 1440);
      netSummary = '${netMins ~/ 60}h ${netMins % 60}m';
    }

    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => AlertDialog(
        title: Text(_tr('Confirm Punch Out', 'पंच-आउट की पुष्टि करें')),
        content: Text(
          _tr(
            'Punch out now at ${_fmtTime(now)}?\nNet worked: $netSummary (Break: ${totalBreak}m)',
            'क्या अभी ${_fmtTime(now)} पर पंच-आउट करना है?\nनेट समय: $netSummary (ब्रेक: ${totalBreak}m)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_tr('Cancel', 'रद्द करें')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFC2410C),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(_tr('Punch Out', 'पंच-आउट')),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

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
    if (!_isAdmin && emp.role == 'admin') return;
    final minsCtrl = TextEditingController(
      text: rec.pendingOvertimeMinutes.toString(),
    );
    final remarkCtrl = TextEditingController(text: rec.remarks);
    bool saving = false;

    showDialog<void>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final currentMins =
              (int.tryParse(minsCtrl.text) ?? 0).clamp(0, 600);
          final estRupees = (currentMins / 60.0) * emp.otHourlyRate;

          return AlertDialog(
            title: Row(
              children: [
                Expanded(
                  child: Text(
                      '${_tr("Overtime Approval", "ओवरटाइम मंज़ूरी")} — ${emp.fullName}'),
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
                  Text(
                    '${AttendanceService.formatDateKeyWithDay(rec.date).replaceFirst(',', ', ')} • +${rec.pendingOvertimeMinutes}m',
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
                          decoration: InputDecoration(
                            labelText: _tr('Approved OT Mins', 'मंज़ूर OT मिनट'),
                            border: const OutlineInputBorder(),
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
                      '$currentMins m → ₹${estRupees.toStringAsFixed(0)} (@ ₹${emp.otHourlyRate.toStringAsFixed(1)}/hr)',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: _teal,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: remarkCtrl,
                    decoration: InputDecoration(
                      labelText: _tr('Approval Note (Optional)', 'नोट (वैकल्पिक)'),
                      border: const OutlineInputBorder(),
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
                        _toast(_tr('Rejected overtime for ${emp.fullName}',
                            '${emp.fullName} का OT अस्वीकृत।'));
                      },
                child: Text(_tr('Reject (0m)', 'अस्वीकार (0m)'),
                    style: const TextStyle(color: Colors.red)),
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
                        _toast(_tr(
                            'Approved $currentMins mins OT for ${emp.fullName}',
                            '${emp.fullName} का $currentMins मिनट OT मंज़ूर।'));
                      },
                child: Text(saving
                    ? _tr('Saving...', 'सेव हो रहा है...')
                    : _tr('Approve $currentMins m', 'मंज़ूर $currentMins m')),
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

    return ValueListenableBuilder<Locale>(
      valueListenable: appLocaleController,
      builder: (context, locale, _) {
        return StreamBuilder<List<ShiftModel>>(
          stream: _storeService.streamShifts(widget.store.storeId),
          builder: (context, shiftSnap) {
            final shifts = shiftSnap.data ?? const <ShiftModel>[];
            final myShift = _resolveShiftFor(widget.currentUser, shifts);

            return StreamBuilder<ShopDayOverrideModel?>(
              stream:
                  _attService.streamDayOverride(widget.store.storeId, dateKey),
              builder: (context, ovSnap) {
                final dayOverride = ovSnap.data;

                return StreamBuilder<List<AttendanceModel>>(
                  stream: _attService.streamDailyAttendance(
                      widget.store.storeId, dateKey),
                  builder: (context, attSnap) {
                    final dailyRecords =
                        attSnap.data ?? const <AttendanceModel>[];
                    final recByUid = <String, AttendanceModel>{
                      for (final r in dailyRecords) r.uid: r,
                    };

                    final myTodayRecord = recByUid[widget.currentUser.uid];

                    if (!_isAdminOrMgr) {
                      return ListView(
                        padding: const EdgeInsets.all(12),
                        children: [
                          _buildSelfPunchCard(
                              myShift, myTodayRecord, dayOverride),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: _surfaceBorder),
                            ),
                            child: Text(
                              _tr(
                                'Salary & payslip details are private. Open the "My Payroll" tab at the bottom to check your own monthly summary and PDF slip.',
                                'वेतन और पे-स्लिप गोपनीय हैं। अपनी मासिक जानकारी और PDF के लिए नीचे "मेरा वेतन" टैब खोलें।',
                              ),
                              style: const TextStyle(
                                  fontSize: 12.5, color: Colors.black54),
                            ),
                          ),
                        ],
                      );
                    }

                    return StreamBuilder<List<EmployeeModel>>(
                      stream: _storeService.streamEmployees(widget.store.storeId),
                      builder: (context, empSnap) {
                        final allEmployees =
                            (empSnap.data ?? const <EmployeeModel>[])
                                .where((e) => _isAdmin || e.role != 'admin')
                                .toList();
                        final activeStaff = allEmployees.where((e) {
                          if (e.status == 'separated') {
                            if (e.lastWorkingDate != null &&
                                e.lastWorkingDate!.isNotEmpty &&
                                dateKey.compareTo(e.lastWorkingDate!) <= 0) {
                              return true;
                            }
                            return false;
                          }
                          if (e.status == 'long_leave' ||
                              e.status == 'on_hold') {
                            return false;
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
                            _buildSelfPunchCard(
                                myShift, myTodayRecord, dayOverride),
                            const SizedBox(height: 12),
                            _buildDateAndOverrideBar(dateKey, dayOverride),
                            const SizedBox(height: 10),
                            _buildFloorSummaryCard(
                              total: activeStaff.length,
                              onFloor:
                                  _isToday ? onFloorCount : missingOutCount,
                              firstStatLabel: _isToday
                                  ? _tr('On Floor', 'उपस्थित')
                                  : _tr('Missing Out', 'आउट बाक़ी'),
                              firstStatColor: _isToday
                                  ? const Color(0xFF15803D)
                                  : const Color(0xFFB91C1C),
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
      },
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
    final isOverdue = _isOverduePastShiftEnd(shift, todayRec);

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

    final statusBg = isOnBreak
        ? const Color(0xFFFEF3C7)
        : (isOverdue
            ? const Color(0xFFFEF3C7)
            : (isClockedIn
                ? const Color(0xFFDCFCE7)
                : (isCompleted ? const Color(0xFFDBEAFE) : Colors.white24)));
    final statusFg = isOnBreak
        ? const Color(0xFFB45309)
        : (isOverdue
            ? const Color(0xFFB45309)
            : (isClockedIn
                ? const Color(0xFF15803D)
                : (isCompleted ? _navy : Colors.white)));

    return Container(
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
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [_teal, _navy],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.vertical(top: Radius.circular(17)),
            ),
            child: Row(
              children: [
                _buildMiniAvatar(widget.currentUser, Colors.white),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.currentUser.fullName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${AttendanceService.formatDateWithDay(now).replaceFirst(',', ', ')} • ${shift.name} (${shift.formattedWindow})',
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    isOnBreak
                        ? _tr('ON BREAK', 'ब्रेक पर')
                        : (isOverdue
                            ? _tr('OVERDUE OUT', 'आउट बाक़ी')
                            : (isClockedIn
                                ? _tr('ON FLOOR', 'उपस्थित')
                                : (isCompleted
                                    ? _tr('SHIFT DONE', 'पूर्ण')
                                    : _tr('NOT PUNCHED', 'पंच नहीं')))),
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: statusFg,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (dayOverride != null) ...[
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFCD34D)),
                    ),
                    child: Text(
                      '${dayOverride.summaryLabel}${dayOverride.reason.isNotEmpty ? " (${dayOverride.reason})" : ""}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFB45309),
                      ),
                    ),
                  ),
                ],
                Row(
                  children: [
                    Expanded(
                      child: _timeBox(_tr('PUNCH IN', 'पंच इन'),
                          _fmtTime(todayRec?.punchInTime)),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child:
                          _timeBox(_tr('BREAK', 'ब्रेक'), '${liveBreakMins}m'),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _timeBox(_tr('PUNCH OUT', 'पंच आउट'),
                          _fmtTime(todayRec?.punchOutTime)),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _timeBox(
                          _tr('NET HRS', 'नेट घंटे'), liveDurationText),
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
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.login_rounded),
                    label: Text(
                      _punchBusy
                          ? _tr('Checking GPS...', 'GPS जांच रहा है...')
                          : _tr('Punch In Now', 'अभी पंच-इन करें'),
                      style: const TextStyle(
                          fontSize: 15.5, fontWeight: FontWeight.bold),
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
                            foregroundColor: const Color(0xFFB45309),
                            side: const BorderSide(color: Color(0xFFB45309)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: Icon(
                            isOnBreak
                                ? Icons.play_arrow_rounded
                                : Icons.free_breakfast_rounded,
                            size: 20,
                          ),
                          label: Text(
                            isOnBreak
                                ? _tr('End Break', 'ब्रेक समाप्त')
                                : _tr('Start Break', 'ब्रेक शुरू'),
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
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.logout_rounded, size: 20),
                          label: Text(
                            _punchBusy
                                ? _tr('Checking...', 'जांच रहा है...')
                                : _tr('Punch Out', 'पंच-आउट'),
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE6F4F1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      todayRec.hasPendingOvertime
                          ? _tr(
                              'Shift completed • ${todayRec.workedHours}h net • +${todayRec.pendingOvertimeMinutes}m OT awaiting approval',
                              'शिफ़्ट पूर्ण • ${todayRec.workedHours}h नेट • +${todayRec.pendingOvertimeMinutes}m OT मंज़ूरी बाक़ी',
                            )
                          : _tr(
                              'Shift completed • ${todayRec.workedHours}h net${todayRec.overtimeMinutes > 0 ? " • +${todayRec.overtimeMinutes}m OT" : ""}',
                              'शिफ़्ट पूर्ण • ${todayRec.workedHours}h नेट${todayRec.overtimeMinutes > 0 ? " • +${todayRec.overtimeMinutes}m OT" : ""}',
                            ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _teal,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _timeBox(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF6FAF9),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _surfaceBorder),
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
    final prettyDate = AttendanceService.formatDateWithDay(_selectedDate)
        .replaceFirst(',', ', ');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _surfaceBorder),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left_rounded),
            onPressed: () {
              setState(() {
                _selectedDate = _selectedDate.subtract(const Duration(days: 1));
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
                        ? '${_tr("Floor", "फ़्लोर")} ($prettyDate)'
                        : isFutureDate
                            ? '${_tr("Scheduled", "निर्धारित")} ($prettyDate)'
                            : '${_tr("Log", "रिकॉर्ड")} ($prettyDate)',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  Text(
                    dayOverride != null
                        ? dayOverride.summaryLabel
                        : _tr('Normal Store Hours • Tap for Calendar',
                            'सामान्य समय • कैलेंडर के लिए टैप करें'),
                    style: TextStyle(
                      fontSize: 11,
                      color: dayOverride != null
                          ? const Color(0xFFB45309)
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
              icon: const Icon(Icons.store_mall_directory_outlined,
                  size: 17, color: _teal),
              label: Text(_tr('Timing', 'समय'),
                  style: const TextStyle(fontSize: 12, color: _teal)),
            ),
        ],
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
    final prettyDialogDate = AttendanceService.formatDateKeyWithDay(dateKey)
        .replaceFirst(',', ', ');

    showDialog<void>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isAmClose = hasCustomClose && closeH < 12;

          return AlertDialog(
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    '${_tr("Shop Timing", "दुकान का समय")} ($prettyDialogDate)',
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: mode,
                      decoration: InputDecoration(
                        labelText: _tr('Day Schedule Mode', 'दिन का मोड'),
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 'normal',
                          child: Text(
                            _tr('Normal Shift Hours (Default)',
                                'सामान्य शिफ़्ट समय'),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'custom_hours',
                          child: Text(
                            _tr('Custom Open / Close Hours',
                                'विशेष खुलने / बंद होने का समय'),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'holiday',
                          child: Text(
                            _tr('Full Paid Store Holiday',
                                'पूरे दिन की पेड छुट्टी'),
                            overflow: TextOverflow.ellipsis,
                          ),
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
                        title: Text(
                          _tr('Shop Opened Late', 'दुकान देर से खुली'),
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w600),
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
                              '${_tr("Open", "खुलने का समय")}: ${_fmt24Hour(openH, openM)}'),
                        ),
                      const Divider(height: 16),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: hasCustomClose,
                        title: Text(
                          _tr('Shop Closed Early or Late',
                              'दुकान जल्दी या देर से बंद'),
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w600),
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
                              '${_tr("Close", "बंद होने का समय")}: ${_fmt24Hour(closeH, closeM)}'),
                        ),
                        if (isAmClose)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              _tr('Note: AM time selected.',
                                  'नोट: सुबह (AM) का समय चुना गया है।'),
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
                        decoration: InputDecoration(
                          labelText: _tr('Reason', 'कारण'),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(_tr('Cancel', 'रद्द करें')),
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
                  _toast(_tr('Updated store timing for $dateKey',
                      '$dateKey का समय अपडेट हुआ।'));
                },
                child: Text(_tr('Save Timing', 'समय सेव करें')),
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
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _surfaceBorder),
      ),
      child: Row(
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
            child: _statTile(_tr('Done', 'पूर्ण'), '$completed', _navy, 'all'),
          ),
          Expanded(
            child: _statTile(_tr('Late', 'देरी'), '$late',
                const Color(0xFFB45309), 'late'),
          ),
          Expanded(
            child: _statTile(_tr('Not In', 'अनुपस्थित'), '$notIn',
                const Color(0xFFB91C1C), 'not_in'),
          ),
        ],
      ),
    );
  }

  Widget _statTile(String label, String val, Color color, String filterKey) {
    final active = _statusFilter == filterKey;
    return InkWell(
      onTap: () => setState(() {
        _statusFilter = active ? 'all' : filterKey;
      }),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: active ? color.withValues(alpha: 0.14) : const Color(0xFFF6FAF9),
          borderRadius: BorderRadius.circular(10),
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
    String statusText = _tr('NOT IN', 'अनुपस्थित');
    Color statusColor = const Color(0xFF64748B);
    String subLine =
        '${shift.name}${emp.isTestAccount ? " • TEST USER" : ""}';
    final isOverdue = _isOverduePastShiftEnd(shift, rec);

    if (rec != null) {
      if (rec.status == 'paid_off') {
        statusText = _tr('PAID OFF', 'पेड छुट्टी');
        statusColor = _navy;
        subLine = rec.remarks.isNotEmpty
            ? rec.remarks
            : _tr('Weekly Paid Off', 'साप्ताहिक छुट्टी');
      } else if (rec.status == 'leave') {
        statusText = _tr('LEAVE', 'छुट्टी');
        statusColor = const Color(0xFF6D28D9);
        subLine = rec.remarks.isNotEmpty
            ? rec.remarks
            : _tr('Approved Leave', 'मंज़ूर छुट्टी');
      } else if (rec.status == 'absent') {
        statusText = _tr('ABSENT', 'अनुपस्थित');
        statusColor = const Color(0xFFB91C1C);
        subLine = rec.remarks.isNotEmpty
            ? rec.remarks
            : _tr('Marked Absent', 'अनुपस्थित');
      } else if (rec.isOnBreak && _isToday) {
        statusText = _tr('ON BREAK', 'ब्रेक पर');
        statusColor = const Color(0xFFB45309);
        subLine =
            'In: ${_fmtTime(rec.punchInTime)} • Break: ${rec.breakMinutes}m';
      } else if (rec.isClockedIn) {
        if (_isToday) {
          statusText =
              isOverdue ? _tr('OVERDUE OUT', 'आउट बाक़ी') : _tr('ON FLOOR', 'उपस्थित');
          statusColor =
              isOverdue ? const Color(0xFFB45309) : const Color(0xFF15803D);
        } else {
          statusText = _tr('MISSING OUT', 'आउट बाक़ी');
          statusColor = const Color(0xFFB91C1C);
        }
        subLine =
            'In: ${_fmtTime(rec.punchInTime)}${rec.breakMinutes > 0 ? " • Brk ${rec.breakMinutes}m" : ""}${rec.lateMinutes > 0 ? " • Late ${rec.lateMinutes}m" : ""}';
      } else if (rec.isCompleted) {
        statusText = rec.status == 'half_day'
            ? _tr('HALF DAY', 'आधा दिन')
            : _tr('DONE', 'पूर्ण');
        statusColor = rec.status == 'half_day' ? const Color(0xFFB45309) : _navy;
        subLine =
            '${_fmtTime(rec.punchInTime)}–${_fmtTime(rec.punchOutTime)} (${rec.workedHours}h)${rec.lateMinutes > 0 ? " • L:${rec.lateMinutes}m" : ""}${rec.earlyLeaveMinutes > 0 ? " • E:${rec.earlyLeaveMinutes}m" : ""}${rec.overtimeMinutes > 0 ? " • OT:${rec.overtimeMinutes}m" : ""}';
      }
    }

    final canEditThisEmp = _canEditEmployee(emp);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: isOverdue ? const Color(0xFFFFFBEB) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border(
          left: BorderSide(color: statusColor, width: 4),
          top: BorderSide(
            color: isOverdue ? const Color(0xFFFCD34D) : _surfaceBorder,
          ),
          right: BorderSide(
            color: isOverdue ? const Color(0xFFFCD34D) : _surfaceBorder,
          ),
          bottom: BorderSide(
            color: isOverdue ? const Color(0xFFFCD34D) : _surfaceBorder,
          ),
        ),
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
                color: statusColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(99),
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
            if (rec != null && rec.hasPendingOvertime && canEditThisEmp)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: ActionChip(
                  avatar: const Icon(Icons.more_time_rounded,
                      size: 15, color: Color(0xFFB45309)),
                  label: Text(
                    '${_tr("Review", "जांचें")} +${rec.pendingOvertimeMinutes}m OT',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFB45309),
                    ),
                  ),
                  onPressed: () => _openOvertimeAdjustDialog(emp, rec),
                ),
              ),
          ],
        ),
        trailing: canEditThisEmp
            ? IconButton(
                tooltip: _tr('Edit / Manual Attendance', 'हाज़िरी संपादित करें'),
                icon: const Icon(Icons.edit_calendar_outlined,
                    size: 20, color: _teal),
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
    if (!_canEditEmployee(emp)) return;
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
      useRootNavigator: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              Expanded(
                child: Text(
                  '${emp.fullName} (${AttendanceService.formatDateKeyWithDay(dateKey).replaceFirst(',', ', ')})',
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
                  isExpanded: true,
                  value: status,
                  decoration: InputDecoration(
                    labelText: _tr('Attendance Status', 'हाज़िरी स्थिति'),
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    DropdownMenuItem(
                        value: 'present', child: Text(_tr('Present', 'उपस्थित'))),
                    DropdownMenuItem(
                        value: 'half_day',
                        child: Text(_tr('Half Day', 'आधा दिन'))),
                    DropdownMenuItem(
                        value: 'paid_off',
                        child: Text(_tr('Weekly Paid Off', 'पेड छुट्टी'))),
                    DropdownMenuItem(
                        value: 'leave',
                        child: Text(_tr('Approved Paid Leave', 'मंज़ूर छुट्टी'))),
                    DropdownMenuItem(
                        value: 'absent', child: Text(_tr('Absent', 'अनुपस्थित'))),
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
                              ? _tr('Set In', 'इन चुनें')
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
                              ? _tr('Set Out', 'आउट चुनें')
                              : 'Out: ${_fmt24Hour(outTime!.hour, outTime!.minute)}'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: breakCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: _tr('Break Duration (minutes)', 'ब्रेक (मिनट)'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: remarksCtrl,
                  decoration: InputDecoration(
                    labelText: _tr('Remarks', 'टिप्पणी'),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(_tr('Cancel', 'रद्द करें')),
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
                _toast(_tr('Updated attendance for ${emp.fullName}',
                    '${emp.fullName} की हाज़िरी अपडेट हुई।'));
              },
              child: Text(_tr('Save Entry', 'सेव करें')),
            ),
          ],
        ),
      ),
    );
  }
}
