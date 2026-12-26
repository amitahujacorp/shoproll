import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import '../models/shift_model.dart';
import '../models/store_model.dart';
import '../services/attendance_service.dart';
import '../services/locale_service.dart';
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
  static const Color _teal = Color(0xFF0B5E58);
  static const Color _navy = Color(0xFF1E3A5F);
  static const Color _surfaceBorder = Color(0xFFD6E2DF);

  final StoreService _storeService = StoreService();

  late TextEditingController _nameCtrl;
  late TextEditingController _addressCtrl;
  late TextEditingController _latCtrl;
  late TextEditingController _lngCtrl;
  late TextEditingController _radiusCtrl;
  late TextEditingController _otBufferCtrl;
  late TextEditingController _graceCtrl;
  late TextEditingController _minDaysGraceCtrl;
  late TextEditingController _streakDaysCtrl;
  late TextEditingController _rewardValCtrl;
  late TextEditingController _extraMultCtrl;

  late String _divisorMode;
  late int _defaultWeeklyOff;
  late bool _deductExcessGraceOnLock;
  late bool _punctualityEnabled;
  late String _punctualityMode;
  late bool _allowMgrTx;
  late bool _allowMgrEdits;
  late bool _requireOtApproval;
  late bool _showEarningsToEmployees;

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
    _minDaysGraceCtrl.dispose();
    _streakDaysCtrl.dispose();
    _rewardValCtrl.dispose();
    _extraMultCtrl.dispose();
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
    if (!widget.isAdmin || _saving) return;
    setState(() => _saving = true);

    try {
      final streakDays =
          (int.tryParse(_streakDaysCtrl.text) ?? 7).clamp(1, 31);
      final rewardVal =
          (double.tryParse(_rewardValCtrl.text) ?? 30.0).clamp(0.0, 100000.0);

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
        punctualityStreakDays: streakDays,
        punctualityRewardValue: rewardVal,
        extraPayMultiplier:
            (double.tryParse(_extraMultCtrl.text) ?? 1.0).clamp(0.5, 3.0),
        payrollDivisorMode: _divisorMode,
        defaultWeeklyPaidOffDay: _defaultWeeklyOff,
        allowManagerTransactions: _allowMgrTx,
        allowManagerPunchEdits: _allowMgrEdits,
        requireOvertimeApproval: _requireOtApproval,
        showEarningsToEmployees: _showEarningsToEmployees,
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

  void _openHolidayCalendarSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFFF6FAF9),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        minChildSize: 0.55,
        maxChildSize: 0.95,
        builder: (ctx, scrollCtrl) => Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: Colors.black26,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Row(
                children: [
                  const Icon(Icons.event_note_rounded, color: _teal),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _tr('Holidays & Custom Store Hours',
                          'छुट्टियां और विशेष समय'),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: _navy,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: SingleChildScrollView(
                  controller: scrollCtrl,
                  child: HolidayCalendarCard(store: widget.store),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale>(
      valueListenable: appLocaleController,
      builder: (context, locale, _) {
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: widget.isAdmin
              ? FloatingActionButton.extended(
                  backgroundColor: _teal,
                  foregroundColor: Colors.white,
                  onPressed: _saving ? null : _saveSettings,
                  icon: const Icon(Icons.save_rounded),
                  label: Text(_saving
                      ? _tr('Saving...', 'सेव हो रहा है...')
                      : _tr('Save Settings', 'सेटिंग्स सेव करें')),
                )
              : null,
          body: ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 92),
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
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeTrackColor: _teal,
                    title: Text(_tr('Show Earnings Watch to Employees',
                        'कर्मचारियों को वेतन सारांश दिखाएं')),
                    value: _showEarningsToEmployees,
                    onChanged: widget.isAdmin
                        ? (v) => setState(() => _showEarningsToEmployees = v)
                        : null,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeTrackColor: _teal,
                    title: Text(_tr('Require Approval for Overtime',
                        'ओवरटाइम के लिए मंज़ूरी ज़रूरी')),
                    value: _requireOtApproval,
                    onChanged: widget.isAdmin
                        ? (v) => setState(() => _requireOtApproval = v)
                        : null,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeTrackColor: _teal,
                    title: Text(_tr('Allow Managers to Log Advances & Bonuses',
                        'मैनेजर को एडवांस/बोनस दर्ज करने दें')),
                    value: _allowMgrTx,
                    onChanged: widget.isAdmin
                        ? (v) => setState(() => _allowMgrTx = v)
                        : null,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeTrackColor: _teal,
                    title: Text(_tr('Allow Managers to Edit Staff Punches',
                        'मैनेजर को हाज़िरी बदलने दें')),
                    value: _allowMgrEdits,
                    onChanged: widget.isAdmin
                        ? (v) => setState(() => _allowMgrEdits = v)
                        : null,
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
            child: const Icon(
              Icons.storefront_rounded,
              color: Colors.white,
              size: 26,
            ),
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
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Code: ${widget.store.storeCode} • Grace ${widget.store.defaultMonthlyGraceMinutes}m (${widget.store.minDaysForFullGracePool}d min)',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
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
          onPressed: _openHolidayCalendarSheet,
          icon: const Icon(Icons.open_in_new_rounded, size: 16),
          label: Text(_tr('Open', 'खोलें')),
        ),
        onTap: _openHolidayCalendarSheet,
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
                  onPressed: () => _openShiftDialog(null),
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
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    '${s.formattedWindow} • Full ≥ ${s.minFullDayHours}h • Half ≥ ${s.minHalfDayHours}h • Grace ${s.dailyGraceMinutes}m',
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: widget.isAdmin
                      ? IconButton(
                          icon: const Icon(Icons.edit_outlined,
                              size: 20, color: _teal),
                          onPressed: () => _openShiftDialog(s),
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
          onPressed: _openResetConfirmDialog,
          icon: const Icon(Icons.cleaning_services_rounded, size: 18),
          label: Text(_tr('Reset Test Data for Fresh Launch',
              'नए आरंभ के लिए टेस्ट डेटा मिटाएं')),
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
    final fullHrsCtrl = TextEditingController(
      text: (existing?.minFullDayHours ?? 9.5).toString(),
    );
    final halfHrsCtrl = TextEditingController(
      text: (existing?.minHalfDayHours ?? 4.5).toString(),
    );

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final startMins = startH * 60 + startM;
          int endMins = endH * 60 + endM;
          if (endMins <= startMins) endMins += 24 * 60;
          final autoHours =
              double.parse(((endMins - startMins) / 60.0).toStringAsFixed(2));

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
                  Text(
                    'Window Duration: ${autoHours.toStringAsFixed(2)} hrs',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: fullHrsCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Full Day Min (h)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: halfHrsCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Half Day Min (h)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: graceCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Morning Grace (mins)',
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
                    minFullDayHours:
                        (double.tryParse(fullHrsCtrl.text) ?? 9.5)
                            .clamp(1.0, 24.0),
                    minHalfDayHours:
                        (double.tryParse(halfHrsCtrl.text) ?? 4.5)
                            .clamp(0.5, 24.0),
                  );
                  await _storeService.saveShift(widget.store.storeId, shift);
                  if (!ctx.mounted) return;
                  Navigator.of(ctx).pop();
                  _toast('Shift saved!');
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
