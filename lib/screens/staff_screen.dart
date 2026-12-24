import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/employee_model.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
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
  final StoreService _storeService = StoreService();
  final AuthService _authService = AuthService();

  String _searchQuery = '';
  String _filterChip = 'all'; // 'all' | 'pending_device' | 'active' | 'managers' | 'inactive'

  bool get _isAdmin => widget.currentUser.role == 'admin';
  bool get _canManageStaff =>
      widget.currentUser.role == 'admin' || widget.currentUser.role == 'manager';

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
            final pendingDevices = allStaff
                .where((e) =>
                    e.pendingDeviceId != null && e.pendingDeviceId!.isNotEmpty)
                .toList();
            final filtered = _applyFilters(allStaff);

            return Scaffold(
              backgroundColor: const Color(0xFFF4F7F6),
              floatingActionButton: _canManageStaff
                  ? FloatingActionButton.extended(
                      onPressed: () => _openAddStaffSheet(shifts),
                      icon: const Icon(Icons.person_add_alt_1_rounded),
                      label: const Text('Add Staff'),
                    )
                  : null,
              body: Column(
                children: [
                  _buildSearchAndFilterBar(allStaff.length, pendingDevices.length),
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
                              return _buildEmployeeCard(emp, shift, shifts);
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

  Widget _buildSearchAndFilterBar(int totalCount, int pendingCount) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: Column(
        children: [
          TextField(
            onChanged: (val) => setState(() => _searchQuery = val.trim()),
            decoration: InputDecoration(
              hintText: 'Search $totalCount team members by name, username, or phone...',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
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
                  pendingCount > 0 ? 'Pending Phone ($pendingCount)' : 'Pending Phone',
                  'pending_device',
                ),
                const SizedBox(width: 6),
                _chip('Active', 'active'),
                const SizedBox(width: 6),
                _chip('Admin & Managers', 'managers'),
                const SizedBox(width: 6),
                _chip('Leave / Separated', 'inactive'),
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
      onSelected: (_) => setState(() => _filterChip = value),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildPendingDevicesBanner(List<EmployeeModel> pending) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 2),
      padding: const EdgeInsets.all(12),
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
                    child: const Text('Reject', style: TextStyle(color: Colors.red)),
                  ),
                  FilledButton(
                    onPressed: () async {
                      await _storeService.approvePendingDevice(emp);
                      _toast('Approved & bound phone for ${emp.fullName}');
                    },
                    style: FilledButton.styleFrom(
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
    List<ShiftModel> allShifts,
  ) {
    final hasBoundDevice =
        emp.boundDeviceId != null && emp.boundDeviceId!.isNotEmpty;
    final hasPendingDevice =
        emp.pendingDeviceId != null && emp.pendingDeviceId!.isNotEmpty;

    Color roleColor = Colors.teal;
    if (emp.role == 'admin') roleColor = Colors.indigo;
    if (emp.role == 'manager') roleColor = Colors.deepPurple;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: roleColor.withValues(alpha: 0.12),
                  child: Text(
                    emp.fullName.isNotEmpty ? emp.fullName[0].toUpperCase() : 'S',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: roleColor,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              emp.fullName,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: roleColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              emp.role.toUpperCase(),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: roleColor,
                              ),
                            ),
                          ),
                          if (emp.status != 'active') ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.red.shade50,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                emp.status.toUpperCase(),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.red.shade700,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '@${emp.username} • ${emp.mobileNumber.isEmpty ? "No phone #" : emp.mobileNumber}',
                        style: const TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                if (_canManageStaff)
                  PopupMenuButton<String>(
                    onSelected: (action) {
                      if (action == 'edit') {
                        _openEditStaffSheet(emp, allShifts);
                      } else if (action == 'revision') {
                        _openSalaryRevisionDialog(emp);
                      } else if (action == 'unbind') {
                        _confirmUnbindDevice(emp);
                      }
                    },
                    itemBuilder: (ctx) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: ListTile(
                          leading: Icon(Icons.edit_outlined),
                          title: Text('Edit Profile & Shift'),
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
                if (_isAdmin)
                  _infoPill(
                    Icons.payments_outlined,
                    '₹${emp.monthlyBaseSalary.toStringAsFixed(0)}/mo • OT ₹${emp.otHourlyRate.toStringAsFixed(0)}/hr',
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
                      ? Colors.teal.shade700
                      : (hasPendingDevice
                          ? Colors.orange.shade800
                          : Colors.black54),
                ),
              ],
            ),
          ],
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

  void _openAddStaffSheet(List<ShiftModel> shifts) {
    final nameCtrl = TextEditingController();
    final userCtrl = TextEditingController();
    final mobileCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    final salaryCtrl = TextEditingController(text: '12000');
    final otCtrl = TextEditingController(text: '60');
    final graceCtrl = TextEditingController(
      text: widget.store.defaultMonthlyGraceMinutes.toString(),
    );
    final openingAdvCtrl = TextEditingController(text: '0');
    final openingAdvNoteCtrl = TextEditingController();

    String role = 'employee';
    String shiftId = shifts.isNotEmpty ? shifts.first.shiftId : 'default';
    int weeklyOff = widget.store.defaultWeeklyPaidOffDay;
    String joinDate = DateTime.now().toIso8601String().split('T').first;
    bool saving = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Add New Staff Member',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Full Name *',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: userCtrl,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Login Username *',
                            hintText: 'e.g. rahul',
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
                        child: DropdownButtonFormField<String>(
                          initialValue: role,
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
                          initialValue: weeklyOff,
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
                      initialValue: shiftId,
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
                        if (v != null) setModalState(() => shiftId = v);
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
                            decoration: const InputDecoration(
                              labelText: 'Monthly Salary (₹)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: otCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'OT Rate (₹/hr)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: graceCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Monthly Grace (mins)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: openingAdvCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Opening Advance (₹)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: saving
                        ? null
                        : () async {
                            if (nameCtrl.text.trim().isEmpty ||
                                userCtrl.text.trim().isEmpty ||
                                pinCtrl.text.trim().length < 4) {
                              _toast('Enter Full Name, Username, and 4–6 digit PIN.',
                                  isError: true);
                              return;
                            }
                            setModalState(() => saving = true);

                            final newEmp = EmployeeModel(
                              uid: '',
                              storeId: widget.store.storeId,
                              storeCode: widget.store.storeCode,
                              fullName: nameCtrl.text.trim(),
                              username: userCtrl.text.trim().toLowerCase(),
                              mobileNumber: mobileCtrl.text.trim(),
                              role: role,
                              shiftId: shiftId,
                              joinDate: joinDate,
                              weeklyPaidOffDay: weeklyOff,
                              monthlyBaseSalary:
                                  double.tryParse(salaryCtrl.text) ?? 0.0,
                              otHourlyRate:
                                  double.tryParse(otCtrl.text) ?? 0.0,
                              monthlyGraceMinutes:
                                  int.tryParse(graceCtrl.text) ?? 180,
                            );

                            final err = await _authService.createStaffAccount(
                              newEmployee: newEmp,
                              pin: pinCtrl.text.trim(),
                              openingAdvanceAmount:
                                  double.tryParse(openingAdvCtrl.text) ?? 0.0,
                              openingAdvanceRemarks: openingAdvNoteCtrl.text,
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
                    label: Text(saving ? 'Creating Account...' : 'Create Staff Account'),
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
    final graceCtrl =
        TextEditingController(text: emp.monthlyGraceMinutes.toString());
    String role = emp.role;
    String status = emp.status;
    int weeklyOff = emp.weeklyPaidOffDay;
    String shiftId = shifts.any((s) => s.shiftId == emp.shiftId)
        ? emp.shiftId
        : (shifts.isNotEmpty ? shifts.first.shiftId : 'default');
    bool saving = false;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Edit ${emp.fullName}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 14),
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
                    if (_isAdmin && emp.uid != widget.currentUser.uid)
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: role,
                          decoration: const InputDecoration(
                            labelText: 'Role',
                            border: OutlineInputBorder(),
                          ),
                          items: const [
                            DropdownMenuItem(value: 'employee', child: Text('Staff')),
                            DropdownMenuItem(value: 'manager', child: Text('Manager')),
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
                        initialValue: status,
                        decoration: const InputDecoration(
                          labelText: 'Employment Status',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'active', child: Text('Active')),
                          DropdownMenuItem(
                              value: 'long_leave', child: Text('Long Leave')),
                          DropdownMenuItem(
                              value: 'separated', child: Text('Separated')),
                        ],
                        onChanged: (v) {
                          if (v != null) setModalState(() => status = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: weeklyOff,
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
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: graceCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Monthly Grace (mins)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                if (shifts.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: shiftId,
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
                      if (v != null) setModalState(() => shiftId = v);
                    },
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          setModalState(() => saving = true);
                          final updated = EmployeeModel(
                            uid: emp.uid,
                            storeId: emp.storeId,
                            storeCode: emp.storeCode,
                            fullName: nameCtrl.text.trim().isEmpty
                                ? emp.fullName
                                : nameCtrl.text.trim(),
                            username: emp.username,
                            mobileNumber: mobileCtrl.text.trim(),
                            dateOfBirth: emp.dateOfBirth,
                            role: role,
                            isTestAccount: emp.isTestAccount,
                            shiftId: shiftId,
                            joinDate: emp.joinDate,
                            weeklyPaidOffDay: weeklyOff,
                            monthlyBaseSalary: emp.monthlyBaseSalary,
                            payrollDivisorOverride: emp.payrollDivisorOverride,
                            otHourlyRate: emp.otHourlyRate,
                            otRateMode: emp.otRateMode,
                            extraPayDayMultiplier: emp.extraPayDayMultiplier,
                            monthlyGraceMinutes:
                                int.tryParse(graceCtrl.text) ?? emp.monthlyGraceMinutes,
                            punchMode: emp.punchMode,
                            boundDeviceId: emp.boundDeviceId,
                            boundDeviceLabel: emp.boundDeviceLabel,
                            pendingDeviceId: emp.pendingDeviceId,
                            pendingDeviceLabel: emp.pendingDeviceLabel,
                            status: status,
                            leaveStartDate: emp.leaveStartDate,
                            leaveEndDate: emp.leaveEndDate,
                            lastWorkingDate: emp.lastWorkingDate,
                            compOffBalance: emp.compOffBalance,
                            salaryHistory: emp.salaryHistory,
                          );
                          await _storeService.updateEmployeeProfile(updated);
                          if (!ctx.mounted) return;
                          Navigator.of(ctx).pop();
                          _toast('Saved changes for ${updated.fullName}');
                        },
                  child: Text(saving ? 'Saving...' : 'Save Changes'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openSalaryRevisionDialog(EmployeeModel emp) {
    final salaryCtrl =
        TextEditingController(text: emp.monthlyBaseSalary.toStringAsFixed(0));
    final otCtrl =
        TextEditingController(text: emp.otHourlyRate.toStringAsFixed(0));
    final dateCtrl = TextEditingController(
      text: DateTime.now().toIso8601String().split('T').first,
    );
    final remarksCtrl = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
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
                decoration: const InputDecoration(
                  labelText: 'New Monthly Base Salary (₹)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: otCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'New OT Hourly Rate (₹/hr)',
                  border: OutlineInputBorder(),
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
                monthlyBaseSalary:
                    double.tryParse(salaryCtrl.text) ?? emp.monthlyBaseSalary,
                otHourlyRate: double.tryParse(otCtrl.text) ?? emp.otHourlyRate,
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
      ),
    );
  }
}
