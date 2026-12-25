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
    this.timeout = const Duration(minutes: 15),
  });

  @override
  State<InactivityGuard> createState() => _InactivityGuardState();
}

class _InactivityGuardState extends State<InactivityGuard> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _resetTimer();
  }

  @override
  void didUpdateWidget(covariant InactivityGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled ||
        oldWidget.timeout != widget.timeout) {
      _resetTimer();
    }
  }

  void _resetTimer() {
    _timer?.cancel();
    if (!widget.enabled) return;
    _timer = Timer(widget.timeout, widget.onTimeout);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _resetTimer(),
      onPointerMove: (_) => _resetTimer(),
      onPointerSignal: (_) => _resetTimer(),
      child: widget.child,
    );
  }
}
