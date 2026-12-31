import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
import '../services/attendance_service.dart';
import '../services/locale_service.dart';
import '../services/store_service.dart';
import '../services/web_download.dart';
import '../widgets/store_settings_sheets.dart';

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
  static const Color _teal = Color(0xFF0B5E58);
  static const Color _navy = Color(0xFF1E3A5F);
  static const Color _surfaceBorder = Color(0xFFD6E2DF);

  final StoreService _storeService = StoreService();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _latCtrl;
  late final TextEditingController _lngCtrl;
  late final TextEditingController _radiusCtrl;
  late final TextEditingController _otBufferCtrl;
  late final TextEditingController _graceCtrl;
  late final TextEditingController _minDaysGraceCtrl;
  late final TextEditingController _streakDaysCtrl;
  late final TextEditingController _rewardValCtrl;
  late final TextEditingController _extraMultCtrl;

  late String _divisorMode;
  late int _defaultWeeklyOff;
  late bool _deductExcessGraceOnLock;
  late bool _punctualityEnabled;
  late String _punctualityMode;
  late bool _allowMgrTx;
  late bool _allowMgrEdits;
  late bool _requireOtApproval;
  late bool _showEarningsToEmployees;
  late bool _allowManagerOthersPayroll;

  bool _capturingGps = false;
  bool _saving = false;
  bool _exportingBackup = false;

  String _tr(String en, String hi) => appLocaleController.tr(en, hi);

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
    _minDaysGraceCtrl =
        TextEditingController(text: s.minDaysForFullGracePool.toString());
    _streakDaysCtrl =
        TextEditingController(text: s.punctualityStreakDays.toString());
    _rewardValCtrl =
        TextEditingController(text: s.punctualityRewardValue.toStringAsFixed(0));
    _extraMultCtrl =
        TextEditingController(text: s.extraPayMultiplier.toStringAsFixed(1));
    _divisorMode = s.payrollDivisorMode;
    _defaultWeeklyOff = s.defaultWeeklyPaidOffDay;
    _deductExcessGraceOnLock = s.deductExcessGraceOnLock;
    _punctualityEnabled = s.punctualityRewardEnabled;
    _punctualityMode = (s.punctualityRewardMode == 'inr_per_day')
        ? 'inr_per_day'
        : 'grace_minutes';
    _allowMgrTx = s.allowManagerTransactions;
    _allowMgrEdits = s.allowManagerPunchEdits;
    _requireOtApproval = s.requireOvertimeApproval;
    _showEarningsToEmployees = s.showEarningsToEmployees;
    _allowManagerOthersPayroll = s.allowManagerOthersPayroll;
  }

  @override
  void dispose() {
    for (final c in [
      _nameCtrl,
      _addressCtrl,
      _latCtrl,
      _lngCtrl,
      _radiusCtrl,
      _otBufferCtrl,
      _graceCtrl,
      _minDaysGraceCtrl,
      _streakDaysCtrl,
      _rewardValCtrl,
      _extraMultCtrl,
    ]) {
      c.dispose();
    }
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
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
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
    if (!widget.isAdmin || _saving) return;
    setState(() => _saving = true);
    try {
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
        autoCloseHour: widget.store.autoCloseHour,
        autoCloseMinute: widget.store.autoCloseMinute,
        otBufferMinutes:
            (int.tryParse(_otBufferCtrl.text) ?? 30).clamp(0, 180),
        defaultMonthlyGraceMinutes:
            (int.tryParse(_graceCtrl.text) ?? 180).clamp(0, 1440),
        minDaysForFullGracePool:
            (int.tryParse(_minDaysGraceCtrl.text) ?? 22).clamp(1, 31),
        deductExcessGraceOnLock: _deductExcessGraceOnLock,
        punctualityRewardEnabled: _punctualityEnabled,
        punctualityRewardMode: _punctualityEnabled ? _punctualityMode : 'none',
        punctualityStreakDays:
            (int.tryParse(_streakDaysCtrl.text) ?? 7).clamp(1, 31),
        punctualityRewardValue:
            (double.tryParse(_rewardValCtrl.text) ?? 30.0).clamp(0.0, 100000.0),
        extraPayMultiplier:
            (double.tryParse(_extraMultCtrl.text) ?? 1.0).clamp(0.5, 3.0),
        payrollDivisorMode: _divisorMode,
        defaultWeeklyPaidOffDay: _defaultWeeklyOff,
        allowManagerTransactions: _allowMgrTx,
        allowManagerPunchEdits: _allowMgrEdits,
        requireOvertimeApproval: _requireOtApproval,
        showEarningsToEmployees: _showEarningsToEmployees,
        allowManagerOthersPayroll: _allowManagerOthersPayroll,
      );

      await _storeService.updateStoreSettings(updated);
      _toast(_tr('Store settings saved!', 'स्टोर सेटिंग्स सेव हो गईं!'));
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

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale>(
      valueListenable: appLocaleController,
      builder: (context, locale, _) {
        return Scaffold(
          backgroundColor: Colors.transparent,
          bottomNavigationBar: widget.isAdmin
              ? SafeArea(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(top: BorderSide(color: _surfaceBorder)),
                    ),
                    child: FilledButton.icon(
                      onPressed: _saving ? null : _saveSettings,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                      ),
                      icon: const Icon(Icons.save_rounded),
                      label: Text(_saving
                          ? _tr('Saving...', 'सेव हो रहा है...')
                          : _tr('Save Settings', 'सेटिंग्स सेव करें')),
                    ),
                  ),
                )
              : null,
          body: ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            children: [
              _buildHeroBanner(),
              const SizedBox(height: 12),
              _buildHolidayLauncherCard(),
              const SizedBox(height: 12),
              _sectionCard(
                title: _tr('Monthly Payroll & Grace Rules',
                    'मासिक वेतन और ग्रेस नियम'),
                icon: Icons.rule_rounded,
                accentColor: _teal,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE6F4F1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFB7DFD7)),
                    ),
                    child: Text(
                      _tr(
                        'Unified Monthly Fixed Salary: Day thresholds (Full/Half) live on each Shift. Grace minutes unlock once staff complete the minimum present days below (Half day = 0.5).',
                        'मासिक निश्चित वेतन: फुल/हाफ़ डे नियम शिफ़्ट में हैं। ग्रेस मिनट तय हाज़िरी (आधा दिन = 0.5) के बाद खुलते हैं।',
                      ),
                      style: const TextStyle(
                          fontSize: 12, height: 1.35, color: _teal),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _graceCtrl,
                          enabled: widget.isAdmin,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          decoration: InputDecoration(
                            labelText: _tr('Monthly Grace Pool (mins)',
                                'मासिक ग्रेस पूल (मिनट)'),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _minDaysGraceCtrl,
                          enabled: widget.isAdmin,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          decoration: InputDecoration(
                            labelText: _tr('Min Days for Grace Pool',
                                'ग्रेस पूल के लिए न्यूनतम दिन'),
                            helperText: _tr('Half day = 0.5 day',
                                'आधा दिन = 0.5 दिन'),
                            border: const OutlineInputBorder(),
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
                          controller: _otBufferCtrl,
                          enabled: widget.isAdmin,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          decoration: InputDecoration(
                            labelText: _tr('OT Start Buffer (mins)',
                                'OT बफ़र (मिनट)'),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _extraMultCtrl,
                          enabled: widget.isAdmin,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: _tr('Off-Day Multiplier (1.0x)',
                                'छुट्टी गुणांक (1.0x)'),
                            border: const OutlineInputBorder(),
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
                          isExpanded: true,
                          value: _divisorMode,
                          decoration: InputDecoration(
                            labelText: _tr('Salary Divisor Formula',
                                'वेतन विभाजक सूत्र'),
                            border: const OutlineInputBorder(),
                          ),
                          items: [
                            DropdownMenuItem(
                              value: 'fixed_30',
                              child: Text(_tr('Fixed 30 Days (÷ 30)',
                                  'निश्चित 30 दिन (÷ 30)')),
                            ),
                            DropdownMenuItem(
                              value: 'calendar_days',
                              child: Text(_tr('Calendar Days', 'कैलेंडर दिन')),
                            ),
                            DropdownMenuItem(
                              value: 'working_days',
                              child: Text(_tr('Working Days Only',
                                  'केवल कार्यदिवस')),
                            ),
                          ],
                          onChanged: widget.isAdmin
                              ? (v) {
                                  if (v != null) {
                                    setState(() => _divisorMode = v);
                                  }
                                }
                              : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          isExpanded: true,
                          value: _defaultWeeklyOff,
                          decoration: InputDecoration(
                            labelText: _tr('Default Weekly Off',
                                'साप्ताहिक छुट्टी'),
                            border: const OutlineInputBorder(),
                          ),
                          items: [
                            DropdownMenuItem(
                                value: 7, child: Text(_tr('Sunday', 'रविवार'))),
                            DropdownMenuItem(
                                value: 1, child: Text(_tr('Monday', 'सोमवार'))),
                            DropdownMenuItem(
                                value: 2,
                                child: Text(_tr('Tuesday', 'मंगलवार'))),
                            DropdownMenuItem(
                                value: 3,
                                child: Text(_tr('Wednesday', 'बुधवार'))),
                            DropdownMenuItem(
                                value: 4,
                                child: Text(_tr('Thursday', 'गुरुवार'))),
                            DropdownMenuItem(
                                value: 5, child: Text(_tr('Friday', 'शुक्रवार'))),
                            DropdownMenuItem(
                                value: 6,
                                child: Text(_tr('Saturday', 'शनिवार'))),
                            DropdownMenuItem(
                                value: 0, child: Text(_tr('None', 'कोई नहीं'))),
                          ],
                          onChanged: widget.isAdmin
                              ? (v) {
                                  if (v != null) {
                                    setState(() => _defaultWeeklyOff = v);
                                  }
                                }
                              : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeTrackColor: _teal,
                    title: Text(_tr('Deduct Excess Grace Minutes on Lock',
                        'लॉक पर अतिरिक्त ग्रेस मिनट कटौती')),
                    subtitle: Text(
                      _tr(
                        'Applies minute deduction above pool only when the month is locked',
                        'केवल महीना लॉक होने पर कटौती लागू होती है',
                      ),
                      style: const TextStyle(fontSize: 12),
                    ),
                    value: _deductExcessGraceOnLock,
                    onChanged: widget.isAdmin
                        ? (v) => setState(() => _deductExcessGraceOnLock = v)
                        : null,
                  ),
                  const Divider(height: 18),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeTrackColor: _teal,
                    title: Text(_tr('On-Time Milestone Bonus',
                        'समय पर आने का बोनस')),
                    value: _punctualityEnabled,
                    onChanged: widget.isAdmin
                        ? (v) => setState(() => _punctualityEnabled = v)
                        : null,
                  ),
                  if (_punctualityEnabled) ...[
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      value: _punctualityMode,
                      decoration: const InputDecoration(
                        labelText: 'Milestone Reward Type',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'grace_minutes',
                          child: Text('Bonus Grace Minutes (Live Pool)'),
                        ),
                        DropdownMenuItem(
                          value: 'inr_per_day',
                          child: Text('Per-Day INR Bonus (Live Payout)'),
                        ),
                      ],
                      onChanged: widget.isAdmin
                          ? (v) {
                              if (v != null) {
                                setState(() => _punctualityMode = v);
                              }
                            }
                          : null,
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _streakDaysCtrl,
                            enabled: widget.isAdmin,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly
                            ],
                            decoration: const InputDecoration(
                              labelText: 'On-Time Days (n)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _rewardValCtrl,
                            enabled: widget.isAdmin,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly
                            ],
                            decoration: InputDecoration(
                              labelText: _punctualityMode == 'inr_per_day'
                                  ? 'Bonus ₹ / day'
                                  : 'Bonus Grace (mins)',
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const Divider(height: 18),
                  for (final item in [
                    (
                      title: _tr('Show Earnings Watch to Employees',
                          'कर्मचारियों को वेतन सारांश दिखाएं'),
                      subtitle: null,
                      value: _showEarningsToEmployees,
                      onChanged: (bool v) =>
                          setState(() => _showEarningsToEmployees = v),
                    ),
                    (
                      title: _tr(
                          'Allow Managers to View Other Staff Payroll',
                          'मैनेजर को अन्य स्टाफ़ का पेरोल देखने दें'),
                      subtitle: _tr(
                        'When off, managers only see their own payslip',
                        'बंद होने पर मैनेजर केवल अपना वेतन देख सकते हैं',
                      ),
                      value: _allowManagerOthersPayroll,
                      onChanged: (bool v) =>
                          setState(() => _allowManagerOthersPayroll = v),
                    ),
                    (
                      title: _tr('Require Approval for Overtime',
                          'ओवरटाइम के लिए मंज़ूरी ज़रूरी'),
                      subtitle: null,
                      value: _requireOtApproval,
                      onChanged: (bool v) =>
                          setState(() => _requireOtApproval = v),
                    ),
                    (
                      title: _tr('Allow Managers to Log Advances & Bonuses',
                          'मैनेजर को एडवांस/बोनस दर्ज करने दें'),
                      subtitle: null,
                      value: _allowMgrTx,
                      onChanged: (bool v) => setState(() => _allowMgrTx = v),
                    ),
                    (
                      title: _tr('Allow Managers to Edit Staff Punches',
                          'मैनेजर को हाज़िरी बदलने दें'),
                      subtitle: null,
                      value: _allowMgrEdits,
                      onChanged: (bool v) => setState(() => _allowMgrEdits = v),
                    ),
                  ])
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeTrackColor: _teal,
                      title: Text(item.title),
                      subtitle: item.subtitle != null
                          ? Text(item.subtitle!,
                              style: const TextStyle(fontSize: 12))
                          : null,
                      value: item.value,
                      onChanged: widget.isAdmin ? item.onChanged : null,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _buildShiftsSection(),
              const SizedBox(height: 12),
              _sectionCard(
                title: _tr('Store Geofence & GPS Location',
                    'स्टोर GPS और लोकेशन'),
                icon: Icons.location_on_rounded,
                accentColor: _navy,
                children: [
                  TextField(
                    controller: _nameCtrl,
                    enabled: widget.isAdmin,
                    decoration: InputDecoration(
                      labelText: _tr('Store Name', 'स्टोर का नाम'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _addressCtrl,
                    enabled: widget.isAdmin,
                    decoration: InputDecoration(
                      labelText: _tr('Store Address', 'पता'),
                      border: const OutlineInputBorder(),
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
                          decoration: InputDecoration(
                            labelText: _tr('Allowed Radius (30–300m)',
                                'सीमा (30–300m)'),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      if (widget.isAdmin) ...[
                        const SizedBox(width: 10),
                        FilledButton.tonalIcon(
                          onPressed: _capturingGps
                              ? null
                              : _captureCurrentStoreLocation,
                          icon: const Icon(Icons.my_location_rounded, size: 18),
                          label: Text(_capturingGps
                              ? _tr('Reading...', 'पढ़ रहा है...')
                              : _tr('Use Store GPS', 'GPS लें')),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
              if (widget.isAdmin) ...[
                const SizedBox(height: 12),
                _buildBackupAndResetSection(),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeroBanner() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_teal, _navy],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: _teal.withValues(alpha: 0.14),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.storefront_rounded,
                color: Colors.white, size: 26),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.store.storeName,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 2),
                Text(
                  'Code: ${widget.store.storeCode} • Grace ${widget.store.defaultMonthlyGraceMinutes}m (${widget.store.minDaysForFullGracePool}d min)',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHolidayLauncherCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border(
          left: const BorderSide(color: Color(0xFFD97706), width: 4),
          top: const BorderSide(color: _surfaceBorder),
          right: const BorderSide(color: _surfaceBorder),
          bottom: const BorderSide(color: _surfaceBorder),
        ),
      ),
      child: ListTile(
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: const Color(0xFFFEF3C7),
          foregroundColor: const Color(0xFFB45309),
          child: const Icon(Icons.calendar_month_rounded),
        ),
        title: Text(
          _tr('Holidays & Custom Store Hours', 'छुट्टियां और विशेष समय'),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
        ),
        subtitle: Text(
          _tr(
            'Mark festival paid holidays, late openings, or early closings in full-screen calendar',
            'त्योहार की छुट्टी या बदला समय कैलेंडर में देखें',
          ),
          style: const TextStyle(fontSize: 12),
        ),
        trailing: FilledButton.tonalIcon(
          onPressed: () => StoreSettingsSheets.showHolidayCalendar(
            context: context,
            store: widget.store,
          ),
          icon: const Icon(Icons.open_in_new_rounded, size: 16),
          label: Text(_tr('Open', 'खोलें')),
        ),
        onTap: () => StoreSettingsSheets.showHolidayCalendar(
          context: context,
          store: widget.store,
        ),
      ),
    );
  }

  Widget _buildShiftsSection() {
    return StreamBuilder<List<ShiftModel>>(
      stream: _storeService.streamShifts(widget.store.storeId),
      builder: (context, snap) {
        final shifts = snap.data ?? const <ShiftModel>[];
        return _sectionCard(
          title: '${_tr("Store Shifts", "स्टोर शिफ़्ट")} (${shifts.length})',
          icon: Icons.access_time_filled_rounded,
          accentColor: const Color(0xFF6D28D9),
          trailing: widget.isAdmin
              ? FilledButton.tonalIcon(
                  onPressed: () => StoreSettingsSheets.showShiftEditor(
                    context: context,
                    store: widget.store,
                    storeService: _storeService,
                    existing: null,
                    onToast: _toast,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(_tr('Add Shift', 'शिफ़्ट जोड़ें')),
                )
              : null,
          children: [
            if (shifts.isEmpty)
              Text(
                _tr('No shifts configured yet.', 'अभी कोई शिफ़्ट नहीं है।'),
                style: const TextStyle(color: Colors.black54),
              ),
            for (final s in shifts)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF6FAF9),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _surfaceBorder),
                ),
                child: ListTile(
                  title: Text(
                    s.name,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  subtitle: Text(
                    '${s.formattedWindow} • Full ≥ ${s.minFullDayHours}h • Half ≥ ${s.minHalfDayHours}h • Grace ${s.dailyGraceMinutes}m',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: widget.isAdmin
                      ? IconButton(
                          icon: const Icon(Icons.edit_outlined,
                              size: 20, color: _teal),
                          onPressed: () => StoreSettingsSheets.showShiftEditor(
                            context: context,
                            store: widget.store,
                            storeService: _storeService,
                            existing: s,
                            onToast: _toast,
                          ),
                        )
                      : null,
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildBackupAndResetSection() {
    return _sectionCard(
      title: _tr('Cloud Backup & Go-Live Reset', 'बैकअप और रीसेट'),
      icon: Icons.cloud_download_outlined,
      accentColor: const Color(0xFFB91C1C),
      children: [
        FilledButton.tonalIcon(
          onPressed: _exportingBackup ? null : _downloadFullBackup,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
          icon: const Icon(Icons.download_rounded, size: 18),
          label: Text(
            _exportingBackup
                ? _tr('Preparing Backup...', 'बैकअप बन रहा है...')
                : _tr('Download Full Store Backup (.JSON)',
                    'पूरा बैकअप डाउनलोड करें (.JSON)'),
          ),
        ),
        const Divider(height: 24),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(46),
            foregroundColor: Colors.red.shade700,
            side: BorderSide(color: Colors.red.shade300),
          ),
          onPressed: () => StoreSettingsSheets.showResetConfirm(
            context: context,
            store: widget.store,
            storeService: _storeService,
            onToast: _toast,
          ),
          icon: const Icon(Icons.cleaning_services_rounded, size: 18),
          label: Text(_tr('Reset Test Data for Fresh Launch',
              'नए आरंभ के लिए टेस्ट डेटा मिटाएं')),
        ),
      ],
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required Color accentColor,
    Widget? trailing,
    required List<Widget> children,
  }) {
    return Container(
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
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: accentColor, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold),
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
