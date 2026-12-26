import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/employee_model.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
import '../services/attendance_service.dart';
import '../services/auth_service.dart';
import '../services/locale_service.dart';
import '../services/store_service.dart';

class StaffFormSheets {
  static const Color _teal = Color(0xFF0B5E58);

  static String _tr(String en, String hi) => appLocaleController.tr(en, hi);

  static String _fmtDate(DateTime dt) => AttendanceService.formatDateKey(dt);

  static String _fmtPrettyDateKey(String key) =>
      AttendanceService.formatDateKeyWithDay(key).replaceFirst(',', ', ');

  static double computeAutoOtRate({
    required StoreModel store,
    required double monthlySalary,
    required ShiftModel? shift,
  }) {
    if (monthlySalary <= 0) return 0.0;
    final divisor = store.payrollDivisorMode == 'working_days' ? 26.0 : 30.0;
    double shiftHours = 11.0;
    if (shift != null) {
      final startMins = shift.startHour * 60 + shift.startMinute;
      int endMins = shift.endHour * 60 + shift.endMinute;
      if (endMins <= startMins) endMins += 24 * 60;
      final diffHours = (endMins - startMins) / 60.0;
      if (diffHours > 0) shiftHours = diffHours;
    }
    return double.parse((monthlySalary / divisor / shiftHours).toStringAsFixed(1));
  }

  static Widget _graceField({
    required StoreModel store,
    required TextEditingController ctrl,
    required bool isCustom,
    required VoidCallback onToggle,
  }) {
    final storeDefault = store.defaultMonthlyGraceMinutes;
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: ctrl,
            enabled: isCustom,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: isCustom
                  ? _tr('Monthly Grace (Custom mins)', 'मासिक ग्रेस (कस्टम मिनट)')
                  : _tr('Monthly Grace (Store: ${storeDefault}m)',
                      'मासिक ग्रेस (स्टोर: ${storeDefault}m)'),
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: () {
            onToggle();
            ctrl.text = storeDefault.toString();
          },
          icon: Icon(
            isCustom ? Icons.sync_rounded : Icons.tune_rounded,
            size: 16,
          ),
          label: Text(
            isCustom ? _tr('Use Store', 'स्टोर लें') : _tr('Override', 'बदलें'),
          ),
        ),
      ],
    );
  }

  static void showResetPin({
    required BuildContext context,
    required EmployeeModel emp,
    required AuthService authService,
    required void Function(String msg, {bool isError}) onToast,
  }) {
    final pinCtrl = TextEditingController();
    bool alsoUnbind = false;
    bool saving = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              Expanded(
                  child: Text(
                      '${_tr("Reset PIN", "PIN रीसेट")} — ${emp.fullName}')),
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
              TextField(
                controller: pinCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration: InputDecoration(
                  labelText:
                      '${_tr("New 4–6 Digit PIN", "नया 4–6 अंकों का PIN")} *',
                  border: const OutlineInputBorder(),
                ),
              ),
              if (emp.role != 'admin')
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: alsoUnbind,
                  title: Text(
                    _tr('Also unbind old phone', 'पुराना फ़ोन भी हटाएं'),
                    style: const TextStyle(fontSize: 12),
                  ),
                  onChanged: (v) => setDialogState(() => alsoUnbind = v ?? false),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(_tr('Cancel', 'रद्द करें')),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      setDialogState(() => saving = true);
                      final err = await authService.resetStaffPin(
                        emp: emp,
                        newPin: pinCtrl.text,
                        alsoUnbindDevice: alsoUnbind,
                      );
                      if (!ctx.mounted) return;
                      setDialogState(() => saving = false);
                      if (err != null) {
                        onToast(err, isError: true);
                      } else {
                        Navigator.of(ctx).pop();
                        onToast(_tr('PIN reset for ${emp.fullName}!',
                            '${emp.fullName} का PIN बदला गया।'));
                      }
                    },
              child: Text(saving
                  ? _tr('Saving...', 'सेव...')
                  : _tr('Save New PIN', 'PIN सेव करें')),
            ),
          ],
        ),
      ),
    );
  }

  static void showSalaryRevision({
    required BuildContext context,
    required EmployeeModel emp,
    required ShiftModel? shift,
    required StoreModel store,
    required StoreService storeService,
    required void Function(String msg, {bool isError}) onToast,
  }) {
    final salaryCtrl =
        TextEditingController(text: emp.monthlyBaseSalary.toStringAsFixed(0));
    final dateCtrl = TextEditingController(text: _fmtDate(DateTime.now()));
    final remarksCtrl = TextEditingController();

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final sal = double.tryParse(salaryCtrl.text) ?? emp.monthlyBaseSalary;
          final autoOt = computeAutoOtRate(
            store: store,
            monthlySalary: sal,
            shift: shift,
          );

          return AlertDialog(
            title: Text(
                '${_tr("Salary Increment", "वेतन वृद्धि")} — ${emp.fullName}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: dateCtrl,
                    decoration: InputDecoration(
                      labelText:
                          _tr('Effective Date (YYYY-MM-DD)', 'लागू तारीख'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: salaryCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(
                      labelText: _tr(
                          'New Monthly Base Salary (₹)', 'नया मासिक वेतन (₹)'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Auto OT (₹/hr)',
                      border: OutlineInputBorder(),
                    ),
                    child: Text(
                      '₹${autoOt.toStringAsFixed(1)}/hr',
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, color: _teal),
                    ),
                  ),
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
                  await storeService.addSalaryRevision(
                    emp: emp,
                    revision: SalaryRevision(
                      effectiveDate: dateCtrl.text.trim(),
                      monthlyBaseSalary: sal,
                      otHourlyRate: autoOt,
                      remarks: remarksCtrl.text.trim(),
                    ),
                  );
                  if (!ctx.mounted) return;
                  Navigator.of(ctx).pop();
                  onToast(_tr('Salary revision recorded for ${emp.fullName}',
                      '${emp.fullName} की वेतन वृद्धि सेव हुई।'));
                },
                child: Text(_tr('Save Increment', 'सेव करें')),
              ),
            ],
          );
        },
      ),
    );
  }

  static void showAddStaff({
    required BuildContext context,
    required StoreModel store,
    required bool isAdmin,
    required List<ShiftModel> shifts,
    required AuthService authService,
    required void Function(String msg, {bool isError}) onToast,
  }) {
    final nameCtrl = TextEditingController();
    final userCtrl = TextEditingController();
    final mobileCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    final salaryCtrl = TextEditingController(text: '12000');

    final defaultShift = shifts.isNotEmpty ? shifts.first : null;
    final otCtrl = TextEditingController(
      text: computeAutoOtRate(
              store: store, monthlySalary: 12000, shift: defaultShift)
          .toStringAsFixed(1),
    );
    final graceCtrl =
        TextEditingController(text: store.defaultMonthlyGraceMinutes.toString());
    final openingAdvCtrl = TextEditingController(text: '0');

    String role = 'employee';
    String shiftId = defaultShift?.shiftId ?? 'default';
    int weeklyOff = store.defaultWeeklyPaidOffDay;
    DateTime joinDateObj = DateTime.now();
    DateTime? dobObj;
    bool isTestUser = false;
    bool isCustomGrace = false;
    bool saving = false;

    void recalcOt() {
      final sal = double.tryParse(salaryCtrl.text) ?? 0.0;
      ShiftModel? matched;
      for (final s in shifts) {
        if (s.shiftId == shiftId) matched = s;
      }
      otCtrl.text = computeAutoOtRate(
        store: store,
        monthlySalary: sal,
        shift: matched ?? defaultShift,
      ).toStringAsFixed(1);
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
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
                        _tr('Add New Staff Member', 'नया स्टाफ़ जोड़ें'),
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
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: '${_tr("Full Name", "पूरा नाम")} *',
                    helperText: _tr(
                      'Exact duplicate Full Names are allowed; each staff uses a unique Login Username.',
                      'एक जैसा पूरा नाम मान्य है; लॉगिन यूज़रनेम अलग होना चाहिए।',
                    ),
                    border: const OutlineInputBorder(),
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
                        decoration: InputDecoration(
                          labelText: '${_tr("Login Username", "यूज़रनेम")} *',
                          border: const OutlineInputBorder(),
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
                  decoration: InputDecoration(
                    labelText: _tr('Mobile Number', 'मोबाइल नंबर'),
                    border: const OutlineInputBorder(),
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
                        icon: const Icon(Icons.event_available_rounded, size: 17),
                        label: Text(
                          '${_tr("Joined", "जॉइन")}: ${_fmtPrettyDateKey(_fmtDate(joinDateObj))}',
                        ),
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
                            dobObj == null ? 'DOB' : 'DOB: ${_fmtDate(dobObj!)}'),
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
                        decoration: InputDecoration(
                          labelText: _tr('Role', 'पद'),
                          border: const OutlineInputBorder(),
                        ),
                        items: [
                          DropdownMenuItem(
                              value: 'employee',
                              child: Text(_tr('Staff', 'स्टाफ़'))),
                          if (isAdmin)
                            DropdownMenuItem(
                                value: 'manager',
                                child: Text(_tr('Manager', 'मैनेजर'))),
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
                        decoration: InputDecoration(
                          labelText: _tr('Weekly Off', 'साप्ताहिक छुट्टी'),
                          border: const OutlineInputBorder(),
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
                    decoration: InputDecoration(
                      labelText: _tr('Assigned Shift', 'शिफ़्ट'),
                      border: const OutlineInputBorder(),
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
                          recalcOt();
                        });
                      }
                    },
                  ),
                ],
                if (isAdmin) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: salaryCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setModalState(recalcOt),
                          decoration: InputDecoration(
                            labelText: _tr('Monthly Base (₹)', 'मासिक वेतन (₹)'),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: otCtrl,
                          enabled: false,
                          decoration: const InputDecoration(
                            labelText: 'Auto OT (₹/hr)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _graceField(
                    store: store,
                    ctrl: graceCtrl,
                    isCustom: isCustomGrace,
                    onToggle: () =>
                        setModalState(() => isCustomGrace = !isCustomGrace),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: openingAdvCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText:
                          _tr('Opening Advance (₹)', 'शुरुआती एडवांस (₹)'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_tr('Test Account', 'टेस्ट अकाउंट')),
                  value: isTestUser,
                  onChanged: (v) => setModalState(() => isTestUser = v),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: Text(_tr('Cancel', 'रद्द करें')),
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
                                  onToast(
                                    _tr(
                                        'Enter Full Name, Username, and 4–6 digit PIN.',
                                        'पूरा नाम, यूज़रनेम और 4–6 अंकों का PIN दर्ज करें।'),
                                    isError: true,
                                  );
                                  return;
                                }
                                setModalState(() => saving = true);
                                final salary =
                                    double.tryParse(salaryCtrl.text) ?? 0.0;
                                ShiftModel? matched;
                                for (final s in shifts) {
                                  if (s.shiftId == shiftId) matched = s;
                                }
                                final autoOt = computeAutoOtRate(
                                  store: store,
                                  monthlySalary: salary,
                                  shift: matched ?? defaultShift,
                                );
                                final graceVal = isCustomGrace
                                    ? (int.tryParse(graceCtrl.text) ??
                                        store.defaultMonthlyGraceMinutes)
                                    : 0;

                                final newEmp = EmployeeModel(
                                  uid: '',
                                  storeId: store.storeId,
                                  storeCode: store.storeCode,
                                  fullName: nameCtrl.text.trim(),
                                  username: userCtrl.text.trim().toLowerCase(),
                                  mobileNumber: mobileCtrl.text.trim(),
                                  dateOfBirth: dobObj != null
                                      ? _fmtDate(dobObj!)
                                      : null,
                                  role: role,
                                  isTestAccount: isTestUser,
                                  shiftId: shiftId,
                                  joinDate: _fmtDate(joinDateObj),
                                  weeklyPaidOffDay: weeklyOff,
                                  monthlyBaseSalary: salary,
                                  payrollTypeOverride: 'monthly',
                                  otHourlyRate: autoOt,
                                  otRateMode: 'auto',
                                  monthlyGraceMinutes: graceVal,
                                );

                                final err = await authService.createStaffAccount(
                                  newEmployee: newEmp,
                                  pin: pinCtrl.text.trim(),
                                  openingAdvanceAmount:
                                      double.tryParse(openingAdvCtrl.text) ??
                                          0.0,
                                );
                                if (!ctx.mounted) return;
                                setModalState(() => saving = false);
                                if (err != null) {
                                  onToast(err, isError: true);
                                } else {
                                  Navigator.of(ctx).pop();
                                  onToast('${newEmp.fullName} added to team!');
                                }
                              },
                        icon: const Icon(Icons.check_rounded),
                        label: Text(saving
                            ? _tr('Creating...', 'बन रहा है...')
                            : _tr('Create Staff Account', 'खाता बनाएं')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static void showEditStaff({
    required BuildContext context,
    required EmployeeModel emp,
    required EmployeeModel currentUser,
    required StoreModel store,
    required List<ShiftModel> shifts,
    required StoreService storeService,
    required void Function(String msg, {bool isError}) onToast,
  }) {
    final isAdmin = currentUser.role == 'admin';
    final nameCtrl = TextEditingController(text: emp.fullName);
    final mobileCtrl = TextEditingController(text: emp.mobileNumber);
    final salaryCtrl =
        TextEditingController(text: emp.monthlyBaseSalary.toStringAsFixed(0));
    final graceCtrl = TextEditingController(
      text: (emp.monthlyGraceMinutes > 0
              ? emp.monthlyGraceMinutes
              : store.defaultMonthlyGraceMinutes)
          .toString(),
    );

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
      ShiftModel? matched;
      for (final s in shifts) {
        if (s.shiftId == shiftId) matched = s;
      }
      return computeAutoOtRate(
          store: store, monthlySalary: sal, shift: matched);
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
                          '${_tr("Edit", "बदलें")} ${emp.fullName}',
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
                    child: Text(
                      '@${emp.username} •${emp.storeCode}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _teal,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: _tr('Full Name', 'पूरा नाम'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: mobileCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: _tr('Mobile Number', 'मोबाइल नंबर'),
                      border: const OutlineInputBorder(),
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
                          label: Text(_fmtPrettyDateKey(_fmtDate(joinDateObj))),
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
                              dobObj == null ? 'DOB' : _fmtDate(dobObj!)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      if (isAdmin && emp.uid != currentUser.uid)
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: role,
                            decoration: InputDecoration(
                              labelText: _tr('Role', 'पद'),
                              border: const OutlineInputBorder(),
                            ),
                            items: [
                              DropdownMenuItem(
                                  value: 'employee',
                                  child: Text(_tr('Staff', 'स्टाफ़'))),
                              DropdownMenuItem(
                                  value: 'manager',
                                  child: Text(_tr('Manager', 'मैनेजर'))),
                            ],
                            onChanged: (v) {
                              if (v != null) setModalState(() => role = v);
                            },
                          ),
                        ),
                      if (isAdmin && emp.uid != currentUser.uid)
                        const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: status,
                          decoration: InputDecoration(
                            labelText: _tr('Status', 'स्थिति'),
                            border: const OutlineInputBorder(),
                          ),
                          items: [
                            DropdownMenuItem(
                                value: 'active',
                                child: Text(_tr('Active', 'सक्रिय'))),
                            DropdownMenuItem(
                                value: 'on_hold',
                                child: Text(_tr('On Hold', 'होल्ड'))),
                            DropdownMenuItem(
                                value: 'separated',
                                child: Text(_tr('Relieved', 'मुक्त'))),
                          ],
                          onChanged: (v) {
                            if (v != null) setModalState(() => status = v);
                          },
                        ),
                      ),
                    ],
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
                      label: Text(_fmtPrettyDateKey(_fmtDate(lastWorkDateObj))),
                    ),
                  ],
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    value: weeklyOff,
                    decoration: InputDecoration(
                      labelText: _tr('Weekly Off', 'साप्ताहिक छुट्टी'),
                      border: const OutlineInputBorder(),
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
                      decoration: InputDecoration(
                        labelText: _tr('Assigned Shift', 'शिफ़्ट'),
                        border: const OutlineInputBorder(),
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
                  if (isAdmin) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: salaryCtrl,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setModalState(() {}),
                            decoration: InputDecoration(
                              labelText: _tr('Monthly Base (₹)', 'मासिक वेतन (₹)'),
                              border: const OutlineInputBorder(),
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
                                  fontWeight: FontWeight.w600, color: _teal),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _graceField(
                      store: store,
                      ctrl: graceCtrl,
                      isCustom: isCustomGrace,
                      onToggle: () =>
                          setModalState(() => isCustomGrace = !isCustomGrace),
                    ),
                  ],
                  if (isAdmin && emp.uid != currentUser.uid)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(_tr('Test Account', 'टेस्ट अकाउंट')),
                      value: isTestUser,
                      onChanged: (v) => setModalState(() => isTestUser = v),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: Text(_tr('Cancel', 'रद्द करें')),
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
                                  final graceVal = isCustomGrace
                                      ? (int.tryParse(graceCtrl.text) ??
                                          store.defaultMonthlyGraceMinutes)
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
                                        ? _fmtDate(dobObj!)
                                        : null,
                                    photoBase64: emp.photoBase64,
                                    role: role,
                                    isTestAccount: isTestUser,
                                    shiftId: shiftId,
                                    joinDate: _fmtDate(joinDateObj),
                                    weeklyPaidOffDay: weeklyOff,
                                    monthlyBaseSalary: salary,
                                    payrollTypeOverride: 'monthly',
                                    payrollDivisorOverride:
                                        emp.payrollDivisorOverride,
                                    otHourlyRate: currentAutoOt(),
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
                                        ? _fmtDate(lastWorkDateObj)
                                        : null,
                                    compOffBalance: emp.compOffBalance,
                                    customAuthSecret: emp.customAuthSecret,
                                    salaryHistory: emp.salaryHistory,
                                  );
                                  await storeService
                                      .updateEmployeeProfile(updated);
                                  if (!ctx.mounted) return;
                                  Navigator.of(ctx).pop();
                                  onToast(_tr(
                                      'Saved changes for ${updated.fullName}',
                                      '${updated.fullName} के बदलाव सेव हुए।'));
                                },
                          child: Text(saving
                              ? _tr('Saving...', 'सेव...')
                              : _tr('Save Changes', 'सेव करें')),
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
