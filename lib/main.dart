import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'firebase_options.dart';

const String kAppVersion = 'v0.1.0';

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

  static void info(String message) {
    _add('INFO', message);
  }

  static void error(String message) {
    _add('ERROR', message);
  }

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

  // Global fallback UI to prevent blank grey screens on unexpected widget errors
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

    // Enable offline persistence safely (handles multi-tab / private mode)
    try {
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
      );
      AppDiagnostics.info('Firestore offline persistence enabled.');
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
    return MaterialApp(
      title: 'ShopRoll',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0F766E),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: const SkeletonHealthScreen(),
    );
  }
}

class SkeletonHealthScreen extends StatelessWidget {
  const SkeletonHealthScreen({super.key});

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
                'v0.1.0 — Foundation & Cloud Link',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 6),
              Text('• Connected to Firebase project shoproll-38fd4'),
              Text('• Enabled safe multi-tab Firestore persistence'),
              Text('• Added global grey-screen recovery guard'),
              Text('• Added built-in Version Log & Diagnostics viewer'),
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

  void _showDiagnostics(BuildContext context) {
    final entries = AppDiagnostics.logs;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('App Diagnostics Log'),
        content: SizedBox(
          width: 360,
          child: entries.isEmpty
              ? const Text('No log entries recorded yet.')
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: entries
                        .map(
                          (e) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              '[${e.level}] ${e.timestamp.hour.toString().padLeft(2, '0')}:${e.timestamp.minute.toString().padLeft(2, '0')}:${e.timestamp.second.toString().padLeft(2, '0')} — ${e.message}',
                              style: TextStyle(
                                fontSize: 12,
                                color: e.level == 'ERROR'
                                    ? Colors.red.shade700
                                    : Colors.black87,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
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
    final bool firebaseReady = Firebase.apps.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ShopRoll'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Diagnostics Log',
            icon: const Icon(Icons.bug_report_outlined),
            onPressed: () => _showDiagnostics(context),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                elevation: 2,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        firebaseReady
                            ? Icons.verified_rounded
                            : Icons.error_outline_rounded,
                        size: 56,
                        color: firebaseReady ? Colors.teal : Colors.red,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        firebaseReady
                            ? 'ShopRoll Cloud Connected'
                            : 'Firebase Connection Issue',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        firebaseReady
                            ? 'Project: shoproll-38fd4 • Ready for Store & Auth setup.'
                            : 'Tap the bug icon at top right to inspect diagnostics.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.black54),
                      ),
                      const SizedBox(height: 20),
                      OutlinedButton.icon(
                        onPressed: () => _showVersionLog(context),
                        icon: const Icon(Icons.history_rounded, size: 18),
                        label: const Text('Build $kAppVersion • View Changelog'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
