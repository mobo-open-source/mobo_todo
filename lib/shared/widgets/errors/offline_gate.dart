import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/services/connectivity_status.dart';
import 'offline_state_view.dart';

/// Shows [child] while the app can reach its server, and an
/// [OfflineStateView] in its place while it cannot — so a screen never
/// presents data it has no way to keep true.
///
/// [onReconnect] runs once each time the connection comes back (by itself, or
/// through the view's Retry), so the screen reloads what it hides rather than
/// returning to whatever it last held. If that reload fails at the network
/// layer the status flips back and the view returns.
///
/// State that lives in the screen's own `State` (a form's controllers, say)
/// survives the swap; state inside [child]'s subtree does not.
class OfflineGate extends StatefulWidget {
  const OfflineGate({
    super.key,
    required this.child,
    required this.onReconnect,
    this.status,
  });

  final Widget child;
  final FutureOr<void> Function() onReconnect;

  /// Defaults to [ConnectivityStatus.instance]; injectable for tests.
  final ConnectivityStatus? status;

  @override
  State<OfflineGate> createState() => _OfflineGateState();
}

class _OfflineGateState extends State<OfflineGate> {
  late ConnectivityStatus _status;
  late bool _wasOffline;

  @override
  void initState() {
    super.initState();
    _attach();
  }

  @override
  void didUpdateWidget(OfflineGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != widget.status) {
      _status.removeListener(_onChanged);
      _attach();
    }
  }

  void _attach() {
    _status = widget.status ?? ConnectivityStatus.instance;
    _wasOffline = _status.isOffline;
    _status.addListener(_onChanged);
  }

  @override
  void dispose() {
    _status.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    final offline = _status.isOffline;
    final reconnected = _wasOffline && !offline;
    _wasOffline = offline;
    if (!mounted) return;
    setState(() {});
    if (reconnected) {
      // After the frame that puts the child back, so the reload's own state
      // changes land on a screen that is showing again.
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        try {
          await widget.onReconnect();
        } catch (_) {
          // A network failure here has already put the status back offline,
          // which brings the view back; anything else is the screen's own
          // fetch error to report, not this widget's.
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_status.isOffline) return widget.child;

    return OfflineStateView(
      title: _status.isDeviceOffline
          ? 'No internet connection'
          : 'Something went wrong',
      onRetry: _status.retry,
    );
  }
}
