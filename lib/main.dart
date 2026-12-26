import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'services/store_service.dart';
import 'widgets/inactivity_guard.dart';

const String kAppVersion = 'v0.7.0';

class ReleaseLogEntry {
  final String version;
  final String date;
  final String title;
  final List<String> items;
  final bool highlight;

  const ReleaseLogEntry({
    required this.version,
    required this.date,
    required this.title,
    required this.items,
    this.highlight = false,
  });
}

const List<ReleaseLogEntry> kShopRollReleases = [
  ReleaseLogEntry(
    version: 'v0.7.0',
    date: '2026-12-26',
    title: 'Late In / Early Out Capsules, Bilingual Switch & Help Guide',
    highlight: true,
    items: [
      'Added Late In (count + mins) and Early Out (count + mins) capsules on Payroll and My Payroll',
      'Added P, H, Off, Ab, Net, Late In, Early Out, and OT definitions in UI guide & Help Center',
      'Added English / Hindi (हिंदी) toggle across payroll views and Help Center',
      'Added duplicate Full Name support with @username disambiguation pills',
      'Restricted employee version dialog to version number only while keeping full log for Admins',
    ],
  ),
  ReleaseLogEntry(
    version: 'v0.6.5',
    date: '2026-12-26',
    title: 'Floor Safeguards, PWA Shell & Security Rules',
    items: [
      'Added 1-tap Punch Out confirmation dialog and amber OVERDUE OUT badge past shift end + 30m',
      'Added 1-tap WhatsApp summary copy button in Payroll Month Record',
      'Added web/index.html, web/manifest.json, and root firestore.rules',
    ],
  ),
  ReleaseLogEntry(
    version: 'v0.6.0',
    date: '2026-12-24',
    title: 'Modern UI, Grace Countdown & Milestone Bonus',
    items: [
      'Applied #0B5E58 → #1E3A5F gradient UI across Payroll, Staff, Today, Settings, Auth & Help',
      'Added lock-gated grace pool deductions & adjustable min days (half day = 0.5)',
      'Added cumulative On-Time Milestone bonus (grace minutes or INR/day) & live employee countdown',
      'Moved Holiday Calendar into a bottom-sheet drawer & restored Auto-OT salary editing',
    ],
  ),
  ReleaseLogEntry(
    version: 'v0.5.8',
    date: '2026-12-18',
    title: 'Unified Monthly Fixed Payroll & Auto-Logout',
    items: [
      'Unified monthly fixed payroll with shift-owned thresholds and admin-approved OT gate',
      'Added 15-minute inactivity auto-logout for employee accounts',
      'Added last-used store code prefill on login',
    ],
  ),
  ReleaseLogEntry(
    version: 'v0.5.7',
    date: '2026-12-10',
    title: 'Staff Payroll Privacy & On-Hold Status',
    items: [
      'Moved employee payroll to a private My Payroll tab with hide/show toggle',
      'Open-ended On Hold status for staff with no fixed return date',
      'Case-insensitive username lookup & extreme-late safeguard',
    ],
  ),
];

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
  static const Color _surfaceBorder = Color(0xFFD6E2DF);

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

  Widget _helpSectionCard({
    required Color accent,
    required IconData icon,
    required String title,
    required String summary,
    required List<String> points,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border(
          left: BorderSide(color: accent, width: 4),
          top: const BorderSide(color: _surfaceBorder),
          right: const BorderSide(color: _surfaceBorder),
          bottom: const BorderSide(color: _surfaceBorder),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 18, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: accent,
                      ),
                    ),
                    Text(
                      summary,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final p in points)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '• ',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: accent,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      p,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.38,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _showHelpGuide(BuildContext context, {required bool isAdminOrMgr}) {
    String selectedTopic = 'all';
    bool hindi = false;

    String tr(String en, String hi) => hindi ? hi : en;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFFF6FAF9),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final capsuleGlossaryCard = _helpSectionCard(
            accent: const Color(0xFF0F766E),
            icon: Icons.label_important_outline_rounded,
            title: tr(
              'Attendance Capsule Meanings (P, H, Off, Net, Late In, Early Out, OT)',
              'अटेंडेंस कार्ड का मतलब (P, H, Off, Net, Late In, Early Out, OT)',
            ),
            summary: tr(
              'Quick dictionary for every summary badge in Payroll & My Payroll',
              'पेरोल और माई पेरोल के हर बैज का आसान मतलब',
            ),
            points: hindi
                ? const [
                    'P (Present): पूरा शिफ़्ट दिन काम किया गया (1.0 दिन गिना जाता है)।',
                    'H (Half Day): आधा शिफ़्ट दिन (हाज़िरी और ग्रेस पूल में 0.5 दिन गिना जाता है)।',
                    'Off (Weekly Paid Off): आपकी हफ़्ते की तय पेड छुट्टी—इस दिन पंच-इन ज़रूरी नहीं और वेतन नहीं कटता।',
                    'Ab (Absent): कार्यदिवस जिस पर कोई पंच-इन या मंज़ूर छुट्टी दर्ज नहीं हुई।',
                    'Net (Net Worked Hours): पंच-इन से पंच-आउट तक का कुल समय, ब्रेक मिनट घटाने के बाद (जैसे 8.5h)।',
                    'Late In (Nx • Ym): शिफ़्ट शुरू होने के बाद कितनी बार (Nx) और कुल कितने मिनट (Ym) देर से आए।',
                    'Early Out (Nx • Ym): शिफ़्ट खत्म होने से पहले कितनी बार (Nx) और कुल कितने मिनट (Ym) जल्दी गए।',
                    'OT (Overtime): शिफ़्ट समय के बाद किया गया अतिरिक्त काम जिसे एडमिन/मैनेजर ने मंज़ूर किया है।',
                  ]
                : const [
                    'P (Present): Full qualifying shift worked (counts as 1.0 day).',
                    'H (Half Day): Partial shift meeting half-day hours (counts as 0.5 day toward attendance & grace unlock).',
                    'Off (Weekly Paid Off): Your scheduled weekly paid rest day—no punch-in required and full pay applies.',
                    'Ab (Absent): A working day with no qualifying attendance or approved paid leave.',
                    'Net (Net Worked Hours): Total time between Punch In and Punch Out minus break minutes (e.g., 8.5h).',
                    'Late In (Nx • Ym): Number of times (Nx) and total minutes (Ym) you arrived after shift start.',
                    'Early Out (Nx • Ym): Number of times (Nx) and total minutes (Ym) you punched out before shift end.',
                    'OT (Overtime): Approved extra minutes worked past your shift end + buffer.',
                  ],
          );

          final sections = isAdminOrMgr
              ? <({String topic, Widget card})>[
                  (topic: 'capsules', card: capsuleGlossaryCard),
                  (
                    topic: 'attendance',
                    card: _helpSectionCard(
                      accent: _teal,
                      icon: Icons.login_rounded,
                      title: 'Daily Floor, GPS & Breaks',
                      summary: 'Live check-ins, offline queue & shift timers',
                      points: const [
                        'Punch In Now checks store geofence GPS; if mobile data drops, punches queue locally and sync automatically.',
                        'Punch Out asks for 1-tap confirmation with net worked hours so staff do not end a shift by mistake.',
                        'Staff still clocked in 30+ minutes past shift end show an amber OVERDUE OUT badge on Today.',
                        'Tap the calendar edit icon on any staff row to fix missing punch-outs or mark Paid Off, Leave, or Absent.',
                      ],
                    ),
                  ),
                  (
                    topic: 'payroll',
                    card: _helpSectionCard(
                      accent: _navy,
                      icon: Icons.payments_outlined,
                      title: 'Monthly Fixed Payroll, WhatsApp & Auto-OT',
                      summary: 'Base pay, advances, WhatsApp summary & PDF register',
                      points: const [
                        'All staff use Monthly Fixed Salary; full-day and half-day hour cutoffs are controlled per shift.',
                        'Auto-OT computes from Monthly Base Salary ÷ divisor days (30, calendar, or working days) ÷ shift hours.',
                        'Tap any staff card to open Month Record for daily logs, PDF Slip, or 1-tap WhatsApp summary copy.',
                        'Two employees can share the exact same Full Name; their unique @username keeps records separate.',
                      ],
                    ),
                  ),
                  (
                    topic: 'rules',
                    card: _helpSectionCard(
                      accent: const Color(0xFFB45309),
                      icon: Icons.timer_outlined,
                      title: 'Grace Pool Unlock & Lock-Time Penalty',
                      summary: 'Attendance gate, overrides & snapshot locking',
                      points: const [
                        'Grace minutes unlock only after attended equivalent (Present + 0.5 × Half Day) meets the store minimum.',
                        'Staff grace inherits the store default unless overridden beside the field in Add/Edit Staff.',
                        'Excess grace deductions stay ₹0 while live and apply only when Lock Month is enabled (if toggled on).',
                        'Lock Month freezes a snapshot in Firestore so past months do not shift after edits.',
                      ],
                    ),
                  ),
                  (
                    topic: 'device',
                    card: _helpSectionCard(
                      accent: const Color(0xFF0F766E),
                      icon: Icons.admin_panel_settings_outlined,
                      title: 'Alerts, Devices, Backups & Reset',
                      summary: 'Approvals, store calendar & Day-1 launch',
                      points: const [
                        'The top-bar Bell icon groups pending OT approvals, phone-binding requests, birthdays, and missing punch-outs.',
                        'Open Holidays & Custom Store Hours in Store & Shifts to launch the calendar drawer.',
                        'Export a .JSON backup before running Reset Test Data for Fresh Launch; test users can be deleted anytime.',
                      ],
                    ),
                  ),
                ]
              : <({String topic, Widget card})>[
                  (topic: 'capsules', card: capsuleGlossaryCard),
                  (
                    topic: 'attendance',
                    card: _helpSectionCard(
                      accent: _teal,
                      icon: Icons.login_rounded,
                      title: tr(
                        'Punching In, Breaks & Punching Out',
                        'पंच-इन, ब्रेक और पंच-आउट नियम',
                      ),
                      summary: tr('Your daily floor routine', 'रोज़ाना दुकान की हाज़िरी'),
                      points: hindi
                          ? const [
                              'दुकान के अंदर रहकर Punch In Now दबाएं। नेटवर्क कमज़ोर होने पर हाज़िरी सेव होकर अपने आप सिंक हो जाती है।',
                              'चाय या लंच के लिए Start Break और लौटने पर End Break दबाएं ताकि सही Net घंटे जुड़ें।',
                              'छुट्टी के समय Punch Out दबाने पर पहले कुल समय दिखेगा—पुष्टि करने पर ही शिफ़्ट बंद होगी।',
                            ]
                          : const [
                              'Stand inside the store area and tap Punch In Now. If network drops, your punch is saved and syncs later.',
                              'Tap Start Break when stepping away and End Break when returning so net hours stay accurate.',
                              'Punch Out shows a confirmation popup with your worked time so you never end your shift by accident.',
                            ],
                    ),
                  ),
                  (
                    topic: 'payroll',
                    card: _helpSectionCard(
                      accent: _navy,
                      icon: Icons.account_balance_wallet_outlined,
                      title: tr(
                        'My Payroll, Privacy & PDF Slip',
                        'माई पेरोल, गोपनीयता और PDF स्लिप',
                      ),
                      summary: tr(
                        'Checking monthly attendance & pay',
                        'महीने की हाज़िरी और वेतन देखना',
                      ),
                      points: hindi
                          ? const [
                              'My Payroll टैब में हर महीने के P, H, Off, Ab, Net घंटे, Late In, Early Out और Overtime देखें।',
                              'राशि गोपनीयता के लिए छुपी रहती है—देखने के लिए Show दबाएं।',
                              'Download PDF Payslip दबाकर अपनी मासिक पे-स्लिप डाउनलोड या प्रिंट करें।',
                            ]
                          : const [
                              'Open My Payroll to view P, H, Off, Ab, Net hours, Late In, Early Out, and Overtime for any month.',
                              'Amounts are masked by default—tap Show when you want to view your net figure.',
                              'Tap Download PDF Payslip to save or print your monthly slip.',
                            ],
                    ),
                  ),
                  (
                    topic: 'rules',
                    card: _helpSectionCard(
                      accent: const Color(0xFFB45309),
                      icon: Icons.hourglass_bottom_rounded,
                      title: tr(
                        'How Grace Pool Unlock Works',
                        'ग्रेस पूल (छूट मिनट) कैसे खुलता है',
                      ),
                      summary: tr(
                        'Reaching your monthly grace allowance',
                        'मासिक छूट मिनट पाने की शर्त',
                      ),
                      points: hindi
                          ? const [
                              'जब आपकी हाज़िरी (Present + 0.5 × Half Day) स्टोर के तय दिनों तक पहुँचती है, तो ग्रेस पूल सक्रिय हो जाता है।',
                              'ग्रेस पूल में Late In, Early Out और Break के मिनट गिने जाते हैं।',
                            ]
                          : const [
                              'Your grace pool unlocks once Present + (0.5 × Half Day) reaches your store’s minimum day target.',
                              'The banner in My Payroll counts down remaining days and shows remaining grace minutes once unlocked.',
                            ],
                    ),
                  ),
                  (
                    topic: 'device',
                    card: _helpSectionCard(
                      accent: const Color(0xFF0F766E),
                      icon: Icons.smartphone_rounded,
                      title: tr(
                        'Phone Binding, PIN & Auto-Logout',
                        'फ़ोन लॉक, PIN और ऑटो-लॉगआउट',
                      ),
                      summary: tr(
                        'Account security & troubleshooting',
                        'खाता सुरक्षा और मदद',
                      ),
                      points: hindi
                          ? const [
                              'स्टाफ़ अकाउंट एक मंज़ूर फ़ोन से जुड़ा रहता है; नया फ़ोन बदलने पर एडमिन की मंज़ूरी ज़रूरी है।',
                              'सुरक्षा के लिए 15 मिनट तक उपयोग न करने पर अकाउंट अपने आप लॉग-आउट हो जाता है।',
                              'PIN भूलने या गलत पंच सुधारने के लिए मैनेजर या एडमिन से संपर्क करें।',
                            ]
                          : const [
                              'Staff accounts bind to one approved phone; switching phones requires Admin approval.',
                              'For security, employee sessions auto-sign out after 15 minutes of inactivity.',
                              'If you forget your PIN or see a wrong punch/missing out, ask your Manager or Admin to fix it on Today.',
                            ],
                    ),
                  ),
                ];

          final visible = selectedTopic == 'all'
              ? sections
              : sections.where((s) => s.topic == selectedTopic).toList();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.86,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            builder: (ctx, scrollCtrl) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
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
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [_teal, _navy],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.support_agent_rounded,
                            color: Colors.white, size: 26),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isAdminOrMgr
                                    ? tr('Admin & Manager Help Center',
                                        'एडमिन और मैनेजर सहायता केंद्र')
                                    : tr('Employee Help Center',
                                        'कर्मचारी सहायता केंद्र'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                tr(
                                  'Capsule meanings, punches, grace pool & payslips',
                                  'P / Off / Net का मतलब, पंच नियम और पे-स्लिप',
                                ),
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                            backgroundColor: Colors.white24,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: () =>
                              setSheetState(() => hindi = !hindi),
                          child: Text(
                            hindi ? 'English' : 'हिंदी',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded,
                              color: Colors.white70),
                          onPressed: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final entry in [
                          ('all', tr('All Topics', 'सभी विषय')),
                          ('capsules', tr('P / Off / Net Guide', 'P / Off / Net')),
                          ('attendance', tr('Attendance', 'हाज़िरी')),
                          ('payroll', tr('Payroll', 'पेरोल')),
                          ('rules', tr('Grace & Bonus', 'ग्रेस व बोनस')),
                          ('device', tr('Account & Ops', 'खाता व नियम')),
                        ]) ...[
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(
                                entry.$2,
                                style: const TextStyle(fontSize: 12),
                              ),
                              selected: selectedTopic == entry.$1,
                              selectedColor: const Color(0xFFD6ECE8),
                              onSelected: (_) =>
                                  setSheetState(() => selectedTopic = entry.$1),
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView(
                      controller: scrollCtrl,
                      children: [
                        for (final item in visible) item.card,
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _changelogCard(ReleaseLogEntry entry) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border(
          left: BorderSide(
            color: entry.highlight ? _teal : _navy,
            width: 4,
          ),
          top: const BorderSide(color: _surfaceBorder),
          right: const BorderSide(color: _surfaceBorder),
          bottom: const BorderSide(color: _surfaceBorder),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: entry.highlight
                      ? const Color(0xFFE6F4F1)
                      : const Color(0xFFE8EEF5),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  entry.version,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: entry.highlight ? _teal : _navy,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  entry.title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Text(
                entry.date,
                style: const TextStyle(fontSize: 10.5, color: Colors.black45),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final item in entry.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(
                '• $item',
                style: const TextStyle(fontSize: 12, color: Colors.black87),
              ),
            ),
        ],
      ),
    );
  }

  void _showVersionLog(BuildContext context, {required bool isAdminOrMgr}) {
    if (!isAdminOrMgr) {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('ShopRoll App Version'),
          content: const Text(
            kAppVersion,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    String query = '';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFFF6FAF9),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final q = query.trim().toLowerCase();
          final entries = q.isEmpty
              ? kShopRollReleases
              : kShopRollReleases.where((r) {
                  return r.version.toLowerCase().contains(q) ||
                      r.title.toLowerCase().contains(q) ||
                      r.items.any((i) => i.toLowerCase().contains(q));
                }).toList();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.82,
            minChildSize: 0.45,
            maxChildSize: 0.94,
            builder: (ctx, scrollCtrl) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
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
                      const Icon(Icons.history_rounded, color: _teal),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Release Log (${kShopRollReleases.length} versions)',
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
                  const SizedBox(height: 8),
                  TextField(
                    onChanged: (v) => setSheetState(() => query = v),
                    decoration: InputDecoration(
                      hintText: 'Filter version or feature...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 19),
                      isDense: true,
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _surfaceBorder),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: _surfaceBorder),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: entries.isEmpty
                        ? const Center(
                            child: Text(
                              'No matching release notes.',
                              style: TextStyle(color: Colors.black54),
                            ),
                          )
                        : ListView(
                            controller: scrollCtrl,
                            children: [
                              for (final entry in entries) _changelogCard(entry),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          );
        },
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
              appVersion: kAppVersion,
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
                    e.pendingDeviceId != null && e.pendingDeviceId!.isNotEmpty)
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
                      ? _attService.streamIncompletePastRecords(store.storeId)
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
                              '${store.storeCode} • @${widget.employee.username} (${widget.employee.role.toUpperCase()}) • $kAppVersion',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 11, color: Colors.black54),
                            ),
                          ],
                        ),
                        actions: [
                          if (isAdminOrMgr)
                            IconButton(
                              tooltip: 'Store Alerts & Approvals',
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
                                ? 'Admin Help Center'
                                : 'Employee Help Center',
                            icon: const Icon(Icons.help_outline_rounded),
                            onPressed: () => _showHelpGuide(
                              context,
                              isAdminOrMgr: isAdminOrMgr,
                            ),
                          ),
                          IconButton(
                            tooltip: isAdminOrMgr
                                ? 'Release Log ($kAppVersion)'
                                : 'App Version ($kAppVersion)',
                            icon: const Icon(Icons.info_outline_rounded),
                            onPressed: () => _showVersionLog(
                              context,
                              isAdminOrMgr: isAdminOrMgr,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Sign Out',
                            icon: const Icon(Icons.logout_rounded),
                            onPressed: () => widget.onSignOut(),
                          ),
                        ],
                      ),
                      body: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 580),
                          child: IndexedStack(index: safeIndex, children: pages),
                        ),
                      ),
                      bottomNavigationBar: NavigationBar(
                        selectedIndex: safeIndex,
                        onDestinationSelected: (i) =>
                            setState(() => _tabIndex = i),
                        destinations: isAdminOrMgr
                            ? const [
                                NavigationDestination(
                                  icon: Icon(Icons.today_outlined),
                                  selectedIcon: Icon(Icons.today_rounded),
                                  label: 'Today',
                                ),
                                NavigationDestination(
                                  icon: Icon(
                                      Icons.account_balance_wallet_outlined),
                                  selectedIcon:
                                      Icon(Icons.account_balance_wallet_rounded),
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
                              ]
                            : const [
                                NavigationDestination(
                                  icon: Icon(Icons.today_outlined),
                                  selectedIcon: Icon(Icons.today_rounded),
                                  label: 'Today',
                                ),
                                NavigationDestination(
                                  icon: Icon(
                                      Icons.account_balance_wallet_outlined),
                                  selectedIcon:
                                      Icon(Icons.account_balance_wallet_rounded),
                                  label: 'My Payroll',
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
  }
}
