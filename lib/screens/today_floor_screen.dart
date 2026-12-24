import 'package:flutter/material.dart';
import '../models/attendance_model.dart';
import '../models/employee_model.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
import '../services/attendance_service.dart';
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

  DateTime _selectedDate = DateTime.now();
  String _searchQuery = '';
  String _statusFilter = 'all'; // 'all' | 'on_floor' | 'completed' | 'not_in'
  bool _punchBusy = false;

  bool get _isToday {
    final now = DateTime.now();
    return _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;
  }

  bool get _canEditPunches =>
      widget.currentUser.role == 'admin' ||
      (widget.currentUser.role == 'manager' &&
          widget.store.allowManagerPunchEdits);

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red.shade700 : Colors.teal.shade700,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _fmtTime(DateTime? dt) {
    if (dt == null) return '--:--';
    final h = dt.hour;
    final m = dt.minute.toString().padLeft(2, '0');
    final period = h >= 12 ? 'PM' : 'AM';
    final h12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
    return '${h12.toString().padLeft(2, '0')}:$m $period';
  }

  ShiftModel _resolveShift(EmployeeModel emp, List<ShiftModel> shifts) {
    for (final s in shifts) {
      if (s.shiftId == emp.shiftId) return s;
    }
    if (shifts.isNotEmpty) return shifts.first;
    return const ShiftModel(shiftId: 'default', name: 'Regular Store Shift');
  }

  @override
  Widget build(BuildContext context) {
    final dateKey = AttendanceService.formatDateKey(_selectedDate);
    final isAdminOrMgr = widget.currentUser.role == 'admin' ||
        widget.currentUser.role == 'manager';

    return StreamBuilder<List<ShiftModel>>(
      stream: _storeService.streamShifts(widget.store.storeId),
      builder: (context, shiftSnap) {
        final shifts = shiftSnap.data ?? const <ShiftModel>[];

        return StreamBuilder<List<EmployeeModel>>(
          stream: _storeService.streamEmployees(widget.store.storeId),
          builder: (context, empSnap) {
            final activeStaff = (empSnap.data ?? const <EmployeeModel>[])
                .where((e) => e.status == 'active')
                .toList();

            return StreamBuilder<List<AttendanceModel>>(
              stream: _attService.streamDailyAttendance(
                widget.store.storeId,
                dateKey,
              ),
              builder: (context, attSnap) {
                final records = attSnap.data ?? const <AttendanceModel>[];
                final recByUid = <String, AttendanceModel>{
                  for (final r in records) r.uid: r,
                };

                final myTodayRecord = recByUid[widget.currentUser.uid];
                final myShift = _resolveShift(widget.currentUser, shifts);

                return Scaffold(
                  backgroundColor: const Color(0xFFF4F7F6),
                  body: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
                    children: [
                      if (_isToday)
                        _buildSelfPunchCard(myTodayRecord, myShift),
                      if (isAdminOrMgr) ...[
                        const SizedBox(height: 12),
                        _buildDateAndSummaryHeader(activeStaff, recByUid, dateKey),
                        const SizedBox(height: 10),
                        _buildFloorList(activeStaff, recByUid, shifts, dateKey),
                      ] else if (!_isToday) ...[
                        const SizedBox(height: 20),
                        const Center(
                          child: Text('Switch back to Today to punch in or out.'),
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
  }

  Widget _buildSelfPunchCard(AttendanceModel? myRecord, ShiftModel myShift) {
    final isClockedIn = myRecord?.isClockedIn == true;
    final isCompleted = myRecord?.isCompleted == true;

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.fingerprint_rounded,
                    color: Color(0xFF0F766E), size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'My Attendance (${AttendanceService.formatDateKey(DateTime.now())})',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${myShift.name} • ${myShift.formattedWindow}',
                        style: const TextStyle(
                            fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _timeBox('PUNCH IN', _fmtTime(myRecord?.punchInTime)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _timeBox('PUNCH OUT', _fmtTime(myRecord?.punchOutTime)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _timeBox(
                    'HOURS',
                    myRecord != null && myRecord.workedHours > 0
                        ? '${myRecord.workedHours.toStringAsFixed(1)}h'
                        : '--',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (isCompleted)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.teal.shade50,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Shift completed (${myRecord!.workedHours.toStringAsFixed(1)} hrs${myRecord.overtimeMinutes > 0 ? " • +${myRecord.overtimeMinutes}m OT" : ""}).',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Colors.teal.shade800,
                  ),
                ),
              )
            else if (isClockedIn)
              FilledButton.icon(
                onPressed: _punchBusy
                    ? null
                    : () async {
                        setState(() => _punchBusy = true);
                        final res = await _attService.punchOut(
                          employee: widget.currentUser,
                          store: widget.store,
                          shift: myShift,
                          existingRecord: myRecord!,
                        );
                        if (!mounted) return;
                        setState(() => _punchBusy = false);
                        _toast(res.message, isError: !res.success);
                      },
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.deepOrange.shade700,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: const Icon(Icons.logout_rounded),
                label: Text(
                  _punchBusy
                      ? 'Verifying Store GPS...'
                      : 'Punch Out Now (Geofenced)',
                  style: const TextStyle(fontSize: 15),
                ),
              )
            else
              FilledButton.icon(
                onPressed: _punchBusy
                    ? null
                    : () async {
                        setState(() => _punchBusy = true);
                        final res = await _attService.punchIn(
                          employee: widget.currentUser,
                          store: widget.store,
                          shift: myShift,
                        );
                        if (!mounted) return;
                        setState(() => _punchBusy = false);
                        _toast(res.message, isError: !res.success);
                      },
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: const Icon(Icons.login_rounded),
                label: Text(
                  _punchBusy
                      ? 'Verifying Store GPS...'
                      : 'Punch In Now (Geofenced)',
                  style: const TextStyle(fontSize: 15),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _timeBox(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F7F6),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(label,
              style: const TextStyle(fontSize: 10, color: Colors.black54)),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _buildDateAndSummaryHeader(
    List<EmployeeModel> staff,
    Map<String, AttendanceModel> recByUid,
    String dateKey,
  ) {
    int onFloor = 0;
    int completed = 0;
    int lateCount = 0;

    for (final emp in staff) {
      final rec = recByUid[emp.uid];
      if (rec != null) {
        if (rec.isClockedIn) onFloor++;
        if (rec.isCompleted) completed++;
        if (rec.lateMinutes > 0) lateCount++;
      }
    }
    final notIn = staff.length - onFloor - completed;

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: () => setState(() {
                    _selectedDate =
                        _selectedDate.subtract(const Duration(days: 1));
                  }),
                ),
                Expanded(
                  child: InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _selectedDate,
                        firstDate: DateTime(2025),
                        lastDate: DateTime.now().add(const Duration(days: 1)),
                      );
                      if (picked != null) {
                        setState(() => _selectedDate = picked);
                      }
                    },
                    child: Column(
                      children: [
                        Text(
                          _isToday ? 'Today\'s Floor ($dateKey)' : dateKey,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Text(
                          'Tap date to view past days',
                          style: TextStyle(fontSize: 11, color: Colors.black54),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: _isToday
                      ? null
                      : () => setState(() {
                            _selectedDate =
                                _selectedDate.add(const Duration(days: 1));
                          }),
                ),
              ],
            ),
            const Divider(height: 16),
            Row(
              children: [
                Expanded(
                    child: _statTile('On Floor', '$onFloor', Colors.teal)),
                Expanded(
                    child: _statTile('Completed', '$completed', Colors.indigo)),
                Expanded(
                    child: _statTile('Late', '$lateCount', Colors.orange)),
                Expanded(
                    child: _statTile('Not In', '$notIn', Colors.blueGrey)),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              onChanged: (v) => setState(() => _searchQuery = v.trim()),
              decoration: InputDecoration(
                hintText: 'Filter floor by staff name...',
                prefixIcon: const Icon(Icons.search_rounded, size: 18),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _filterChip('All (${staff.length})', 'all'),
                  const SizedBox(width: 6),
                  _filterChip('On Floor ($onFloor)', 'on_floor'),
                  const SizedBox(width: 6),
                  _filterChip('Punched Out ($completed)', 'completed'),
                  const SizedBox(width: 6),
                  _filterChip('Not In ($notIn)', 'not_in'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statTile(String label, String count, Color color) {
    return Column(
      children: [
        Text(
          count,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.black54)),
      ],
    );
  }

  Widget _filterChip(String label, String val) {
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: _statusFilter == val,
      onSelected: (_) => setState(() => _statusFilter = val),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildFloorList(
    List<EmployeeModel> staff,
    Map<String, AttendanceModel> recByUid,
    List<ShiftModel> shifts,
    String dateKey,
  ) {
    final filtered = staff.where((emp) {
      if (_searchQuery.isNotEmpty &&
          !emp.fullName.toLowerCase().contains(_searchQuery.toLowerCase())) {
        return false;
      }
      final rec = recByUid[emp.uid];
      switch (_statusFilter) {
        case 'on_floor':
          return rec?.isClockedIn == true;
        case 'completed':
          return rec?.isCompleted == true;
        case 'not_in':
          return rec == null || rec.punchInTime == null;
        default:
          return true;
      }
    }).toList();

    if (filtered.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(
          child: Text('No staff members match this filter.',
              style: TextStyle(color: Colors.black54)),
        ),
      );
    }

    return Column(
      children: [
        for (final emp in filtered)
          _buildStaffFloorRow(
            emp,
            recByUid[emp.uid],
            _resolveShift(emp, shifts),
            dateKey,
          ),
      ],
    );
  }

  Widget _buildStaffFloorRow(
    EmployeeModel emp,
    AttendanceModel? rec,
    ShiftModel shift,
    String dateKey,
  ) {
    final isWeeklyOff = emp.weeklyPaidOffDay == _selectedDate.weekday;
    String badgeText = isWeeklyOff ? 'WEEKLY OFF' : 'NOT IN';
    Color badgeColor = isWeeklyOff ? Colors.blueGrey : Colors.red.shade700;

    if (rec != null) {
      if (rec.isClockedIn) {
        badgeText = 'ON FLOOR';
        badgeColor = Colors.teal.shade700;
      } else if (rec.isCompleted) {
        badgeText = rec.status == 'half_day' ? 'HALF DAY' : 'PRESENT';
        badgeColor =
            rec.status == 'half_day' ? Colors.orange.shade800 : Colors.indigo;
      } else {
        badgeText = rec.status.toUpperCase();
        badgeColor = Colors.blueGrey;
      }
    }

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        title: Row(
          children: [
            Expanded(
              child: Text(
                emp.fullName,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                badgeText,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: badgeColor,
                ),
              ),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            rec != null && rec.punchInTime != null
                ? 'In: ${_fmtTime(rec.punchInTime)} • Out: ${_fmtTime(rec.punchOutTime)} • ${rec.workedHours.toStringAsFixed(1)}h${rec.lateMinutes > 0 ? " • Late ${rec.lateMinutes}m" : ""}${rec.overtimeMinutes > 0 ? " • OT ${rec.overtimeMinutes}m" : ""}'
                : '${shift.name} (${shift.formattedWindow})',
            style: const TextStyle(fontSize: 12),
          ),
        ),
        trailing: _canEditPunches
            ? IconButton(
                tooltip: 'Manual Punch / Status Override',
                icon: const Icon(Icons.edit_calendar_rounded, size: 20),
                onPressed: () =>
                    _openManualOverrideDialog(emp, rec, shift, dateKey),
              )
            : null,
      ),
    );
  }

  void _openManualOverrideDialog(
    EmployeeModel emp,
    AttendanceModel? existing,
    ShiftModel shift,
    String dateKey,
  ) {
    String status = existing?.status ?? 'present';
    TimeOfDay? inTime = existing?.punchInTime != null
        ? TimeOfDay.fromDateTime(existing!.punchInTime!)
        : TimeOfDay(hour: shift.startHour, minute: shift.startMinute);
    TimeOfDay? outTime = existing?.punchOutTime != null
        ? TimeOfDay.fromDateTime(existing!.punchOutTime!)
        : null;
    final remarksCtrl = TextEditingController(text: existing?.remarks ?? '');

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Manual Entry — ${emp.fullName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  value: status,
                  decoration: const InputDecoration(
                    labelText: 'Day Status',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'present', child: Text('Present')),
                    DropdownMenuItem(value: 'half_day', child: Text('Half Day')),
                    DropdownMenuItem(value: 'paid_off', child: Text('Paid Off')),
                    DropdownMenuItem(value: 'leave', child: Text('Approved Leave')),
                    DropdownMenuItem(value: 'absent', child: Text('Absent')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => status = v);
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime: inTime ??
                                const TimeOfDay(hour: 10, minute: 0),
                          );
                          if (picked != null) {
                            setDialogState(() => inTime = picked);
                          }
                        },
                        child: Text(
                          inTime == null
                              ? 'Set In'
                              : 'In: ${inTime!.format(ctx)}',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime: outTime ??
                                const TimeOfDay(hour: 21, minute: 0),
                          );
                          if (picked != null) {
                            setDialogState(() => outTime = picked);
                          }
                        },
                        child: Text(
                          outTime == null
                              ? 'Set Out'
                              : 'Out: ${outTime!.format(ctx)}',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: remarksCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Remarks (e.g. Phone dead / Forgot punch)',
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
                DateTime? inDt;
                DateTime? outDt;
                if ((status == 'present' || status == 'half_day') &&
                    inTime != null) {
                  inDt = DateTime(
                    _selectedDate.year,
                    _selectedDate.month,
                    _selectedDate.day,
                    inTime!.hour,
                    inTime!.minute,
                  );
                }
                if ((status == 'present' || status == 'half_day') &&
                    outTime != null) {
                  outDt = DateTime(
                    _selectedDate.year,
                    _selectedDate.month,
                    _selectedDate.day,
                    outTime!.hour,
                    outTime!.minute,
                  );
                }

                await _attService.saveManualAttendance(
                  store: widget.store,
                  targetEmployee: emp,
                  shift: shift,
                  dateKey: dateKey,
                  status: status,
                  punchIn: inDt,
                  punchOut: outDt,
                  remarks: remarksCtrl.text,
                );
                if (!ctx.mounted) return;
                Navigator.of(ctx).pop();
                _toast('Saved attendance for ${emp.fullName}');
              },
              child: const Text('Save Entry'),
            ),
          ],
        ),
      ),
    );
  }
}
