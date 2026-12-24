import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'firebase_options.dart';
import 'models/employee_model.dart';
import 'models/store_model.dart';
import 'screens/auth_screen.dart';
import 'screens/payroll_screen.dart';
import 'screens/staff_screen.dart';
import 'screens/store_settings_screen.dart';
import 'screens/today_floor_screen.dart';
import 'services/auth_service.dart';
import 'services/store_service.dart';

const String kAppVersion = 'v0.5.2';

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
                  const Text(
                    'Display Recovery Guard',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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

    return MaterialApp(
      title: 'ShopRoll',
      debugShowCheckedModeBanner: false,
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
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        setState(() {
          _employee = null;
          _store = null;
          _loadingProfile = false;
        });
        return;
      }

      final db = FirebaseFirestore.instance;
      final userSnap = await db.collection('users').doc(user.uid).get();
      if (!userSnap.exists || userSnap.data() == null) {
        await _authService.signOut();
        setState(() {
          _employee = null;
          _store = null;
          _loadingProfile = false;
        });
        return;
      }

      final emp = EmployeeModel.fromMap(user.uid, userSnap.data()!);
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

    return StoreDashboardShell(
      employee: _employee!,
      initialStore: _store!,
      onSignOut: _handleSignOut,
    );
  }
}

class StoreDashboardShell extends StatefulWidget {
  final EmployeeModel employee;
  final StoreModel initialStore;
  final VoidCallback onSignOut;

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
  final StoreService _storeService = StoreService();
  int _tabIndex = 0;

  void _showVersionLog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ShopRoll Version Log'),
        content: const SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'v0.5.2 — Offline Punch Queue, Shortfall Pool, PIN Reset & Reports',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 6),
              Text('• Offline Punch-In/Out & Break queue with auto-sync'),
              Text('• Unified Shortfall Pool (Late + Early Out - Monthly Grace)'),
              Text('• Auto shift hours from Start/End time'),
              Text('• Admin PIN reset & Master Key Admin recovery'),
              Text('• Master Monthly PDF Register, CSV export & JSON Backup'),
              SizedBox(height: 12),
              Text(
                'v0.5.1 — Shop Timing Controls, Staff Lifecycle & Go-Live Reset',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 6),
              Text('• Combined late-open & early/late-close overrides'),
              Text('• Relieved/left date, 2–3 month long leave & test user deletion'),
              Text('• Go-Live Test Data Reset'),
              SizedBox(height: 12),
              Text(
                'v0.5.0 — Hourly/Monthly Payroll, Breaks & PDF Payslips',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 6),
              Text('• Monthly Fixed & Hourly Payroll (Option A next-month switch)'),
              Text('• Live "Earned Till Now" employee card & A4 PDF payslips'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAdminOrMgr = widget.employee.role == 'admin' ||
        widget.employee.role == 'manager';

    return StreamBuilder<StoreModel>(
      stream: _storeService.streamStore(widget.initialStore.storeId),
      initialData: widget.initialStore,
      builder: (context, storeSnap) {
        final store = storeSnap.data ?? widget.initialStore;

        final pages = <Widget>[
          TodayFloorScreen(currentUser: widget.employee, store: store),
          if (isAdminOrMgr)
            PayrollScreen(currentUser: widget.employee, store: store),
          if (isAdminOrMgr)
            StaffScreen(currentUser: widget.employee, store: store),
          if (isAdminOrMgr)
            StoreSettingsScreen(
              store: store,
              isAdmin: widget.employee.role == 'admin',
            ),
        ];

        final safeIndex = _tabIndex >= pages.length ? 0 : _tabIndex;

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
                    color: Color(0xFF0B5E58),
                  ),
                ),
                Text(
                  '${store.storeCode} • ${widget.employee.role.toUpperCase()} • $kAppVersion',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Colors.black54),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Version Log ($kAppVersion)',
                icon: const Icon(Icons.info_outline_rounded),
                onPressed: () => _showVersionLog(context),
              ),
              IconButton(
                tooltip: 'Sign Out',
                icon: const Icon(Icons.logout_rounded),
                onPressed: widget.onSignOut,
              ),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 580),
              child: IndexedStack(index: safeIndex, children: pages),
            ),
          ),
          bottomNavigationBar: isAdminOrMgr
              ? NavigationBar(
                  selectedIndex: safeIndex,
                  onDestinationSelected: (i) => setState(() => _tabIndex = i),
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.today_outlined),
                      selectedIcon: Icon(Icons.today_rounded),
                      label: 'Today',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.account_balance_wallet_outlined),
                      selectedIcon: Icon(Icons.account_balance_wallet_rounded),
                      label: 'Payroll',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.people_outline_rounded),
                      selectedIcon: Icon(Icons.people_rounded),
                      label: 'Staff',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.settings_outlined),
                      selectedIcon: Icon(Icons.settings_rounded),
                      label: 'Store & Shifts',
                    ),
                  ],
                )
              : null,
        );
      },
    );
  }
}
