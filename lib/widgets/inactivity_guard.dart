import 'dart:async';
import 'package:flutter/material.dart';

class InactivityGuard extends StatefulWidget {
  final bool enabled;
  final Duration timeout;
  final VoidCallback onTimeout;
  final Widget child;

  const InactivityGuard({
    super.key,
    required this.enabled,
    required this.onTimeout,
    required this.child,
    this.timeout = const Duration(hours: 1),
  });

  @override
  State<InactivityGuard> createState() => _InactivityGuardState();
}

class _InactivityGuardState extends State<InactivityGuard>
    with WidgetsBindingObserver {
  Timer? _timer;
  DateTime _lastActivityAt = DateTime.now();
  bool _timedOut = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lastActivityAt = DateTime.now();
    _resetTimer();
  }

  @override
  void didUpdateWidget(covariant InactivityGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled ||
        oldWidget.timeout != widget.timeout) {
      _timedOut = false;
      _lastActivityAt = DateTime.now();
      _resetTimer();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkElapsedAndSchedule();
    }
  }

  void _recordActivity() {
    if (!widget.enabled || _timedOut) return;
    _lastActivityAt = DateTime.now();
    _resetTimer();
  }

  void _checkElapsedAndSchedule() {
    if (!widget.enabled || _timedOut) return;
    final elapsed = DateTime.now().difference(_lastActivityAt);
    if (elapsed >= widget.timeout) {
      _fireTimeout();
      return;
    }
    _timer?.cancel();
    _timer = Timer(widget.timeout - elapsed, _fireTimeout);
  }

  void _resetTimer() {
    _timer?.cancel();
    if (!widget.enabled || _timedOut) return;
    _timer = Timer(widget.timeout, _checkElapsedAndSchedule);
  }

  void _fireTimeout() {
    if (!widget.enabled || _timedOut) return;
    _timedOut = true;
    _timer?.cancel();
    widget.onTimeout();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _recordActivity(),
      onPointerMove: (_) => _recordActivity(),
      onPointerSignal: (_) => _recordActivity(),
      child: widget.child,
    );
  }
}
