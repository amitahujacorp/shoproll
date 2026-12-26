import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../models/employee_model.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
import '../services/attendance_service.dart';
import '../services/auth_service.dart';
import '../services/store_service.dart';

class StaffScreen extends StatefulWidget {
  final EmployeeModel currentUser;
  final StoreModel store;

  const StaffScreen({
    super.key,
    required this.currentUser,
    required this.store,
  });

  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  static const Color _teal = Color(0xFF0B5E58);
  static const Color _navy = Color(0xFF1E3A5F);
  static const Color _surfaceBorder = Color(0xFFD6E2DF);

  final StoreService _storeService = StoreService();
  final AuthService _authService = AuthService();
  final ImagePicker _picker = ImagePicker();

  String _searchQuery = '';
  String _filterChip = 'all';

  bool get _isAdmin => widget.currentUser.role == 'admin';
  bool get _canManageStaff =>
      widget.currentUser.role == 'admin' || widget.currentUser.role == 'manager';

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

  String _formatDate(DateTime dt) {
    return AttendanceService.formatDateKey(dt);
  }

  double _computeAutoOtRate({
    required double monthlySalary,
    required ShiftModel? shift,
  }) {
    if (monthlySalary <= 0) return 0.0;
    final divisor =
        widget.store.payrollDivisorMode == 'working_days' ? 26.0 : 30.0;
    double shiftHours = 11.0;
    if (shift != null) {
      final startMins = shift.startHour * 60 + shift.startMinute;
      int endMins = shift.endHour * 60 + shift.endMinute;
      if (endMins <= startMins) endMins += 24 * 60;
      final diffHours = (endMins - startMins) / 60.0;
      if (diffHours > 0) shiftHours = diffHours;
    }
    final raw = monthlySalary / divisor / shiftHours;
    return double.parse(raw.toStringAsFixed(1));
  }

  int _resolveGraceForDisplay(EmployeeModel emp) {
    if (emp.monthlyGraceMinutes <= 0) {
      return widget.store.defaultMonthlyGraceMinutes;
    }
    return emp.monthlyGraceMinutes;
  }

  Future<void> _captureOrPickPhoto(EmployeeModel emp) async {
    if (!_canManageStaff && emp.uid != widget.currentUser.uid) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded),
              title: const Text('Take Photo with Camera'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Choose from Gallery / Files'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
            if (emp.photoBase64 != null && emp.photoBase64!.isNotEmpty)
              ListTile(
                leading:
                    const Icon(Icons.delete_outline_rounded, color: Colors.red),
                title: const Text('Remove Photo',
                    style: TextStyle(color: Colors.red)),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await _storeService.updateEmployeePhoto(emp.uid, null);
                  _toast('Removed photo for ${emp.fullName}');
                },
              ),
            ListTile(
              leading: const Icon(Icons.close_rounded),
              title: const Text('Cancel'),
              onTap: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      ),
    );

    if (source == null) return;

    try {
      final picked = await _picker.pickImage(
        source: source,
        preferredCameraDevice: CameraDevice.rear,
        maxWidth: 220,
        maxHeight: 220,
        imageQuality: 65,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      if (bytes.length > 250000) {
        _toast('Image too large after compression. Try a smaller photo.',
            isError: true);
        return;
      }

      final b64 = base64Encode(bytes);
      await _storeService.updateEmployeePhoto(emp.uid, b64);
      _toast('Updated photo for ${emp.fullName}!');
    } catch (e) {
      _toast('Could not capture photo: $e', isError: true);
    }
  }

  Widget _buildAvatar(EmployeeModel emp, Color roleColor) {
    Uint8List? bytes;
    if (emp.photoBase64 != null && emp.photoBase64!.isNotEmpty) {
      try {
        bytes = base64Decode(emp.photoBase64!);
      } catch (_) {
        bytes = null;
      }
    }

    return InkWell(
      onTap: () => _captureOrPickPhoto(emp),
      borderRadius: BorderRadius.circular(28),
      child: Stack(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: roleColor.withValues(alpha: 0.14),
            backgroundImage: bytes != null ? MemoryImage(bytes) : null,
            child: bytes == null
                ? Text(
                    emp.fullName.isNotEmpty
                        ? emp.fullName[0].toUpperCase()
                        : 'S',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: roleColor,
                    ),
                  )
                : null,
          ),
          if (_canManageStaff || emp.uid == widget.currentUser.uid)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: _teal,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: const Icon(
                  Icons.camera_alt_rounded,
                  size: 10,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<EmployeeModel> _applyFilters(List<EmployeeModel> all) {
    return all.where((e) {
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchName = e.fullName.toLowerCase().contains(q);
        final matchUser = e.username.toLowerCase().contains(q);
        final matchMobile = e.mobileNumber.contains(q);
        if (!matchName && !matchUser && !matchMobile) return false;
      }

      switch (_filterChip) {
        case 'pending_device':
          return e.pendingDeviceId != null && e.pendingDeviceId!.isNotEmpty;
        case 'managers':
          return e.role == 'admin' || e.role == 'manager';
        case 'inactive':
          return e.status != 'active';
        case 'active':
          return e.status == 'active';
        default:
          return true;
      }
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ShiftModel>>(
      stream: _storeService.streamShifts(widget.store.storeId),
      builder: (context, shiftSnap) {
        final shifts = shiftSnap.data ?? const <ShiftModel>[];
        final shiftMap = <String, ShiftModel>{
          for (final s in shifts) s.shiftId: s,
        };

        return StreamBuilder<List<EmployeeModel>>(
          stream: _storeService.streamEmployees(widget.store.storeId),
          builder: (context, empSnap) {
            if (empSnap.connectionState == ConnectionState.waiting &&
                !empSnap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final allStaff = empSnap.data ?? const <EmployeeModel>[];
            final nameCounts = <String, int>{};
            for (final e in allStaff) {
              final key = e.fullName.trim().toLowerCase();
              nameCounts[key] = (nameCounts[key] ?? 0) + 1;
            }

            final pendingDevices = allStaff
                .where((e) =>
                    e.pendingDeviceId != null && e.pendingDeviceId!.isNotEmpty)
                .toList();
            final activeCount =
                allStaff.where((e) => e.status == 'active').length;
            final filtered = _applyFilters(allStaff);

            return Scaffold(
              backgroundColor: Colors.transparent,
              floatingActionButton: _canManageStaff
                  ? FloatingActionButton.extended(
                      backgroundColor: _teal,
                      foregroundColor: Colors.white,
                      onPressed: () => _openAddStaffSheet(shifts),
                      icon: const Icon(Icons.person_add_alt_1_rounded),
                      label: const Text('Add Staff'),
                    )
                  : null,
              body: Column(
                children: [
                  _buildSearchAndFilterBar(
                    allStaff.length,
                    activeCount,
                    pendingDevices.length,
                  ),
                  if (pendingDevices.isNotEmpty && _canManageStaff)
                    _buildPendingDevicesBanner(pendingDevices),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Text(
                              allStaff.isEmpty
                                  ? 'No staff members yet. Tap "Add Staff" to onboard your team.'
                                  : 'No staff match your current filter.',
                              style: const TextStyle(color: Colors.black54),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
                            itemCount: filtered.length,
                            itemBuilder: (context, idx) {
                              final emp = filtered[idx];
                              final shift = shiftMap[emp.shiftId];
                              final hasDuplicateName = (nameCounts[
                                          emp.fullName.trim().toLowerCase()] ??
                                      0) >
                                  1;
                              return _buildEmployeeCard(
                                emp,
                                shift,
                                shifts,
                                hasDuplicateName: hasDuplicateName,
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSearchAndFilterBar(
    int totalCount,
    int activeCount,
    int pendingCount,
  ) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 4),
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
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Team & Shift Roster',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Monthly Fixed Salary • Device Binding',
                        style: TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '$activeCount / $totalCount Active',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              children: [
                TextField(
                  onChanged: (val) => setState(() => _searchQuery = val.trim()),
                  decoration: InputDecoration(
                    hintText:
                        'Search $totalCount team members by name, username, or phone...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0xFFF6FAF9),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _surfaceBorder),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _surfaceBorder),
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _chip('All ($totalCount)', 'all'),
                      const SizedBox(width: 6),
                      _chip(
                        pendingCount > 0
                            ? 'Pending Phone ($pendingCount)'
                            : 'Pending Phone',
                        'pending_device',
                      ),
                      const SizedBox(width: 6),
                      _chip('Active', 'active'),
                      const SizedBox(width: 6),
                      _chip('Admin & Managers', 'managers'),
                      const SizedBox(width: 6),
                      _chip('On Hold / Relieved', 'inactive'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, String value) {
    final selected = _filterChip == value;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12)),
      selected: selected,
      selectedColor: const Color(0xFFD6ECE8),
      onSelected: (_) => setState(() => _filterChip = value),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildPendingDevicesBanner(List<EmployeeModel> pending) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 2),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        border: Border.all(color: Colors.orange.shade300),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.phonelink_ring_rounded,
                  color: Colors.orange.shade800, size: 20),
              const SizedBox(width: 8),
              Text(
                '${pending.length} Phone(s) Waiting for Approval',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.orange.shade900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final emp in pending)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${emp.fullName} (@${emp.username}) — ${emp.pendingDeviceLabel ?? "New Phone"}',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      await _storeService.rejectPendingDevice(emp.uid);
                      _toast('Rejected device request for ${emp.fullName}');
                    },
                    child:
                        const Text('Reject', style: TextStyle(color: Colors.red)),
                  ),
                  FilledButton(
                    onPressed: () async {
                      await _storeService.approvePendingDevice(emp);
                      _toast('Approved & bound phone for ${emp.fullName}');
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: _teal,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    child: const Text('Approve'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmployeeCard(
    EmployeeModel emp,
    ShiftModel? shift,
    List<ShiftModel> allShifts, {
    bool hasDuplicateName = false,
  }) {
    final hasBoundDevice =
        emp.boundDeviceId != null && emp.boundDeviceId!.isNotEmpty;
    final hasPendingDevice =
        emp.pendingDeviceId != null && emp.pendingDeviceId!.isNotEmpty;

    Color roleColor = _teal;
    if (emp.role == 'admin') roleColor = _navy;
    if (emp.role == 'manager') roleColor = const Color(0xFF6D28D9);

    String statusLabel = emp.status.toUpperCase();
    Color accentColor = roleColor;
    if (emp.status == 'separated') {
      statusLabel = 'RELIEVED';
      accentColor = const Color(0xFFB91C1C);
    } else if (emp.status == 'long_leave' || emp.status == 'on_hold') {
      statusLabel = 'ON HOLD';
      accentColor = const Color(0xFFB45309);
    }

    final autoOt = _computeAutoOtRate(
      monthlySalary: emp.monthlyBaseSalary,
      shift: shift,
    );
    final graceDisplay = _resolveGraceForDisplay(emp);
    final isCustomGrace = emp.monthlyGraceMinutes > 0;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border(
          left: BorderSide(color: accentColor, width: 4),
          top: const BorderSide(color: _surfaceBorder),
          right: const BorderSide(color: _surfaceBorder),
          bottom: const BorderSide(color: _surfaceBorder),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _buildAvatar(emp, roleColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            emp.fullName,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          _badge(emp.role.toUpperCase(), roleColor),
                          if (hasDuplicateName)
                            _badge('SAME NAME • @${emp.username}', _navy),
                          if (emp.isTestAccount)
                            _badge('TEST', const Color(0xFFB45309)),
                          if (emp.status != 'active')
                            _badge(statusLabel, const Color(0xFFB91C1C)),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Username: @${emp.username} • ${emp.mobileNumber.isEmpty ? "No phone #" : emp.mobileNumber}',
                        style: const TextStyle(
                            fontSize: 12, color: Colors.black87),
                      ),
                    ],
                  ),
                ),
                if (_canManageStaff)
                  PopupMenuButton<String>(
                    onSelected: (action) {
                      if (action == 'photo') {
                        _captureOrPickPhoto(emp);
                      } else if (action == 'edit') {
                        _openEditStaffSheet(emp, allShifts);
                      } else if (action == 'reset_pin') {
                        _openResetPinDialog(emp);
                      } else if (action == 'revision') {
                        _openSalaryRevisionDialog(emp, shift);
                      } else if (action == 'unbind') {
                        _confirmUnbindDevice(emp);
                      } else if (action == 'delete_test') {
                        _confirmDeleteTestUser(emp);
                      }
                    },
                    itemBuilder: (ctx) => [
                      const PopupMenuItem(
                        value: 'photo',
                        child: ListTile(
                          leading: Icon(Icons.camera_alt_outlined),
                          title: Text('Capture / Update Photo'),
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'edit',
                        child: ListTile(
                          leading: Icon(Icons.edit_outlined),
                          title: Text('Edit Profile, Shift & Status'),
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      if (_isAdmin)
                        const PopupMenuItem(
                          value: 'reset_pin',
                          child: ListTile(
                            leading: Icon(Icons.password_rounded, color: _navy),
                            title: Text('Reset Login PIN'),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      if (_isAdmin)
                        const PopupMenuItem(
                          value: 'revision',
                          child: ListTile(
                            leading: Icon(Icons.trending_up_rounded),
                            title: Text('Add Salary Increment'),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      if (hasBoundDevice)
                        const PopupMenuItem(
                          value: 'unbind',
                          child: ListTile(
                            leading: Icon(Icons.phonelink_erase_rounded,
                                color: Colors.orange),
                            title: Text('Unbind Phone'),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      if (_isAdmin && emp.isTestAccount && emp.role != 'admin')
                        const PopupMenuItem(
                          value: 'delete_test',
                          child: ListTile(
                            leading: Icon(Icons.delete_forever_rounded,
                                color: Colors.red),
                            title: Text(
                              'Delete Test User & Data',
                              style: TextStyle(color: Colors.red),
                            ),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
            const Divider(height: 18),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                _infoPill(
                  Icons.schedule_rounded,
                  shift != null ? shift.name : 'Regular Shift',
                ),
                if (emp.joinDate.isNotEmpty)
                  _infoPill(
                    Icons.event_available_rounded,
                    'Joined: ${AttendanceService.formatDateKeyWithDay(emp.joinDate)}',
                  ),
                if (emp.status == 'separated' &&
                    emp.lastWorkingDate != null &&
                    emp.lastWorkingDate!.isNotEmpty)
                  _infoPill(
                    Icons.exit_to_app_rounded,
                    'Relieved: ${AttendanceService.formatDateKeyWithDay(emp.lastWorkingDate!)}',
                    color: const Color(0xFFB91C1C),
                  ),
                if (emp.status == 'long_leave' || emp.status == 'on_hold')
                  _infoPill(
                    Icons.pause_circle_outline_rounded,
                    'Open-Ended Hold (No fixed return date)',
                    color: const Color(0xFFB45309),
                  ),
                if (emp.dateOfBirth != null && emp.dateOfBirth!.isNotEmpty)
                  _infoPill(Icons.cake_outlined, 'DOB: ${emp.dateOfBirth}'),
                if (_isAdmin)
                  _infoPill(
                    Icons.payments_outlined,
                    '₹${emp.monthlyBaseSalary.toStringAsFixed(0)}/mo • OT ₹${autoOt.toStringAsFixed(1)}/hr',
                  ),
                if (_isAdmin)
                  _infoPill(
                    Icons.timer_outlined,
                    isCustomGrace
                        ? 'Grace: ${graceDisplay}m (Custom)'
                        : 'Grace: ${graceDisplay}m (Store Default)',
                  ),
                _infoPill(
                  hasBoundDevice
                      ? Icons.smartphone_rounded
                      : (hasPendingDevice
                          ? Icons.hourglass_top_rounded
                          : Icons.phone_disabled_outlined),
                  emp.role == 'admin'
                      ? 'Admin (Multi-Device)'
                      : (hasBoundDevice
                          ? 'Bound: ${emp.boundDeviceLabel ?? "Phone"}'
                          : (hasPendingDevice
                              ? 'Pending Approval'
                              : 'Not Bound Yet')),
                  color: hasBoundDevice || emp.role == 'admin'
                      ? const Color(0xFF15803D)
                      : (hasPendingDevice
                          ? const Color(0xFFB45309)
                          : Colors.black54),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  Widget _infoPill(IconData icon, String text, {Color color = Colors.black87}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(fontSize: 12, color: color)),
      ],
    );
  }

  Widget _graceOverrideField({
    required TextEditingController graceCtrl,
    required bool isCustomGrace,
    required VoidCallback onToggleOverride,
  }) {
    final storeDefault = widget.store.defaultMonthlyGraceMinutes;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: TextField(
            controller: graceCtrl,
            enabled: isCustomGrace,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: isCustomGrace
                  ? 'Monthly Grace (Custom mins)'
                  : 'Monthly Grace (Store: ${storeDefault}m)',
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: () {
            onToggleOverride();
            graceCtrl.text = storeDefault.toString();
          },
          icon: Icon(
            isCustomGrace ? Icons.sync_rounded : Icons.tune_rounded,
            size: 16,
          ),
          label: Text(isCustomGrace ? 'Use Store' : 'Override'),
        ),
      ],
    );
  }

  void _openResetPinDialog(EmployeeModel emp) {
    final pinCtrl = TextEditingController();
    bool alsoUnbind = false;
    bool saving = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              Expanded(child: Text('Reset PIN — ${emp.fullName}')),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Set a new 4–6 digit login PIN for @${emp.username}.',
                style: const TextStyle(fontSize: 13, color: Colors.black54),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pinCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration: const InputDecoration(
                  labelText: 'New 4–6 Digit PIN *',
                  border: OutlineInputBorder(),
                ),
              ),
              if (emp.role != 'admin') ...[
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: alsoUnbind,
                  title: const Text(
                    'Also unbind old phone (if signing in on a new phone)',
                    style: TextStyle(fontSize: 12),
                  ),
                  onChanged: (v) =>
                      setDialogState(() => alsoUnbind = v ?? false),
                ),
              ],
            ],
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
                      setDialogState(() => saving = true);
                      final err = await _authService.resetStaffPin(
                        emp: emp,
                        newPin: pinCtrl.text,
                        alsoUnbindDevice: alsoUnbind,
                      );
                      if (!ctx.mounted) return;
                      setDialogState(() => saving = false);
                      if (err != null) {
                        _toast(err, isError: true);
                      } else {
                        Navigator.of(ctx).pop();
                        _toast('PIN reset for ${emp.fullName}!');
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Save New PIN'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmUnbindDevice(EmployeeModel emp) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unbind Staff Phone?'),
        content: Text(
          'This will unlink ${emp.fullName}\'s current phone so they can sign in from a new phone and request approval.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Unbind Phone'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _storeService.unbindDevice(emp.uid);
      _toast('Phone unbound for ${emp.fullName}');
    }
  }

  Future<void> _confirmDeleteTestUser(EmployeeModel emp) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete Test User ${emp.fullName}?'),
        content: const Text(
          'This permanently deletes this test profile along with all their test attendance records and advances/bonuses.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete Test User'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _storeService.deleteTestEmployee(emp);
      _toast('Deleted test user ${emp.fullName}');
    }
  }

  void _openAddStaffSheet(List<ShiftModel> shifts) {
    final nameCtrl = TextEditingController();
    final userCtrl = TextEditingController();
    final mobileCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    final salaryCtrl = TextEditingController(text: '12000');

    final defaultShift = shifts.isNotEmpty ? shifts.first : null;
    final initialAutoOt = _computeAutoOtRate(
      monthlySalary: 12000,
      shift: defaultShift,
    );
    final otCtrl =
        TextEditingController(text: initialAutoOt.toStringAsFixed(1));
    final graceCtrl = TextEditingController(
      text: widget.store.defaultMonthlyGraceMinutes.toString(),
    );
    final openingAdvCtrl = TextEditingController(text: '0');

    String role = 'employee';
    String shiftId = defaultShift?.shiftId ?? 'default';
    int weeklyOff = widget.store.defaultWeeklyPaidOffDay;
    DateTime joinDateObj = DateTime.now();
    DateTime? dobObj;
    bool isTestUser = false;
    bool isCustomGrace = false;
    bool saving = false;

    void recalcAutoOt() {
      final sal = double.tryParse(salaryCtrl.text) ?? 0.0;
      ShiftModel? matchedShift;
      for (final s in shifts) {
        if (s.shiftId == shiftId) matchedShift = s;
      }
      final rate = _computeAutoOtRate(
        monthlySalary: sal,
        shift: matchedShift ?? defaultShift,
      );
      otCtrl.text = rate.toStringAsFixed(1);
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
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
                          'Add New Staff Member',
                          style: TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Full Name *',
                      helperText:
                          'Exact duplicate Full Names are allowed; each staff uses a unique Login Username.',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: userCtrl,
                          textCapitalization: TextCapitalization.none,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Login Username *',
                            hintText: 'e.g. rahul1',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: pinCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(6),
                          ],
                          decoration: const InputDecoration(
                            labelText: '4–6 Digit PIN *',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: mobileCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Mobile Number',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: joinDateObj,
                              firstDate: DateTime(2015),
                              lastDate:
                                  DateTime.now().add(const Duration(days: 60)),
                            );
                            if (picked != null) {
                              setModalState(() => joinDateObj = picked);
                            }
                          },
                          icon: const Icon(Icons.event_available_rounded,
                              size: 17),
                          label: Text(
                              'Joined: ${AttendanceService.formatDateWithDay(joinDateObj)}'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: dobObj ?? DateTime(1998, 1, 1),
                              firstDate: DateTime(1955),
                              lastDate: DateTime.now(),
                            );
                            if (picked != null) {
                              setModalState(() => dobObj = picked);
                            }
                          },
                          icon: const Icon(Icons.cake_outlined, size: 17),
                          label: Text(
                            dobObj == null
                                ? 'DOB (Optional)'
                                : 'DOB: ${_formatDate(dobObj!)}',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: role,
                          decoration: const InputDecoration(
                            labelText: 'Role',
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: 'employee',
                              child: Text('Staff'),
                            ),
                            if (_isAdmin)
                              const DropdownMenuItem(
                                value: 'manager',
                                child: Text('Manager'),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) setModalState(() => role = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          value: weeklyOff,
                          decoration: const InputDecoration(
                            labelText: 'Weekly Paid Off',
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(value: 7, child: Text('Sunday')),
                            DropdownMenuItem(value: 1, child: Text('Monday')),
                            DropdownMenuItem(value: 2, child: Text('Tuesday')),
                            DropdownMenuItem(value: 3, child: Text('Wednesday')),
                            DropdownMenuItem(value: 4, child: Text('Thursday')),
                            DropdownMenuItem(value: 5, child: Text('Friday')),
                            DropdownMenuItem(value: 6, child: Text('Saturday')),
                            DropdownMenuItem(value: 0, child: Text('None')),
                          ],
                          onChanged: (v) {
                            if (v != null) setModalState(() => weeklyOff = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  if (shifts.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: shiftId,
                      decoration: const InputDecoration(
                        labelText: 'Assigned Shift',
                        border: OutlineInputBorder(),
                      ),
                      items: shifts
                          .map((s) => DropdownMenuItem(
                                value: s.shiftId,
                                child: Text('${s.name} (${s.formattedWindow})'),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setModalState(() {
                            shiftId = v;
                            recalcAutoOt();
                          });
                        }
                      },
                    ),
                  ],
                  if (_isAdmin) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: salaryCtrl,
                            keyboardType: TextInputType.number,
                            onChanged: (_) =>
                                setModalState(() => recalcAutoOt()),
                            decoration: const InputDecoration(
                              labelText: 'Monthly Base (₹)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: otCtrl,
                            enabled: false,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Auto OT (₹/hr)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _graceOverrideField(
                      graceCtrl: graceCtrl,
                      isCustomGrace: isCustomGrace,
                      onToggleOverride: () =>
                          setModalState(() => isCustomGrace = !isCustomGrace),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: openingAdvCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Opening Advance (₹)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Test Account'),
                    subtitle: const Text(
                      'Flag as test user (excluded from real payroll & deletable anytime)',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: isTestUser,
                    onChanged: (v) => setModalState(() => isTestUser = v),
                  ),
                  const SizedBox(height: 12),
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
                          style: FilledButton.styleFrom(backgroundColor: _teal),
                          onPressed: saving
                              ? null
                              : () async {
                                  if (nameCtrl.text.trim().isEmpty ||
                                      userCtrl.text.trim().isEmpty ||
                                      pinCtrl.text.trim().length < 4) {
                                    _toast(
                                        'Enter Full Name, Username, and 4–6 digit PIN.',
                                        isError: true);
                                    return;
                                  }
                                  setModalState(() => saving = true);

                                  final salary =
                                      double.tryParse(salaryCtrl.text) ?? 0.0;
                                  ShiftModel? matchedShift;
                                  for (final s in shifts) {
                                    if (s.shiftId == shiftId) matchedShift = s;
                                  }
                                  final autoOt = _computeAutoOtRate(
                                    monthlySalary: salary,
                                    shift: matchedShift ?? defaultShift,
                                  );
                                  final graceVal = isCustomGrace
                                      ? (int.tryParse(graceCtrl.text) ??
                                          widget.store
                                              .defaultMonthlyGraceMinutes)
                                      : 0;

                                  final newEmp = EmployeeModel(
                                    uid: '',
                                    storeId: widget.store.storeId,
                                    storeCode: widget.store.storeCode,
                                    fullName: nameCtrl.text.trim(),
                                    username:
                                        userCtrl.text.trim().toLowerCase(),
                                    mobileNumber: mobileCtrl.text.trim(),
                                    dateOfBirth: dobObj != null
                                        ? _formatDate(dobObj!)
                                        : null,
                                    role: role,
                                    isTestAccount: isTestUser,
                                    shiftId: shiftId,
                                    joinDate: _formatDate(joinDateObj),
                                    weeklyPaidOffDay: weeklyOff,
                                    monthlyBaseSalary: salary,
                                    payrollTypeOverride: 'monthly',
                                    otHourlyRate: autoOt,
                                    otRateMode: 'auto',
                                    monthlyGraceMinutes: graceVal,
                                  );

                                  final err =
                                      await _authService.createStaffAccount(
                                    newEmployee: newEmp,
                                    pin: pinCtrl.text.trim(),
                                    openingAdvanceAmount: double.tryParse(
                                            openingAdvCtrl.text) ??
                                        0.0,
                                  );

                                  if (!ctx.mounted) return;
                                  setModalState(() => saving = false);

                                  if (err != null) {
                                    _toast(err, isError: true);
                                  } else {
                                    Navigator.of(ctx).pop();
                                    _toast('${newEmp.fullName} added to team!');
                                  }
                                },
                          icon: const Icon(Icons.check_rounded),
                          label: Text(
                              saving ? 'Creating...' : 'Create Staff Account'),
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

  void _openEditStaffSheet(EmployeeModel emp, List<ShiftModel> shifts) {
    final nameCtrl = TextEditingController(text: emp.fullName);
    final mobileCtrl = TextEditingController(text: emp.mobileNumber);
    final salaryCtrl = TextEditingController(
      text: emp.monthlyBaseSalary.toStringAsFixed(0),
    );
    final initialGrace = emp.monthlyGraceMinutes > 0
        ? emp.monthlyGraceMinutes
        : widget.store.defaultMonthlyGraceMinutes;
    final graceCtrl = TextEditingController(text: initialGrace.toString());

    String role = emp.role;
    String status = emp.status == 'long_leave' ? 'on_hold' : emp.status;
    int weeklyOff = emp.weeklyPaidOffDay;
    bool isTestUser = emp.isTestAccount;
    bool isCustomGrace = emp.monthlyGraceMinutes > 0;
    DateTime joinDateObj = DateTime.tryParse(emp.joinDate) ?? DateTime.now();
    DateTime? dobObj =
        emp.dateOfBirth != null ? DateTime.tryParse(emp.dateOfBirth!) : null;
    DateTime lastWorkDateObj = emp.lastWorkingDate != null
        ? (DateTime.tryParse(emp.lastWorkingDate!) ?? DateTime.now())
        : DateTime.now();

    String shiftId = shifts.any((s) => s.shiftId == emp.shiftId)
        ? emp.shiftId
        : (shifts.isNotEmpty ? shifts.first.shiftId : 'default');
    bool saving = false;

    double currentAutoOt() {
      final sal = double.tryParse(salaryCtrl.text) ?? 0.0;
      ShiftModel? matchedShift;
      for (final s in shifts) {
        if (s.shiftId == shiftId) matchedShift = s;
      }
      return _computeAutoOtRate(monthlySalary: sal, shift: matchedShift);
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final autoOt = currentAutoOt();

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
                      Expanded(
                        child: Text(
                          'Edit ${emp.fullName}',
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE6F4F1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.alternate_email_rounded,
                            size: 16, color: _teal),
                        const SizedBox(width: 6),
                        Text(
                          'Login Username: ${emp.username}  (Store: ${emp.storeCode})',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _teal,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Full Name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: mobileCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Mobile Number',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: joinDateObj,
                              firstDate: DateTime(2015),
                              lastDate:
                                  DateTime.now().add(const Duration(days: 60)),
                            );
                            if (picked != null) {
                              setModalState(() => joinDateObj = picked);
                            }
                          },
                          icon: const Icon(Icons.event_available_rounded,
                              size: 17),
                          label: Text(
                              'Joined: ${AttendanceService.formatDateWithDay(joinDateObj)}'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: dobObj ?? DateTime(1998, 1, 1),
                              firstDate: DateTime(1955),
                              lastDate: DateTime.now(),
                            );
                            if (picked != null) {
                              setModalState(() => dobObj = picked);
                            }
                          },
                          icon: const Icon(Icons.cake_outlined, size: 17),
                          label: Text(
                            dobObj == null
                                ? 'DOB (Optional)'
                                : 'DOB: ${_formatDate(dobObj!)}',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (_isAdmin && emp.uid != widget.currentUser.uid)
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: role,
                            decoration: const InputDecoration(
                              labelText: 'Role',
                              border: OutlineInputBorder(),
                            ),
                            items: const [
                              DropdownMenuItem(
                                  value: 'employee', child: Text('Staff')),
                              DropdownMenuItem(
                                  value: 'manager', child: Text('Manager')),
                            ],
                            onChanged: (v) {
                              if (v != null) setModalState(() => role = v);
                            },
                          ),
                        ),
                      if (_isAdmin && emp.uid != widget.currentUser.uid)
                        const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: status,
                          decoration: const InputDecoration(
                            labelText: 'Employment Status',
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(
                                value: 'active', child: Text('Active')),
                            DropdownMenuItem(
                                value: 'on_hold',
                                child: Text('On Hold (Open-Ended)')),
                            DropdownMenuItem(
                                value: 'separated',
                                child: Text('Relieved / Absconded')),
                          ],
                          onChanged: (v) {
                            if (v != null) setModalState(() => status = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  if (status == 'on_hold')
                    const Padding(
                      padding: EdgeInsets.only(top: 6),
                      child: Text(
                        'On Hold stops daily floor rows and paid-leave accruals without requiring a return date. Switch to Relieved / Absconded if they never return.',
                        style: TextStyle(fontSize: 11, color: Colors.black54),
                      ),
                    ),
                  if (status == 'separated') ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: lastWorkDateObj,
                          firstDate: DateTime(2020),
                          lastDate:
                              DateTime.now().add(const Duration(days: 60)),
                        );
                        if (picked != null) {
                          setModalState(() => lastWorkDateObj = picked);
                        }
                      },
                      icon: const Icon(Icons.exit_to_app_rounded,
                          size: 17, color: Colors.red),
                      label: Text(
                          'Last Working / Relieving Date: ${AttendanceService.formatDateWithDay(lastWorkDateObj)}'),
                    ),
                  ],
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    value: weeklyOff,
                    decoration: const InputDecoration(
                      labelText: 'Weekly Paid Off',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 7, child: Text('Sunday')),
                      DropdownMenuItem(value: 1, child: Text('Monday')),
                      DropdownMenuItem(value: 2, child: Text('Tuesday')),
                      DropdownMenuItem(value: 3, child: Text('Wednesday')),
                      DropdownMenuItem(value: 4, child: Text('Thursday')),
                      DropdownMenuItem(value: 5, child: Text('Friday')),
                      DropdownMenuItem(value: 6, child: Text('Saturday')),
                      DropdownMenuItem(value: 0, child: Text('None')),
                    ],
                    onChanged: (v) {
                      if (v != null) setModalState(() => weeklyOff = v);
                    },
                  ),
                  if (shifts.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: shiftId,
                      decoration: const InputDecoration(
                        labelText: 'Assigned Shift',
                        border: OutlineInputBorder(),
                      ),
                      items: shifts
                          .map((s) => DropdownMenuItem(
                                value: s.shiftId,
                                child: Text('${s.name} (${s.formattedWindow})'),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setModalState(() => shiftId = v);
                        }
                      },
                    ),
                  ],
                  if (_isAdmin) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: salaryCtrl,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setModalState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Monthly Base (₹)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Auto OT (₹/hr)',
                              border: OutlineInputBorder(),
                            ),
                            child: Text(
                              '₹${autoOt.toStringAsFixed(1)}/hr',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: _teal,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _graceOverrideField(
                      graceCtrl: graceCtrl,
                      isCustomGrace: isCustomGrace,
                      onToggleOverride: () =>
                          setModalState(() => isCustomGrace = !isCustomGrace),
                    ),
                  ],
                  if (_isAdmin && emp.uid != widget.currentUser.uid)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Test Account'),
                      subtitle: const Text(
                        'Flag as test user (excluded from real payroll & deletable)',
                        style: TextStyle(fontSize: 12),
                      ),
                      value: isTestUser,
                      onChanged: (v) => setModalState(() => isTestUser = v),
                    ),
                  const SizedBox(height: 12),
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
                        child: FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: _teal),
                          onPressed: saving
                              ? null
                              : () async {
                                  setModalState(() => saving = true);
                                  final salary =
                                      double.tryParse(salaryCtrl.text) ??
                                          emp.monthlyBaseSalary;
                                  final nextAutoOt = currentAutoOt();
                                  final graceVal = isCustomGrace
                                      ? (int.tryParse(graceCtrl.text) ??
                                          widget.store
                                              .defaultMonthlyGraceMinutes)
                                      : 0;

                                  final updated = EmployeeModel(
                                    uid: emp.uid,
                                    storeId: emp.storeId,
                                    storeCode: emp.storeCode,
                                    fullName: nameCtrl.text.trim().isEmpty
                                        ? emp.fullName
                                        : nameCtrl.text.trim(),
                                    username: emp.username,
                                    mobileNumber: mobileCtrl.text.trim(),
                                    dateOfBirth: dobObj != null
                                        ? _formatDate(dobObj!)
                                        : null,
                                    photoBase64: emp.photoBase64,
                                    role: role,
                                    isTestAccount: isTestUser,
                                    shiftId: shiftId,
                                    joinDate: _formatDate(joinDateObj),
                                    weeklyPaidOffDay: weeklyOff,
                                    monthlyBaseSalary: salary,
                                    payrollTypeOverride: 'monthly',
                                    payrollDivisorOverride:
                                        emp.payrollDivisorOverride,
                                    otHourlyRate: nextAutoOt,
                                    otRateMode: 'auto',
                                    extraPayDayMultiplier:
                                        emp.extraPayDayMultiplier,
                                    monthlyGraceMinutes: graceVal,
                                    punchMode: emp.punchMode,
                                    boundDeviceId: emp.boundDeviceId,
                                    boundDeviceLabel: emp.boundDeviceLabel,
                                    pendingDeviceId: emp.pendingDeviceId,
                                    pendingDeviceLabel: emp.pendingDeviceLabel,
                                    status: status,
                                    leaveStartDate: null,
                                    leaveEndDate: null,
                                    lastWorkingDate: status == 'separated'
                                        ? _formatDate(lastWorkDateObj)
                                        : null,
                                    compOffBalance: emp.compOffBalance,
                                    customAuthSecret: emp.customAuthSecret,
                                    salaryHistory: emp.salaryHistory,
                                  );
                                  await _storeService
                                      .updateEmployeeProfile(updated);
                                  if (!ctx.mounted) return;
                                  Navigator.of(ctx).pop();
                                  _toast(
                                      'Saved changes for ${updated.fullName}');
                                },
                          child: Text(saving ? 'Saving...' : 'Save Changes'),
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

  void _openSalaryRevisionDialog(EmployeeModel emp, ShiftModel? shift) {
    final salaryCtrl =
        TextEditingController(text: emp.monthlyBaseSalary.toStringAsFixed(0));
    final dateCtrl = TextEditingController(text: _formatDate(DateTime.now()));
    final remarksCtrl = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final sal = double.tryParse(salaryCtrl.text) ?? emp.monthlyBaseSalary;
          final autoOt = _computeAutoOtRate(monthlySalary: sal, shift: shift);

          return AlertDialog(
            title: Text('Salary Increment — ${emp.fullName}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: dateCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Effective Date (YYYY-MM-DD)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: salaryCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'New Monthly Base Salary (₹)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Auto OT Hourly Rate (₹/hr)',
                      border: OutlineInputBorder(),
                    ),
                    child: Text(
                      '₹${autoOt.toStringAsFixed(1)}/hr',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _teal,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: remarksCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Remarks (e.g. Annual Appraisal)',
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
                  final rev = SalaryRevision(
                    effectiveDate: dateCtrl.text.trim(),
                    monthlyBaseSalary: sal,
                    otHourlyRate: autoOt,
                    remarks: remarksCtrl.text.trim(),
                  );
                  await _storeService.addSalaryRevision(emp: emp, revision: rev);
                  if (!ctx.mounted) return;
                  Navigator.of(ctx).pop();
                  _toast('Salary revision recorded for ${emp.fullName}');
                },
                child: const Text('Save Increment'),
              ),
            ],
          );
        },
      ),
    );
  }
}
