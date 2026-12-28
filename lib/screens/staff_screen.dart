import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/employee_model.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
import '../services/attendance_service.dart';
import '../services/auth_service.dart';
import '../services/locale_service.dart';
import '../services/store_service.dart';
import '../widgets/staff_form_sheets.dart';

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

  String _tr(String en, String hi) => appLocaleController.tr(en, hi);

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

  String _fmtPrettyDate(String key) =>
      AttendanceService.formatDateKeyWithDay(key).replaceFirst(',', ', ');

  Future<void> _captureOrPickPhoto(EmployeeModel emp) async {
    if (!_canManageStaff && emp.uid != widget.currentUser.uid) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded),
              title: Text(_tr('Take Photo with Camera', 'कैमरे से फ़ोटो लें')),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: Text(_tr('Choose from Gallery / Files', 'गैलरी से चुनें')),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
            if (emp.photoBase64 != null && emp.photoBase64!.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded,
                    color: Colors.red),
                title: Text(_tr('Remove Photo', 'फ़ोटो हटाएं'),
                    style: const TextStyle(color: Colors.red)),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await _storeService.updateEmployeePhoto(emp.uid, null);
                  _toast('Removed photo for ${emp.fullName}');
                },
              ),
            ListTile(
              leading: const Icon(Icons.close_rounded),
              title: Text(_tr('Cancel', 'रद्द करें')),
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

      await _storeService.updateEmployeePhoto(emp.uid, base64Encode(bytes));
      _toast('Updated photo for ${emp.fullName}!');
    } catch (e) {
      _toast('Could not capture photo: $e', isError: true);
    }
  }

  Widget _buildAvatar(EmployeeModel emp, Color roleColor) {
    ImageProvider? avatar;
    if (emp.photoBase64 != null && emp.photoBase64!.isNotEmpty) {
      try {
        avatar = MemoryImage(base64Decode(emp.photoBase64!));
      } catch (_) {
        avatar = null;
      }
    }

    return InkWell(
      onTap: () => _captureOrPickPhoto(emp),
      borderRadius: BorderRadius.circular(28),
      child: Stack(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: roleColor.withValues(alpha: 0.14),
            backgroundImage: avatar,
            child: avatar == null
                ? Text(
                    emp.fullName.isNotEmpty
                        ? emp.fullName[0].toUpperCase()
                        : 'S',
                    style: TextStyle(
                      fontSize: 16,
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
                child: const Icon(Icons.camera_alt_rounded,
                    size: 9, color: Colors.white),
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
        if (!e.fullName.toLowerCase().contains(q) &&
            !e.username.toLowerCase().contains(q) &&
            !e.mobileNumber.contains(q)) {
          return false;
        }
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

  Future<void> _confirmAction({
    required String title,
    required String body,
    required String confirmLabel,
    required Color confirmColor,
    required Future<void> Function() onConfirm,
    required String doneMsg,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_tr('Cancel', 'रद्द करें')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: confirmColor),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    if (ok == true) {
      await onConfirm();
      _toast(doneMsg);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale>(
      valueListenable: appLocaleController,
      builder: (context, locale, _) {
        return StreamBuilder<List<ShiftModel>>(
          stream: _storeService.streamShifts(widget.store.storeId),
          builder: (context, shiftSnap) {
            final shifts = shiftSnap.data ?? const <ShiftModel>[];
            final shiftMap = {for (final s in shifts) s.shiftId: s};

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
                        e.pendingDeviceId != null &&
                        e.pendingDeviceId!.isNotEmpty)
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
                          onPressed: () => StaffFormSheets.showAddStaff(
                            context: context,
                            store: widget.store,
                            isAdmin: _isAdmin,
                            shifts: shifts,
                            authService: _authService,
                            onToast: _toast,
                          ),
                          icon: const Icon(Icons.person_add_alt_1_rounded),
                          label: Text(_tr('Add Staff', 'स्टाफ़ जोड़ें')),
                        )
                      : null,
                  body: Column(
                    children: [
                      _buildHeader(
                          allStaff.length, activeCount, pendingDevices.length),
                      if (pendingDevices.isNotEmpty && _canManageStaff)
                        _buildPendingDevicesBanner(pendingDevices),
                      Expanded(
                        child: filtered.isEmpty
                            ? Center(
                                child: Text(
                                  allStaff.isEmpty
                                      ? _tr('No staff members yet.',
                                          'अभी कोई स्टाफ़ नहीं है।')
                                      : _tr('No staff match your filter.',
                                          'फ़िल्टर से कोई स्टाफ़ नहीं मिला।'),
                                  style: const TextStyle(color: Colors.black54),
                                ),
                              )
                            : ListView.builder(
                                padding:
                                    const EdgeInsets.fromLTRB(12, 4, 12, 120),
                                itemCount: filtered.length,
                                itemBuilder: (context, idx) {
                                  final emp = filtered[idx];
                                  final dup = (nameCounts[emp.fullName
                                              .trim()
                                              .toLowerCase()] ??
                                          0) >
                                      1;
                                  return _buildEmployeeCard(
                                    emp: emp,
                                    shift: shiftMap[emp.shiftId],
                                    shifts: shifts,
                                    hasDuplicateName: dup,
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
      },
    );
  }

  Widget _buildHeader(int total, int active, int pending) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _surfaceBorder),
        boxShadow: [
          BoxShadow(
            color: _teal.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [_teal, _navy],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr('Team & Shift Roster', 'टीम और शिफ़्ट सूची'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        _tr('Fixed Salary • Device Binding',
                            'मासिक वेतन • फ़ोन बाइंडिंग'),
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '$active / $total ${_tr("Active", "सक्रिय")}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Column(
              children: [
                TextField(
                  onChanged: (val) =>
                      setState(() => _searchQuery = val.trim()),
                  decoration: InputDecoration(
                    hintText: _tr(
                      'Search name, @username, or phone...',
                      'नाम, यूज़रनेम या फ़ोन से खोजें...',
                    ),
                    prefixIcon: const Icon(Icons.search_rounded, size: 19),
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
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _chip('${_tr("All", "सभी")} ($total)', 'all'),
                      const SizedBox(width: 6),
                      _chip(
                        pending > 0
                            ? '${_tr("Pending", "बाक़ी")} ($pending)'
                            : _tr('Pending', 'बाक़ी'),
                        'pending_device',
                      ),
                      const SizedBox(width: 6),
                      _chip(_tr('Active', 'सक्रिय'), 'active'),
                      const SizedBox(width: 6),
                      _chip(_tr('Admin & Mgr', 'एडमिन/मैनेजर'), 'managers'),
                      const SizedBox(width: 6),
                      _chip(_tr('On Hold', 'होल्ड'), 'inactive'),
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
      label: Text(label, style: const TextStyle(fontSize: 11.5)),
      selected: selected,
      selectedColor: const Color(0xFFD6ECE8),
      onSelected: (_) => setState(() => _filterChip = value),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Widget _buildPendingDevicesBanner(List<EmployeeModel> pending) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 2),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        border: Border.all(color: Colors.orange.shade300),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.phonelink_ring_rounded,
                  color: Colors.orange.shade800, size: 18),
              const SizedBox(width: 6),
              Text(
                '${pending.length} ${_tr("Phone(s) Waiting for Approval", "फ़ोन मंज़ूरी के लिए बाक़ी")}',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: Colors.orange.shade900),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final emp in pending)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${emp.fullName} (@${emp.username}) — ${emp.pendingDeviceLabel ?? "New Phone"}',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      await _storeService.rejectPendingDevice(emp.uid);
                      _toast('Rejected device request for ${emp.fullName}');
                    },
                    child: Text(_tr('Reject', 'अस्वीकार'),
                        style: const TextStyle(color: Colors.red)),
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
                    child: Text(_tr('Approve', 'मंज़ूर')),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmployeeCard({
    required EmployeeModel emp,
    required ShiftModel? shift,
    required List<ShiftModel> shifts,
    required bool hasDuplicateName,
  }) {
    final hasBound =
        emp.boundDeviceId != null && emp.boundDeviceId!.isNotEmpty;
    final hasPending =
        emp.pendingDeviceId != null && emp.pendingDeviceId!.isNotEmpty;

    Color roleColor = _teal;
    if (emp.role == 'admin') roleColor = _navy;
    if (emp.role == 'manager') roleColor = const Color(0xFF6D28D9);

    String statusLabel = emp.status.toUpperCase();
    Color accentColor = roleColor;
    if (emp.status == 'separated') {
      statusLabel = _tr('RELIEVED', 'मुक्त');
      accentColor = const Color(0xFFB91C1C);
    } else if (emp.status == 'long_leave' || emp.status == 'on_hold') {
      statusLabel = _tr('ON HOLD', 'होल्ड');
      accentColor = const Color(0xFFB45309);
    }

    final autoOt = StaffFormSheets.computeAutoOtRate(
      store: widget.store,
      monthlySalary: emp.monthlyBaseSalary,
      shift: shift,
    );
    final graceDisplay = emp.monthlyGraceMinutes > 0
        ? emp.monthlyGraceMinutes
        : widget.store.defaultMonthlyGraceMinutes;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border(
          left: BorderSide(color: accentColor, width: 4),
          top: const BorderSide(color: _surfaceBorder),
          right: const BorderSide(color: _surfaceBorder),
          bottom: const BorderSide(color: _surfaceBorder),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _buildAvatar(emp, roleColor),
                const SizedBox(width: 10),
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
                                fontSize: 15, fontWeight: FontWeight.bold),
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
                      const SizedBox(height: 2),
                      Text(
                        '${_tr("Username", "यूज़रनेम")}: @${emp.username} • ${emp.mobileNumber.isEmpty ? _tr("No phone #", "फ़ोन नहीं") : emp.mobileNumber}',
                        style: const TextStyle(
                            fontSize: 12, color: Colors.black87),
                      ),
                    ],
                  ),
                ),
                if (_canManageStaff)
                  PopupMenuButton<String>(
                    onSelected: (action) {
                      switch (action) {
                        case 'photo':
                          _captureOrPickPhoto(emp);
                          break;
                        case 'edit':
                          StaffFormSheets.showEditStaff(
                            context: context,
                            emp: emp,
                            currentUser: widget.currentUser,
                            store: widget.store,
                            shifts: shifts,
                            storeService: _storeService,
                            onToast: _toast,
                          );
                          break;
                        case 'reset_pin':
                          StaffFormSheets.showResetPin(
                            context: context,
                            emp: emp,
                            authService: _authService,
                            onToast: _toast,
                          );
                          break;
                        case 'revision':
                          StaffFormSheets.showSalaryRevision(
                            context: context,
                            emp: emp,
                            shift: shift,
                            store: widget.store,
                            storeService: _storeService,
                            onToast: _toast,
                          );
                          break;
                        case 'unbind':
                          _confirmAction(
                            title: 'Unbind Staff Phone?',
                            body:
                                'This will unlink ${emp.fullName}\'s current phone.',
                            confirmLabel: 'Unbind Phone',
                            confirmColor: _teal,
                            onConfirm: () =>
                                _storeService.unbindDevice(emp.uid),
                            doneMsg: 'Phone unbound for ${emp.fullName}',
                          );
                          break;
                        case 'delete_test':
                          _confirmAction(
                            title: 'Delete Test User ${emp.fullName}?',
                            body:
                                'This permanently deletes this test profile and its test data.',
                            confirmLabel: 'Delete Test User',
                            confirmColor: Colors.red.shade700,
                            onConfirm: () =>
                                _storeService.deleteTestEmployee(emp),
                            doneMsg: 'Deleted test user ${emp.fullName}',
                          );
                          break;
                      }
                    },
                    itemBuilder: (ctx) => [
                      PopupMenuItem(
                        value: 'photo',
                        child: Text(_tr('Capture / Update Photo', 'फ़ोटो बदलें')),
                      ),
                      PopupMenuItem(
                        value: 'edit',
                        child: Text(_tr('Edit Profile, Shift & Status',
                            'प्रोफ़ाइल व शिफ़्ट बदलें')),
                      ),
                      if (_isAdmin)
                        PopupMenuItem(
                          value: 'reset_pin',
                          child: Text(_tr('Reset Login PIN', 'PIN रीसेट करें')),
                        ),
                      if (_isAdmin)
                        PopupMenuItem(
                          value: 'revision',
                          child: Text(_tr(
                              'Add Salary Increment', 'वेतन वृद्धि जोड़ें')),
                        ),
                      if (hasBound)
                        PopupMenuItem(
                          value: 'unbind',
                          child: Text(_tr('Unbind Phone', 'फ़ोन हटाएं')),
                        ),
                      if (_isAdmin && emp.isTestAccount && emp.role != 'admin')
                        PopupMenuItem(
                          value: 'delete_test',
                          child: Text(
                            _tr('Delete Test User & Data', 'टेस्ट यूज़र हटाएं'),
                            style: const TextStyle(color: Colors.red),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
            const Divider(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                _infoPill(
                    Icons.schedule_rounded, shift?.name ?? 'Regular Shift'),
                if (emp.joinDate.isNotEmpty)
                  _infoPill(
                    Icons.event_available_rounded,
                    '${_tr("Joined", "जॉइन")}: ${_fmtPrettyDate(emp.joinDate)}',
                  ),
                if (emp.status == 'separated' &&
                    emp.lastWorkingDate != null &&
                    emp.lastWorkingDate!.isNotEmpty)
                  _infoPill(
                    Icons.exit_to_app_rounded,
                    '${_tr("Relieved", "मुक्त")}: ${_fmtPrettyDate(emp.lastWorkingDate!)}',
                    color: const Color(0xFFB91C1C),
                  ),
                if (_isAdmin)
                  _infoPill(
                    Icons.payments_outlined,
                    '₹${emp.monthlyBaseSalary.toStringAsFixed(0)}/mo • OT ₹${autoOt.toStringAsFixed(1)}/hr',
                  ),
                if (_isAdmin)
                  _infoPill(
                    Icons.timer_outlined,
                    emp.monthlyGraceMinutes > 0
                        ? 'Grace: ${graceDisplay}m (Custom)'
                        : 'Grace: ${graceDisplay}m (Store Default)',
                  ),
                _infoPill(
                  hasBound
                      ? Icons.smartphone_rounded
                      : (hasPending
                          ? Icons.hourglass_top_rounded
                          : Icons.phone_disabled_outlined),
                  emp.role == 'admin'
                      ? _tr('Admin (Multi-Device)', 'एडमिन (मल्टी-फ़ोन)')
                      : (hasBound
                          ? 'Bound: ${emp.boundDeviceLabel ?? "Phone"}'
                          : (hasPending
                              ? _tr('Pending Approval', 'मंज़ूरी बाक़ी')
                              : _tr('Not Bound Yet', 'फ़ोन जुड़ा नहीं'))),
                  color: hasBound || emp.role == 'admin'
                      ? const Color(0xFF15803D)
                      : (hasPending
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
        style:
            TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color),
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
}
