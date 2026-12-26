import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'data/release_log_data.dart';
import 'firebase_options.dart';
import 'models/attendance_model.dart';
import 'models/employee_model.dart';
import 'models/store_model.dart';
import 'screens/auth_screen.dart';
import 'screens/my_payroll_screen.dart';
import 'screens/payroll_screen.dart';
import 'screens/staff_screen.dart';
import 'screens/store_settings_screen.dart';
import 'screens/today_floor_screen.dart';
import 'services/attendance_service.dart';
import 'services/auth_service.dart';
import 'services/locale_service.dart';
import 'services/store_service.dart';
import 'widgets/help_center_sheet.dart';
import 'widgets/inactivity_guard.dart';
import 'widgets/release_log_sheet.dart';

class AppLogEntry {
  final DateTime timestamp;
  final String level;
  final String message;

  AppLogEntry({
    required this.timestamp,
    required this.level,
    required this.message,
  });
}

class AppDiagnostics {
  static final List<AppLogEntry> _logs = [];

  static List<AppLogEntry> get logs => List.unmodifiable(_logs);

  static void info(String message) => _add('INFO', message);
  static void error(String message) => _add('ERROR', message);

  static void _add(String level, String message) {
    _logs.insert(
      0,
      AppLogEntry(timestamp: DateTime.now(), level: level, message: message),
    );
    if (_logs.length > 50) {
      _logs.removeLast();
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await appLocaleController.loadSavedLocale();

  ErrorWidget.builder = (FlutterErrorDetails details) {
    AppDiagnostics.error('UI Render Error: ${details.exceptionAsString()}');
    return Material(
      color: const Color(0xFFFFF8F6),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            elevation: 2,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      color: Colors.deepOrange, size: 40),
                  const SizedBox(height: 12),
                  Text(
                    appLocaleController.tr(
                      'Display Recovery Guard',
                      'डिस्प्ले रिकवरी गार्ड',
                    ),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    details.exceptionAsString(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  };

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    AppDiagnostics.info('Firebase initialized for shoproll-38fd4.');

    try {
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
      );
    } catch (e) {
      AppDiagnostics.error('Offline persistence skipped: $e');
    }
  } catch (e) {
    AppDiagnostics.error('Firebase init failed: $e');
  }

  runApp(const ShopRollApp());
}

class ShopRollApp extends StatelessWidget {
  const ShopRollApp({super.key});

  @override
  Widget build(BuildContext context) {
    const primaryBrand = Color(0xFF0B5E58);
    const secondaryBrand = Color(0xFF1E3A5F);
    const canvasColor = Color(0xFFF1F5F4);

    return ValueListenableBuilder<Locale>(
      valueListenable: appLocaleController,
      builder: (context, locale, _) {
        return MaterialApp(
          title: 'ShopRoll',
          debugShowCheckedModeBanner: false,
          locale: locale,
          supportedLocales: const [
            Locale('en'),
            Locale('hi'),
          ],
          localizationsDelegates: <LocalizationsDelegate<dynamic>>[
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: primaryBrand,
              primary: primaryBrand,
              secondary: secondaryBrand,
              surface: Colors.white,
              brightness: Brightness.light,
            ),
            scaffoldBackgroundColor: canvasColor,
            appBarTheme: const AppBarTheme(
              backgroundColor: Colors.white,
              foregroundColor: Color(0xFF111827),
              elevation: 0,
              scrolledUnderElevation: 1,
            ),
            filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
                backgroundColor: primaryBrand,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            outlinedButtonTheme: OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
                foregroundColor: secondaryBrand,
                side: const BorderSide(color: Color(0xFFD6E2DF)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            navigationBarTheme: NavigationBarThemeData(
              backgroundColor: Colors.white,
              indicatorColor: const Color(0xFFD6ECE8),
              labelTextStyle: WidgetStateProperty.all(
                const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
            useMaterial3: true,
          ),
          home: const SessionGate(),
        );
      },
    );
  }
}

class SessionGate extends StatefulWidget {
  const SessionGate({super.key});

  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> {
  final AuthService _authService = AuthService();

  bool _loadingProfile = true;
  EmployeeModel? _employee;
  StoreModel? _store;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    setState(() => _loadingProfile = true);
    try {
      final savedUid = await _authService.getSavedSessionUserUid();
      final firebaseUser = FirebaseAuth.instance.currentUser;
      final lookupUid = (savedUid != null && savedUid.isNotEmpty)
          ? savedUid
          : firebaseUser?.uid;

      if (lookupUid == null || lookupUid.isEmpty) {
        setState(() {
          _employee = null;
          _store = null;
          _loadingProfile = false;
        });
        return;
      }

      if (firebaseUser == null) {
        await FirebaseAuth.instance.signInAnonymously();
      }

      final db = FirebaseFirestore.instance;
      final userSnap = await db.collection('users').doc(lookupUid).get();
      if (!userSnap.exists || userSnap.data() == null) {
        await _authService.signOut();
        setState(() {
          _employee = null;
          _store = null;
          _loadingProfile = false;
        });
        return;
      }

      final emp = EmployeeModel.fromMap(lookupUid, userSnap.data()!);
      final currentDeviceId = await _authService.getOrCreateDeviceId();

      if (emp.status != 'active' ||
          (emp.role != 'admin' &&
              (emp.boundDeviceId == null ||
                  emp.boundDeviceId != currentDeviceId))) {
        await _authService.signOut();
        setState(() {
          _employee = null;
          _store = null;
          _loadingProfile = false;
        });
        return;
      }

      final storeSnap = await db.collection('stores').doc(emp.storeId).get();
      if (!storeSnap.exists || storeSnap.data() == null) {
        await _authService.signOut();
        setState(() {
          _employee = null;
          _store = null;
          _loadingProfile = false;
        });
        return;
      }

      setState(() {
        _employee = emp;
        _store = StoreModel.fromMap(emp.storeId, storeSnap.data()!);
        _loadingProfile = false;
      });
    } catch (e) {
      AppDiagnostics.error('Session restore failed: $e');
      setState(() => _loadingProfile = false);
    }
  }

  Future<void> _handleSignOut() async {
    await _authService.signOut();
    if (!mounted) return;
    setState(() {
      _employee = null;
      _store = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingProfile) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_employee == null || _store == null) {
      return AuthScreen(onAuthenticated: _restoreSession);
    }

    final isEmployeeOnly = _employee!.role == 'employee';

    return InactivityGuard(
      enabled: isEmployeeOnly,
      timeout: const Duration(minutes: 15),
      onTimeout: _handleSignOut,
      child: StoreDashboardShell(
        employee: _employee!,
        initialStore: _store!,
        onSignOut: _handleSignOut,
      ),
    );
  }
}

class StoreDashboardShell extends StatefulWidget {
  final EmployeeModel employee;
  final StoreModel initialStore;
  final Future<void> Function() onSignOut;

  const StoreDashboardShell({
    super.key,
    required this.employee,
    required this.initialStore,
    required this.onSignOut,
  });

  @override
  State<StoreDashboardShell> createState() => _StoreDashboardShellState();
}

class _StoreDashboardShellState extends State<StoreDashboardShell> {
  static const Color _teal = Color(0xFF0B5E58);
  static const Color _navy = Color(0xFF1E3A5F);

  final StoreService _storeService = StoreService();
  final AttendanceService _attService = AttendanceService();
  int _tabIndex = 0;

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

  void _openOvertimeAdjustDialog(
    String storeId,
    AttendanceModel rec,
    double otHourlyRate,
  ) {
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
          final estRupees = (currentMins / 60.0) * otHourlyRate;

          return AlertDialog(
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    'Adjust & Approve OT — ${rec.employeeName}',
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
                      'Approved Payout: $currentMins mins → ₹${estRupees.toStringAsFixed(0)} (@ ₹${otHourlyRate.toStringAsFixed(1)}/hr)',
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
                          storeId: storeId,
                          recordId: rec.recordId,
                        );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        _toast('Rejected overtime for ${rec.employeeName}');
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
                          storeId: storeId,
                          recordId: rec.recordId,
                          approvedMinutes: currentMins,
                          remarkNote: remarkCtrl.text,
                        );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        _toast(
                            'Approved $currentMins mins OT for ${rec.employeeName}');
                      },
                child: Text(saving ? 'Saving...' : 'Approve $currentMins m'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openNotificationsSheet({
    required StoreModel store,
    required List<AttendanceModel> pendingOt,
    required List<EmployeeModel> pendingDevices,
    required List<AttendanceModel> missingOuts,
    required List<EmployeeModel> birthdayStaff,
    required Map<String, EmployeeModel> empByUid,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.68,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (ctx, scrollCtrl) {
          final totalAlerts = pendingOt.length +
              pendingDevices.length +
              missingOuts.length +
              birthdayStaff.length;

          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.notifications_active_rounded, color: _teal),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Store Alerts & Approvals ($totalAlerts)',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const Divider(),
                Expanded(
                  child: totalAlerts == 0
                      ? const Center(
                          child: Text(
                            'All caught up! No pending approvals or alerts.',
                            style: TextStyle(color: Colors.black54),
                          ),
                        )
                      : ListView(
                          controller: scrollCtrl,
                          children: [
                            for (final b in birthdayStaff)
                              Card(
                                elevation: 0,
                                color: Colors.pink.shade50,
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  leading: Icon(Icons.cake_rounded,
                                      color: Colors.pink.shade700),
                                  title: Text(
                                    'Happy Birthday, ${b.fullName}!',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold),
                                  ),
                                  subtitle: Text(
                                    'Born ${b.dateOfBirth} • Wish them on the shop floor today',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ),
                            for (final ot in pendingOt) ...[
                              Card(
                                elevation: 0,
                                margin: const EdgeInsets.only(bottom: 8),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(color: Colors.orange.shade300),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(Icons.more_time_rounded,
                                              color: Color(0xFFC2410C),
                                              size: 20),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'Overtime Approval • ${ot.employeeName}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 14,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${AttendanceService.formatDateKeyWithDay(ot.date)} • Extra: +${ot.pendingOvertimeMinutes} mins (Out: ${ot.punchOutTime != null ? AttendanceService.formatTime24(ot.punchOutTime!) : "--:--"})',
                                        style: const TextStyle(
                                            fontSize: 12,
                                            color: Colors.black54),
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.end,
                                        children: [
                                          TextButton(
                                            onPressed: () async {
                                              Navigator.of(ctx).pop();
                                              await _attService.rejectOvertime(
                                                storeId: store.storeId,
                                                recordId: ot.recordId,
                                              );
                                              _toast(
                                                  'Rejected OT for ${ot.employeeName}');
                                            },
                                            child: const Text(
                                              'Reject',
                                              style:
                                                  TextStyle(color: Colors.red),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          FilledButton.icon(
                                            onPressed: () {
                                              Navigator.of(ctx).pop();
                                              final otRate =
                                                  empByUid[ot.uid]
                                                          ?.otHourlyRate ??
                                                      0.0;
                                              _openOvertimeAdjustDialog(
                                                store.storeId,
                                                ot,
                                                otRate,
                                              );
                                            },
                                            icon: const Icon(
                                                Icons.tune_rounded,
                                                size: 16),
                                            label: const Text(
                                                'Adjust & Approve'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                            for (final dev in pendingDevices)
                              Card(
                                elevation: 0,
                                margin: const EdgeInsets.only(bottom: 8),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(color: Colors.blue.shade200),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(
                                              Icons.phonelink_ring_rounded,
                                              color: _navy,
                                              size: 20),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'Phone Binding Request • ${dev.fullName}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 14,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '@${dev.username} wants to bind ${dev.pendingDeviceLabel ?? "New Phone"}',
                                        style: const TextStyle(
                                            fontSize: 12,
                                            color: Colors.black54),
                                      ),
                                      const SizedBox(height: 8),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.end,
                                        children: [
                                          TextButton(
                                            onPressed: () async {
                                              Navigator.of(ctx).pop();
                                              await _storeService
                                                  .rejectPendingDevice(dev.uid);
                                              _toast(
                                                  'Rejected device for ${dev.fullName}');
                                            },
                                            child: const Text(
                                              'Reject',
                                              style:
                                                  TextStyle(color: Colors.red),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          FilledButton(
                                            onPressed: () async {
                                              Navigator.of(ctx).pop();
                                              await _storeService
                                                  .approvePendingDevice(dev);
                                              _toast(
                                                  'Approved phone for ${dev.fullName}');
                                            },
                                            child: const Text('Approve Phone'),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            for (final miss in missingOuts)
                              Card(
                                elevation: 0,
                                margin: const EdgeInsets.only(bottom: 8),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(color: Colors.red.shade200),
                                ),
                                child: ListTile(
                                  leading: Icon(Icons.error_outline_rounded,
                                      color: Colors.red.shade700),
                                  title: Text(
                                    'Missing Punch-Out • ${miss.employeeName}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13),
                                  ),
                                  subtitle: Text(
                                    '${AttendanceService.formatDateKeyWithDay(miss.date)} • Punched in at ${miss.punchInTime != null ? AttendanceService.formatTime24(miss.punchInTime!) : "--:--"} (Edit on Today tab)',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAdminOrMgr = widget.employee.role == 'admin' ||
        widget.employee.role == 'manager';

    return ValueListenableBuilder<Locale>(
      valueListenable: appLocaleController,
      builder: (context, locale, _) {
        final isHindi = locale.languageCode == 'hi';

        return StreamBuilder<StoreModel>(
          stream: _storeService.streamStore(widget.initialStore.storeId),
          initialData: widget.initialStore,
          builder: (context, storeSnap) {
            final store = storeSnap.data ?? widget.initialStore;

            final pages = <Widget>[
              TodayFloorScreen(currentUser: widget.employee, store: store),
              if (isAdminOrMgr)
                PayrollScreen(currentUser: widget.employee, store: store)
              else
                MyPayrollScreen(
                  employee: widget.employee,
                  store: store,
                  appVersion: kShopRollCurrentVersion,
                ),
              if (isAdminOrMgr)
                StaffScreen(currentUser: widget.employee, store: store),
              if (isAdminOrMgr)
                StoreSettingsScreen(
                  store: store,
                  isAdmin: widget.employee.role == 'admin',
                ),
            ];

            final safeIndex = _tabIndex >= pages.length ? 0 : _tabIndex;

            return StreamBuilder<List<EmployeeModel>>(
              stream: isAdminOrMgr
                  ? _storeService.streamEmployees(store.storeId)
                  : const Stream.empty(),
              builder: (context, empSnap) {
                final allEmployees = empSnap.data ?? const <EmployeeModel>[];
                final empByUid = <String, EmployeeModel>{
                  for (final e in allEmployees) e.uid: e,
                };
                final pendingDevices = allEmployees
                    .where((e) =>
                        e.pendingDeviceId != null &&
                        e.pendingDeviceId!.isNotEmpty)
                    .toList();

                final now = DateTime.now();
                final todayMmDd =
                    '${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
                final birthdayStaff = allEmployees.where((e) {
                  if (e.status != 'active' ||
                      e.dateOfBirth == null ||
                      e.dateOfBirth!.length < 10) {
                    return false;
                  }
                  return e.dateOfBirth!.substring(5, 10) == todayMmDd;
                }).toList();

                return StreamBuilder<List<AttendanceModel>>(
                  stream: isAdminOrMgr
                      ? _attService.streamPendingOvertimeRecords(store.storeId)
                      : const Stream.empty(),
                  builder: (context, otSnap) {
                    final pendingOt = otSnap.data ?? const <AttendanceModel>[];

                    return StreamBuilder<List<AttendanceModel>>(
                      stream: isAdminOrMgr
                          ? _attService
                              .streamIncompletePastRecords(store.storeId)
                          : const Stream.empty(),
                      builder: (context, missSnap) {
                        final missingOuts =
                            missSnap.data ?? const <AttendanceModel>[];

                        final alertCount = pendingOt.length +
                            pendingDevices.length +
                            missingOuts.length +
                            birthdayStaff.length;

                        return Scaffold(
                          appBar: AppBar(
                            title: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  store.storeName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                    color: _teal,
                                  ),
                                ),
                                Text(
                                  '${store.storeCode} • @${widget.employee.username} (${widget.employee.role.toUpperCase()}) • $kShopRollCurrentVersion',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 11, color: Colors.black54),
                                ),
                              ],
                            ),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    appLocaleController.toggleLanguage(),
                                child: Text(
                                  isHindi ? 'EN' : 'हिं',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: _teal,
                                  ),
                                ),
                              ),
                              if (isAdminOrMgr)
                                IconButton(
                                  tooltip: isHindi
                                      ? 'स्टोर अलर्ट और मंज़ूरी'
                                      : 'Store Alerts & Approvals',
                                  onPressed: () => _openNotificationsSheet(
                                    store: store,
                                    pendingOt: pendingOt,
                                    pendingDevices: pendingDevices,
                                    missingOuts: missingOuts,
                                    birthdayStaff: birthdayStaff,
                                    empByUid: empByUid,
                                  ),
                                  icon: Badge(
                                    isLabelVisible: alertCount > 0,
                                    label: Text('$alertCount'),
                                    child: const Icon(
                                        Icons.notifications_none_rounded),
                                  ),
                                ),
                              IconButton(
                                tooltip: isAdminOrMgr
                                    ? (isHindi
                                        ? 'एडमिन सहायता केंद्र'
                                        : 'Admin Help Center')
                                    : (isHindi
                                        ? 'कर्मचारी सहायता केंद्र'
                                        : 'Employee Help Center'),
                                icon: const Icon(Icons.help_outline_rounded),
                                onPressed: () => HelpCenterSheet.show(
                                  context,
                                  isAdminOrMgr: isAdminOrMgr,
                                ),
                              ),
                              IconButton(
                                tooltip: isAdminOrMgr
                                    ? 'Release Log ($kShopRollCurrentVersion)'
                                    : 'App Version ($kShopRollCurrentVersion)',
                                icon: const Icon(Icons.info_outline_rounded),
                                onPressed: () => ReleaseLogSheet.show(
                                  context,
                                  isAdminOrMgr: isAdminOrMgr,
                                ),
                              ),
                              IconButton(
                                tooltip: isHindi ? 'साइन आउट' : 'Sign Out',
                                icon: const Icon(Icons.logout_rounded),
                                onPressed: () => widget.onSignOut(),
                              ),
                            ],
                          ),
                          body: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 580),
                              child:
                                  IndexedStack(index: safeIndex, children: pages),
                            ),
                          ),
                          bottomNavigationBar: NavigationBar(
                            selectedIndex: safeIndex,
                            onDestinationSelected: (i) =>
                                setState(() => _tabIndex = i),
                            destinations: isAdminOrMgr
                                ? [
                                    NavigationDestination(
                                      icon: const Icon(Icons.today_outlined),
                                      selectedIcon:
                                          const Icon(Icons.today_rounded),
                                      label: isHindi ? 'आज' : 'Today',
                                    ),
                                    NavigationDestination(
                                      icon: const Icon(Icons
                                          .account_balance_wallet_outlined),
                                      selectedIcon: const Icon(Icons
                                          .account_balance_wallet_rounded),
                                      label: isHindi ? 'पेरोल' : 'Payroll',
                                    ),
                                    NavigationDestination(
                                      icon: const Icon(
                                          Icons.people_outline_rounded),
                                      selectedIcon:
                                          const Icon(Icons.people_rounded),
                                      label: isHindi ? 'स्टाफ़' : 'Staff',
                                    ),
                                    NavigationDestination(
                                      icon: const Icon(Icons.settings_outlined),
                                      selectedIcon:
                                          const Icon(Icons.settings_rounded),
                                      label: isHindi
                                          ? 'स्टोर व शिफ़्ट'
                                          : 'Store & Shifts',
                                    ),
                                  ]
                                : [
                                    NavigationDestination(
                                      icon: const Icon(Icons.today_outlined),
                                      selectedIcon:
                                          const Icon(Icons.today_rounded),
                                      label: isHindi ? 'आज' : 'Today',
                                    ),
                                    NavigationDestination(
                                      icon: const Icon(Icons
                                          .account_balance_wallet_outlined),
                                      selectedIcon: const Icon(Icons
                                          .account_balance_wallet_rounded),
                                      label: isHindi
                                          ? 'मेरा वेतन'
                                          : 'My Payroll',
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
          },
        );
      },
    );
  }
}
