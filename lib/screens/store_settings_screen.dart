import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
import '../services/attendance_service.dart';
import '../services/payroll_service.dart';
import '../services/store_service.dart';
import '../services/web_download.dart';
import '../widgets/holiday_calendar_card.dart';

class StoreSettingsScreen extends StatefulWidget {
  final StoreModel store;
  final bool isAdmin;

  const StoreSettingsScreen({
    super.key,
    required this.store,
    required this.isAdmin,
  });

  @override
  State<StoreSettingsScreen> createState() => _StoreSettingsScreenState();
}

class _StoreSettingsScreenState extends State<StoreSettingsScreen> {
  final StoreService _storeService = StoreService();

  late TextEditingController _nameCtrl;
  late TextEditingController _addressCtrl;
  late TextEditingController _latCtrl;
  late TextEditingController _lngCtrl;
  late TextEditingController _radiusCtrl;
  late TextEditingController _otBufferCtrl;
  late TextEditingController _graceCtrl;
  late TextEditingController _latePenaltyCtrl;

  late int _autoCloseHour;
  late int _autoCloseMinute;
  late String _selectedPayrollType;
  late String _divisorMode;
  late int _defaultWeeklyOff;
  late bool _allowMgrTx;
  late bool _allowMgrEdits;
  late bool _requireOtApproval;
  late bool _showEarningsToEmployees;

  bool _capturingGps = false;
  bool _saving = false;
  bool _exportingBackup = false;

  @override
  void initState() {
    super.initState();
    final s = widget.store;
    _nameCtrl = TextEditingController(text: s.storeName);
    _addressCtrl = TextEditingController(text: s.address);
    _latCtrl = TextEditingController(text: s.latitude.toStringAsFixed(6));
    _lngCtrl = TextEditingController(text: s.longitude.toStringAsFixed(6));
    _radiusCtrl =
        TextEditingController(text: s.geofenceRadiusMeters.toStringAsFixed(0));
    _otBufferCtrl = TextEditingController(text: s.otBufferMinutes.toString());
    _graceCtrl =
        TextEditingController(text: s.defaultMonthlyGraceMinutes.toString());
    _latePenaltyCtrl =
        TextEditingController(text: s.latePenaltyPerDay.toStringAsFixed(0));
    _autoCloseHour = s.autoCloseHour;
    _autoCloseMinute = s.autoCloseMinute;
    _selectedPayrollType = s.pendingPayrollType ?? s.payrollType;
    _divisorMode = s.payrollDivisorMode;
    _defaultWeeklyOff = s.defaultWeeklyPaidOffDay;
    _allowMgrTx = s.allowManagerTransactions;
    _allowMgrEdits = s.allowManagerPunchEdits;
    _requireOtApproval = s.requireOvertimeApproval;
    _showEarningsToEmployees = s.showEarningsToEmployees;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    _radiusCtrl.dispose();
    _otBufferCtrl.dispose();
    _graceCtrl.dispose();
    _latePenaltyCtrl.dispose();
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

  double _calcShiftHours(int startH, int startM, int endH, int endM) {
    final startMins = startH * 60 + startM;
    int endMins = endH * 60 + endM;
    if (endMins <= startMins) endMins += 24 * 60;
    return double.parse(((endMins - startMins) / 60.0).toStringAsFixed(2));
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

  Future<void> _captureCurrentStoreLocation() async {
    setState(() => _capturingGps = true);
    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        _toast(
          'Location permission denied. Allow GPS in browser settings.',
          isError: true,
        );
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      setState(() {
        _latCtrl.text = pos.latitude.toStringAsFixed(6);
        _lngCtrl.text = pos.longitude.toStringAsFixed(6);
      });
      _toast(
        'Captured GPS (±${pos.accuracy.toStringAsFixed(0)}m accuracy). Tap Save Settings!',
      );
    } catch (e) {
      _toast('Could not read GPS: $e', isError: true);
    } finally {
      if (mounted) setState(() => _capturingGps = false);
    }
  }

  Future<void> _saveSettings() async {
    if (!widget.isAdmin) return;
    setState(() => _saving = true);

    try {
      final activeType = widget.store.payrollType;
      String? pendingType = widget.store.pendingPayrollType;
      String? pendingEffMonth = widget.store.pendingPayrollEffectiveMonth;

      if (_selectedPayrollType != activeType) {
        pendingType = _selectedPayrollType;
        pendingEffMonth = PayrollService.nextMonthKey(DateTime.now());
      } else {
        pendingType = null;
        pendingEffMonth = null;
      }

      final updated = StoreModel(
        storeId: widget.store.storeId,
        storeCode: widget.store.storeCode,
        storeName: _nameCtrl.text.trim().isEmpty
            ? widget.store.storeName
            : _nameCtrl.text.trim(),
        address: _addressCtrl.text.trim(),
        ownerName: widget.store.ownerName,
        ownerUid: widget.store.ownerUid,
        contactNumber: widget.store.contactNumber,
        latitude: double.tryParse(_latCtrl.text) ?? widget.store.latitude,
        longitude: double.tryParse(_lngCtrl.text) ?? widget.store.longitude,
        geofenceRadiusMeters:
            (double.tryParse(_radiusCtrl.text) ?? 75.0).clamp(30.0, 300.0),
        autoCloseHour: _autoCloseHour,
        autoCloseMinute: _autoCloseMinute,
        otBufferMinutes:
            (int.tryParse(_otBufferCtrl.text) ?? 30).clamp(0, 180),
        defaultMonthlyGraceMinutes:
            (int.tryParse(_graceCtrl.text) ?? 180).clamp(0, 1440),
        latePenaltyPerDay:
            (double.tryParse(_latePenaltyCtrl.text) ?? 0.0).clamp(0.0, 10000.0),
        payrollType: activeType,
        pendingPayrollType: pendingType,
        pendingPayrollEffectiveMonth: pendingEffMonth,
        payrollDivisorMode: _divisorMode,
        defaultWeeklyPaidOffDay: _defaultWeeklyOff,
        allowManagerTransactions: _allowMgrTx,
        allowManagerPunchEdits: _allowMgrEdits,
        requireOvertimeApproval: _requireOtApproval,
        showEarningsToEmployees: _showEarningsToEmployees,
      );

      await _storeService.updateStoreSettings(updated);
      _toast(
        pendingType != null
            ? 'Settings saved! ${pendingType.toUpperCase()} payroll takes effect $pendingEffMonth-01.'
            : 'Store settings saved!',
      );
    } catch (e) {
      _toast('Save failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _downloadFullBackup() async {
    setState(() => _exportingBackup = true);
    try {
      final jsonStr =
          await _storeService.exportFullStoreBackupJson(widget.store.storeId);
      final dateStr = AttendanceService.formatDateKey(DateTime.now());
      downloadTextFile(
        content: jsonStr,
        filename: 'ShopRoll_${widget.store.storeCode}_Backup_$dateStr.json',
        mimeType: 'application/json;charset=utf-8',
      );
      _toast('Downloaded complete store backup (.JSON)!');
    } catch (e) {
      _toast('Backup export failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _exportingBackup = false);
    }
  }

  Widget _buildModeRulesPreview(String nextMonth) {
    final isHourly = _selectedPayrollType == 'hourly';
    final isScheduledSwitch = _selectedPayrollType != widget.store.payrollType;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isHourly ? const Color(0xFFEFF6FF) : const Color(0xFFE6F4F1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isHourly ? const Color(0xFFBFDBFE) : const Color(0xFFB7DFD7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isHourly
                    ? Icons.schedule_rounded
                    : Icons.calendar_month_rounded,
                size: 18,
                color: isHourly
                    ? const Color(0xFF1E3A8A)
                    : const Color(0xFF0B5E58),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isHourly
                      ? 'Hourly Mode Rules (Net Hours × Hourly Rate)'
                      : 'Monthly Fixed Mode Rules (Payable Days × Per-Day Rate)',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12.5,
                    color: isHourly
                        ? const Color(0xFF1E3A8A)
                        : const Color(0xFF0B5E58),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isHourly
                ? '• Base pay = Net worked hours (excluding breaks) + paid holidays/offs × shift hours.\n'
                    '• No late-day penalty (hourly pay already reflects actual hours).\n'
                    '• Missing punch-outs hold pay at 0h until edited by Admin/Manager.'
                : '• Base pay = (Present + 0.5×Half + Paid Offs + Holidays + Leaves) × (Monthly Base ÷ Divisor Days).\n'
                    '• Late penalty = Late occurrences after grace × ₹${_latePenaltyCtrl.text.trim().isEmpty ? "0" : _latePenaltyCtrl.text.trim()}/day.\n'
                    '• Past missing punch-outs auto-cap at scheduled shift close.',
            style: const TextStyle(fontSize: 11.5, height: 1.35),
          ),
          if (isScheduledSwitch) ...[
            const SizedBox(height: 6),
            Text(
              'Scheduled Transition: Current month finishes in ${widget.store.payrollType.toUpperCase()} mode; ${_selectedPayrollType.toUpperCase()} mode begins $nextMonth-01 once you tap Save Store Settings.',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Colors.deepOrange.shade800,
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nextMonth = PayrollService.nextMonthKey(DateTime.now());

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
        children: [
          _sectionCard(
            title: 'Store Geofence & GPS Location',
            icon: Icons.location_on_rounded,
            children: [
              TextField(
                controller: _nameCtrl,
                enabled: widget.isAdmin,
                decoration: const InputDecoration(
                  labelText: 'Store Name',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _addressCtrl,
                enabled: widget.isAdmin,
                decoration: const InputDecoration(
                  labelText: 'Store Address',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _latCtrl,
                      enabled: widget.isAdmin,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Latitude',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _lngCtrl,
                      enabled: widget.isAdmin,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Longitude',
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
                      controller: _radiusCtrl,
                      enabled: widget.isAdmin,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Allowed Radius (30–300m)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  if (widget.isAdmin) ...[
                    const SizedBox(width: 10),
                    FilledButton.tonalIcon(
                      onPressed:
                          _capturingGps ? null : _captureCurrentStoreLocation,
                      icon: const Icon(Icons.my_location_rounded, size: 18),
                      label: Text(_capturingGps ? 'Reading...' : 'Use Store GPS'),
                    ),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          _sectionCard(
            title: 'Attendance & Payroll Rules',
            icon: Icons.rule_rounded,
            children: [
              DropdownButtonFormField<String>(
                value: _selectedPayrollType,
                decoration: const InputDecoration(
                  labelText: 'Payroll Calculation System',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'monthly',
                    child: Text('Monthly Fixed Salary (Day-Based + Shortfall)'),
                  ),
                  DropdownMenuItem(
                    value: 'hourly',
                    child: Text('Hourly Payroll System (Paid Per Net Hour)'),
                  ),
                ],
                onChanged: widget.isAdmin
                    ? (v) {
                        if (v != null) setState(() => _selectedPayrollType = v);
                      }
                    : null,
              ),
              const SizedBox(height: 10),
              _buildModeRulesPreview(nextMonth),
              const SizedBox(height: 10),
              Row(
                children: [
                  if (_selectedPayrollType == 'monthly') ...[
                    Expanded(
                      child: TextField(
                        controller: _graceCtrl,
                        enabled: widget.isAdmin,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Monthly Shortfall Grace (mins)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: TextField(
                      controller: _otBufferCtrl,
                      enabled: widget.isAdmin,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'OT Start Buffer (mins)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              if (_selectedPayrollType == 'monthly') ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _latePenaltyCtrl,
                  enabled: widget.isAdmin,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Late Penalty per Late Day (₹, default 0)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _divisorMode,
                decoration: const InputDecoration(
                  labelText: 'Daily / Hourly Base Divisor Formula',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'fixed_30',
                    child: Text('Fixed 30 Days (Salary ÷ 30)'),
                  ),
                  DropdownMenuItem(
                    value: 'calendar_days',
                    child: Text('Actual Calendar Days (28/30/31)'),
                  ),
                  DropdownMenuItem(
                    value: 'working_days',
                    child: Text('Working Days Only (Excludes Offs)'),
                  ),
                ],
                onChanged: widget.isAdmin
                    ? (v) {
                        if (v != null) setState(() => _divisorMode = v);
                      }
                    : null,
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                value: _defaultWeeklyOff,
                decoration: const InputDecoration(
                  labelText: 'Default Weekly Paid Off Day',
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
                onChanged: widget.isAdmin
                    ? (v) {
                        if (v != null) setState(() => _defaultWeeklyOff = v);
                      }
                    : null,
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Show Earnings Watch to Employees'),
                subtitle: const Text(
                  'When OFF, staff only see Present, Absent, Half Days, Break, Late & Early Leave minutes',
                  style: TextStyle(fontSize: 12),
                ),
                value: _showEarningsToEmployees,
                onChanged: widget.isAdmin
                    ? (v) => setState(() => _showEarningsToEmployees = v)
                    : null,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Require Approval for Overtime'),
                subtitle: const Text(
                  'Queue extra hours in the Notification Bell so Admin/Manager can approve or adjust minutes before paying',
                  style: TextStyle(fontSize: 12),
                ),
                value: _requireOtApproval,
                onChanged: widget.isAdmin
                    ? (v) => setState(() => _requireOtApproval = v)
                    : null,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Allow Managers to Log Advances & Bonuses'),
                value: _allowMgrTx,
                onChanged: widget.isAdmin
                    ? (v) => setState(() => _allowMgrTx = v)
                    : null,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Allow Managers to Edit Staff Punches'),
                value: _allowMgrEdits,
                onChanged: widget.isAdmin
                    ? (v) => setState(() => _allowMgrEdits = v)
                    : null,
              ),
              if (widget.isAdmin) ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: _saving ? null : _saveSettings,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                  icon: const Icon(Icons.save_rounded),
                  label: Text(_saving ? 'Saving...' : 'Save Store Settings'),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          HolidayCalendarCard(store: widget.store),
          const SizedBox(height: 12),
          _buildShiftsSection(),
          if (widget.isAdmin) ...[
            const SizedBox(height: 12),
            _buildBackupAndResetSection(),
          ],
        ],
      ),
    );
  }

  Widget _buildShiftsSection() {
    return StreamBuilder<List<ShiftModel>>(
      stream: _storeService.streamShifts(widget.store.storeId),
      builder: (context, snap) {
        final shifts = snap.data ?? const <ShiftModel>[];
        return _sectionCard(
          title: 'Store Shifts (${shifts.length})',
          icon: Icons.access_time_filled_rounded,
          trailing: widget.isAdmin
              ? TextButton.icon(
                  onPressed: () => _openShiftDialog(null),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add Shift'),
                )
              : null,
          children: [
            if (shifts.isEmpty)
              const Text(
                'No shifts configured yet.',
                style: TextStyle(color: Colors.black54),
              ),
            for (final s in shifts)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  s.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${s.formattedWindow} • Duration: ${_calcShiftHours(s.startHour, s.startMinute, s.endHour, s.endMinute).toStringAsFixed(1)}h • Daily Grace: ${s.dailyGraceMinutes}m',
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: widget.isAdmin
                    ? IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        onPressed: () => _openShiftDialog(s),
                      )
                    : null,
              ),
          ],
        );
      },
    );
  }

  Widget _buildBackupAndResetSection() {
    return _sectionCard(
      title: 'Cloud Backup & Go-Live Reset',
      icon: Icons.cloud_download_outlined,
      children: [
        const Text(
          'Download a full JSON archive of your store settings, staff profiles, attendance records, and payroll snapshots for Google Drive safekeeping.',
          style: TextStyle(fontSize: 12, color: Colors.black87),
        ),
        const SizedBox(height: 10),
        FilledButton.tonalIcon(
          onPressed: _exportingBackup ? null : _downloadFullBackup,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
          icon: const Icon(Icons.download_rounded, size: 18),
          label: Text(
            _exportingBackup
                ? 'Preparing Backup...'
                : 'Download Full Store Backup (.JSON)',
          ),
        ),
        const Divider(height: 24),
        const Text(
          'Finished testing? Clear all attendance logs, advances, shop overrides, and test accounts to start fresh on Day 1.',
          style: TextStyle(fontSize: 12, color: Colors.black87),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(46),
            foregroundColor: Colors.red.shade700,
            side: BorderSide(color: Colors.red.shade300),
          ),
          onPressed: _openResetConfirmDialog,
          icon: const Icon(Icons.cleaning_services_rounded, size: 18),
          label: const Text('Reset Test Data for Fresh Launch'),
        ),
      ],
    );
  }

  void _openResetConfirmDialog() {
    final confirmCtrl = TextEditingController();
    bool deleteTestUsers = true;
    bool resetting = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Reset Store Data for Fresh Launch?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This permanently clears all attendance punches, advances/bonuses, shop timing overrides, and locked payroll snapshots.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: deleteTestUsers,
                title: const Text(
                  'Also delete all TEST staff accounts',
                  style: TextStyle(fontSize: 13),
                ),
                onChanged: (v) =>
                    setDialogState(() => deleteTestUsers = v ?? true),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: confirmCtrl,
                onChanged: (_) => setDialogState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Type RESET to confirm',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
              onPressed: (confirmCtrl.text.trim() != 'RESET' || resetting)
                  ? null
                  : () async {
                      setDialogState(() => resetting = true);
                      await _storeService.resetStoreDataForGoLive(
                        storeId: widget.store.storeId,
                        deleteTestUsers: deleteTestUsers,
                      );
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                      _toast('All test data cleared! Store is ready for Day 1.');
                    },
              child: Text(resetting ? 'Resetting...' : 'Wipe & Start Fresh'),
            ),
          ],
        ),
      ),
    );
  }

  void _openShiftDialog(ShiftModel? existing) {
    final nameCtrl =
        TextEditingController(text: existing?.name ?? 'Morning / Floor Shift');
    int startH = existing?.startHour ?? 10;
    int startM = existing?.startMinute ?? 0;
    int endH = existing?.endHour ?? 21;
    int endM = existing?.endMinute ?? 0;
    final graceCtrl = TextEditingController(
      text: (existing?.dailyGraceMinutes ?? 0).toString(),
    );

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final autoHours = _calcShiftHours(startH, startM, endH, endM);
          return AlertDialog(
            title: Row(
              children: [
                Expanded(
                  child: Text(existing == null ? 'Add New Shift' : 'Edit Shift'),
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
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Shift Name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final picked = await _pickTime24(
                              ctx,
                              TimeOfDay(hour: startH, minute: startM),
                            );
                            if (picked != null) {
                              setDialogState(() {
                                startH = picked.hour;
                                startM = picked.minute;
                              });
                            }
                          },
                          child: Text(
                            'Start: ${startH.toString().padLeft(2, '0')}:${startM.toString().padLeft(2, '0')}',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final picked = await _pickTime24(
                              ctx,
                              TimeOfDay(hour: endH, minute: endM),
                            );
                            if (picked != null) {
                              setDialogState(() {
                                endH = picked.hour;
                                endM = picked.minute;
                              });
                            }
                          },
                          child: Text(
                            'End: ${endH.toString().padLeft(2, '0')}:${endM.toString().padLeft(2, '0')}',
                          ),
                        ),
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
                      'Auto-Calculated Shift Duration: ${autoHours.toStringAsFixed(2)} hours',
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
                    controller: graceCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText:
                          'Daily Grace Buffer (mins — set 0 for monthly pool only)',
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
                  final id = existing?.shiftId ??
                      'shift_${DateTime.now().millisecondsSinceEpoch}';
                  final shift = ShiftModel(
                    shiftId: id,
                    name: nameCtrl.text.trim().isEmpty
                        ? 'Store Shift'
                        : nameCtrl.text.trim(),
                    startHour: startH,
                    startMinute: startM,
                    endHour: endH,
                    endMinute: endM,
                    dailyGraceMinutes:
                        (int.tryParse(graceCtrl.text) ?? 0).clamp(0, 120),
                    minHalfDayHours:
                        double.parse((autoHours * 0.5).toStringAsFixed(2)),
                    minFullDayHours: autoHours,
                  );
                  await _storeService.saveShift(widget.store.storeId, shift);
                  if (!ctx.mounted) return;
                  Navigator.of(ctx).pop();
                  _toast('Shift saved (${autoHours.toStringAsFixed(1)} hrs)!');
                },
                child: const Text('Save Shift'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    Widget? trailing,
    required List<Widget> children,
  }) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFDCE5E2)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: const Color(0xFF0B5E58), size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (trailing != null) trailing,
              ],
            ),
            const Divider(height: 20),
            ...children,
          ],
        ),
      ),
    );
  }
}
