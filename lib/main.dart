import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'firebase_options.dart';
import 'models/attendance_model.dart';
import 'models/employee_model.dart';
import 'models/payroll_models.dart';
import 'models/shift_model.dart';
import 'models/store_model.dart';
import 'screens/auth_screen.dart';
import 'screens/payroll_screen.dart';
import 'screens/staff_screen.dart';
import 'screens/store_settings_screen.dart';
import 'screens/today_floor_screen.dart';
import 'services/attendance_service.dart';
import 'services/auth_service.dart';
import 'services/payroll_service.dart';
import 'services/store_service.dart';

const String kAppVersion = 'v0.5.7';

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

    return StoreDashboardShell(
      employee: _employee!,
      initialStore: _store!,
      onSignOut: _handleSignOut,
    );
  }
}

class _EmployeeMyPayrollTab extends StatefulWidget {
  final EmployeeModel employee;
  final StoreModel store;

  const _EmployeeMyPayrollTab({
    required this.employee,
    required this.store,
  });

  @override
  State<_EmployeeMyPayrollTab> createState() => _EmployeeMyPayrollTabState();
}

class _EmployeeMyPayrollTabState extends State<_EmployeeMyPayrollTab> {
  final PayrollService _payrollService = PayrollService();
  final StoreService _storeService = StoreService();
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  bool _revealAmounts = false;

  String _money(double val) =>
      _revealAmounts ? '₹${val.toStringAsFixed(0)}' : '₹••••';

  @override
  Widget build(BuildContext context) {
    final monthKey = PayrollService.formatMonthKey(_selectedMonth);
    final now = DateTime.now();
    final isCurrentMonth =
        _selectedMonth.year == now.year && _selectedMonth.month == now.month;

    return StreamBuilder<List<ShiftModel>>(
      stream: _storeService.streamShifts(widget.store.storeId),
      builder: (context, shiftSnap) {
        final shifts = shiftSnap.data ?? const <ShiftModel>[];
        ShiftModel? myShift;
        for (final s in shifts) {
          if (s.shiftId == widget.employee.shiftId) {
            myShift = s;
            break;
          }
        }
        myShift ??= shifts.isNotEmpty ? shifts.first : null;

        return StreamBuilder<List<AttendanceModel>>(
          stream: _payrollService.streamMonthlyAttendance(
            widget.store.storeId,
            monthKey,
          ),
          builder: (context, attSnap) {
            return StreamBuilder<List<StaffTransactionModel>>(
              stream: _payrollService.streamMonthlyTransactions(
                widget.store.storeId,
                monthKey,
              ),
              builder: (context, txSnap) {
                return StreamBuilder<DayOverrideMap>(
                  stream: _payrollService.streamMonthlyDayOverrides(
                    widget.store.storeId,
                    monthKey,
                  ),
                  builder: (context, ovSnap) {
                    final monthTx = (txSnap.data ?? const [])
                        .where((t) => t.uid == widget.employee.uid)
                        .toList();
                    final slip = _payrollService.calculateEmployeePayroll(
                      store: widget.store,
                      emp: widget.employee,
                      shift: myShift,
                      monthKey: monthKey,
                      allAttendance: attSnap.data ?? const [],
                      allTransactions: monthTx,
                      dayOverrides: ovSnap.data ?? const {},
                      includeLiveTodayShift: true,
                    );

                    return ListView(
                      padding: const EdgeInsets.all(14),
                      children: [
                        Card(
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: const BorderSide(color: Color(0xFFDCE5E2)),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    IconButton(
                                      icon: const Icon(
                                          Icons.chevron_left_rounded),
                                      onPressed: () => setState(() {
                                        _selectedMonth = DateTime(
                                          _selectedMonth.year,
                                          _selectedMonth.month - 1,
                                        );
                                      }),
                                    ),
                                    Expanded(
                                      child: Text(
                                        'My Payroll ($monthKey)',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                          Icons.chevron_right_rounded),
                                      onPressed: isCurrentMonth
                                          ? null
                                          : () => setState(() {
                                                _selectedMonth = DateTime(
                                                  _selectedMonth.year,
                                                  _selectedMonth.month + 1,
                                                );
                                              }),
                                    ),
                                    IconButton(
                                      tooltip: _revealAmounts
                                          ? 'Hide Amounts'
                                          : 'Show Amounts',
                                      icon: Icon(
                                        _revealAmounts
                                            ? Icons.visibility_off_rounded
                                            : Icons.visibility_rounded,
                                      ),
                                      onPressed: () => setState(
                                          () => _revealAmounts = !_revealAmounts),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE6F4F1),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      const Text(
                                        'Estimated Net Payable',
                                        style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600),
                                      ),
                                      Text(
                                        _money(slip.netPayable),
                                        style: const TextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF0B5E58),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 6,
                                  children: [
                                    Text('Present: ${slip.presentDays}'),
                                    Text('Half: ${slip.halfDays}'),
                                    Text('Paid Offs: ${slip.paidOffDays}'),
                                    Text(
                                        'Net Hrs: ${slip.totalNetWorkedHours.toStringAsFixed(1)}h'),
                                    Text(
                                        'Shortfall: ${slip.chargeableShortfallMinutes}m'),
                                    Text('OT: ${slip.totalOvertimeMinutes}m'),
                                  ],
                                ),
                                const Divider(height: 18),
                                Text('Base Earned: ${_money(slip.earnedBasePay)}'),
                                Text('OT + Off Pay: ${_money(slip.overtimePay + slip.weeklyOffExtraPay)}'),
                                Text('Bonus / Adj+: ${_money(slip.bonusTotal)}'),
                                Text('Advances: -${_money(slip.advanceTotal)}'),
                                Text('Shortfall / Ded: -${_money(slip.shortfallPenalty + slip.deductionTotal)}'),
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: () => _payrollService
                                      .printOrDownloadPayslipPdf(
                                    store: widget.store,
                                    slip: slip,
                                    empTransactions: monthTx,
                                  ),
                                  icon: const Icon(Icons.picture_as_pdf_rounded),
                                  label: const Text('Download PDF Payslip'),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (monthTx.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Card(
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: const BorderSide(color: Color(0xFFDCE5E2)),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Advances & Adjustments',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14),
                                  ),
                                  const Divider(),
                                  for (final tx in monthTx)
                                    ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      dense: true,
                                      title: Text(
                                          '${tx.type.toUpperCase()} • ${AttendanceService.formatDateKeyWithDay(tx.date)}'),
                                      subtitle: tx.remarks.isNotEmpty
                                          ? Text(tx.remarks)
                                          : null,
                                      trailing: Text(
                                        _money(tx.amount),
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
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
  final AttendanceService _attService = AttendanceService();
  int _tabIndex = 0;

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

  void _showHelpGuide(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.help_outline_rounded, color: Color(0xFF0B5E58)),
            SizedBox(width: 8),
            Expanded(child: Text('ShopRoll Quick-Start Guide')),
          ],
        ),
        content: const SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '1. Staff Daily Punch-In & Out (Today Tab)',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 4),
              Text(
                  '• Tap "Punch In Now" inside the store GPS radius (works offline and syncs automatically when mobile data returns).'),
              Text(
                  '• Use "Start Break" / "End Break" during lunch; break time is subtracted from net hours.'),
              Text(
                  '• Tap "Punch Out" when leaving. Extra time past shift + buffer queues for Overtime approval.'),
              SizedBox(height: 12),
              Text(
                '2. Floor Management & Shop Timing (Admin / Manager)',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 4),
              Text(
                  '• Tap the edit icon on any staff row to fix a missing punch-out or mark Paid Off / Leave / Absent.'),
              Text(
                  '• Tap "Timing" on the date bar to record late store opening, early/late closing, or a paid holiday.'),
              Text(
                  '• Check the top-bar Bell icon to adjust & approve Overtime or approve new staff phones.'),
              SizedBox(height: 12),
              Text(
                '3. Monthly Payroll, Round-Off & Reports',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 4),
              Text(
                  '• Staff check their own payslip privately in the "My Payroll" tab with a hide/show toggle.'),
              Text(
                  '• Admins/Managers use "Advance / Adjust", "Lock Month", "Register PDF", and "CSV" in Payroll.'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Got It'),
          ),
        ],
      ),
    );
  }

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
                'v0.5.7 — Staff Payroll Privacy, Hourly Toggle & On-Hold Status',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 6),
              Text('• Moved employee payroll to a private My Payroll tab with hide/show toggle'),
              Text('• Per-employee Hourly vs. Monthly salary selector'),
              Text('• Open-ended On Hold status for staff with no fixed return date'),
              Text('• Case-insensitive username lookup & extreme-late safeguard'),
              SizedBox(height: 12),
              Text(
                'v0.5.6 — Unified Instant PIN Auth & Zero-Lockout Recovery',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 6),
              Text('• Single-source PIN auth with Anonymous Firebase session'),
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
                        color: Color(0xFF0B5E58),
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
                    const Icon(Icons.notifications_active_rounded,
                        color: Color(0xFF0B5E58)),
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
                                              color: Color(0xFF1E3A5F),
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
            _EmployeeMyPayrollTab(employee: widget.employee, store: store),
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
                                color: Color(0xFF0B5E58),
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
                            tooltip: 'Quick-Start Help Guide',
                            icon: const Icon(Icons.help_outline_rounded),
                            onPressed: () => _showHelpGuide(context),
                          ),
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
