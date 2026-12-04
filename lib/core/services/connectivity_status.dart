import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'connectivity_service.dart';

/// Whether the app can currently reach its server, as something a screen can
/// listen to and react to.
///
/// Two independent signals feed it, because neither is enough alone:
///
///  * **The device** — `connectivity_plus` reporting no network at all
///    (airplane mode, wifi and data both off). Immediate, and it also says
///    when a network comes back.
///  * **The requests themselves** — the request layer reports every call
///    that fails at the network layer, and every one that succeeds. This
///    catches what the device signal cannot: wifi that is joined but has no
///    route out, a dead mobile signal, a server that refuses connections.
///
/// It deliberately does not run its own reachability probe against a public
/// hostname. That kind of probe reports "offline" on a network that blocks
/// the name while the app's own requests succeed, and the reverse. A request
/// the app actually made is the only honest evidence.
///
/// **Coming back online is verified, not assumed.** A network appearing, or
/// the user tapping Retry, does not clear the offline state by itself — the
/// device reporting "connected" only means an interface is up, not that the
/// server can be reached (right after reconnecting there is often no route
/// yet). [retry] sends [serverProbe] and believes the answer. While offline
/// the same check repeats every [recoveryInterval], so the app recovers by
/// itself instead of waiting for a tap.
///
/// Screens read [isOffline] through [OfflineGate] rather than checking it
/// themselves, so every one of them shows the same thing.
class ConnectivityStatus extends ChangeNotifier {
  ConnectivityStatus({
    Future<List<ConnectivityResult>> Function()? checkDevice,
    Stream<List<ConnectivityResult>> Function()? deviceChanges,
    this.probeTimeout = const Duration(seconds: 8),
    this.recoveryInterval = const Duration(seconds: 5),
  }) : _checkDevice = checkDevice ?? _platformCheck,
       _deviceChanges = deviceChanges ?? _platformChanges;

  /// The one the app uses. Constructed lazily, and without touching the
  /// platform until [start] or [retry] is called.
  static final ConnectivityStatus instance = ConnectivityStatus();

  static Future<List<ConnectivityResult>> _platformCheck() =>
      Connectivity().checkConnectivity();
  static Stream<List<ConnectivityResult>> _platformChanges() =>
      Connectivity().onConnectivityChanged;

  final Future<List<ConnectivityResult>> Function() _checkDevice;
  final Stream<List<ConnectivityResult>> Function() _deviceChanges;

  /// How long to wait for [serverProbe] before calling the server unreachable.
  /// Without a bound, a connection that goes nowhere would leave Retry
  /// spinning until the operating system gives up on it.
  final Duration probeTimeout;

  /// How often an offline app checks again by itself.
  final Duration recoveryInterval;

  /// Sends one small request to the server. Set by the app once it has a
  /// session to send it with; without one there is nothing to verify against
  /// and [retry] falls back to trusting the device.
  ///
  /// It only has to complete or throw: a network failure means unreachable,
  /// and any other error (the server answered, just not happily) still means
  /// reachable.
  Future<void> Function()? serverProbe;

  StreamSubscription<List<ConnectivityResult>>? _subscription;
  Timer? _recoveryTimer;
  Future<bool>? _retryInFlight;

  bool _deviceOffline = false;
  bool _requestFailed = false;

  /// True when there is no network at all, or the server could not be reached.
  bool get isOffline => _deviceOffline || _requestFailed;

  /// True when the device itself reports no network, as opposed to a request
  /// having failed on a network that looks connected. Used only to word the
  /// message: "No internet connection" is true for the first and an
  /// overstatement for the second.
  bool get isDeviceOffline => _deviceOffline;

  /// Starts following the device's connectivity. Safe to call more than once.
  Future<void> start() async {
    if (_subscription != null) return;
    _subscription = _deviceChanges().listen(_applyDevice, onError: (_) {});
    _applyDevice(await _readDevice());
  }

  /// Whether this error means the request never reached the server — as
  /// opposed to the server answering with a failure, which says nothing about
  /// connectivity.
  static bool isNetworkFailure(Object error) =>
      error is NoInternetException ||
      error is ServerUnreachableException ||
      error is SocketException ||
      error is TimeoutException ||
      error is http.ClientException;

  /// A request failed at the network layer.
  void reportNetworkFailure() {
    if (_requestFailed) return;
    _requestFailed = true;
    _changed();
  }

  /// A request got an answer from the server, so the app is reachable
  /// whatever any other signal last said.
  void reportReachable() {
    if (!_requestFailed && !_deviceOffline) return;
    _requestFailed = false;
    _deviceOffline = false;
    _changed();
  }

  /// Checks whether the server can be reached right now and updates the state
  /// to match. Returns whether the app is online afterwards.
  ///
  /// Concurrent calls (a tap landing on a recovery check) share one probe.
  Future<bool> retry() =>
      _retryInFlight ??= _verify().whenComplete(() => _retryInFlight = null);

  Future<bool> _verify() async {
    final results = await _readDevice();
    if (_isNone(results)) {
      _set(deviceOffline: true);
      return false;
    }

    final probe = serverProbe;
    if (probe == null) {
      // Nothing to verify with: believe the device.
      _set(deviceOffline: false, requestFailed: false);
      return true;
    }

    bool reached;
    try {
      await probe().timeout(probeTimeout);
      reached = true;
    } catch (error) {
      // The server answering with an error is still the server answering.
      reached = !isNetworkFailure(error);
    }
    _set(deviceOffline: false, requestFailed: !reached);
    return reached;
  }

  /// Back to the initial, optimistic state.
  @visibleForTesting
  void reset() {
    _deviceOffline = false;
    _requestFailed = false;
    _changed();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _recoveryTimer?.cancel();
    super.dispose();
  }

  /// Fails open: when connectivity cannot be read (no platform channel, a
  /// plugin error) the app is assumed online rather than shown an offline
  /// view it cannot justify. The requests themselves will say otherwise.
  Future<List<ConnectivityResult>> _readDevice() async {
    try {
      return await _checkDevice();
    } catch (_) {
      return const [ConnectivityResult.wifi];
    }
  }

  static bool _isNone(List<ConnectivityResult> results) =>
      results.isEmpty || results.every((r) => r == ConnectivityResult.none);

  void _applyDevice(List<ConnectivityResult> results) {
    if (_isNone(results)) {
      _set(deviceOffline: true);
    } else if (isOffline) {
      // An interface coming up is not the server being reachable; find out.
      unawaited(retry());
    }
  }

  void _set({bool? deviceOffline, bool? requestFailed}) {
    final before = _snapshot;
    _deviceOffline = deviceOffline ?? _deviceOffline;
    _requestFailed = requestFailed ?? _requestFailed;
    if (before != _snapshot) _changed();
  }

  /// Both flags, since the screen reads both: whether it is offline at all,
  /// and which message that deserves. Offline to offline-for-a-different-
  /// reason is a change a listener has to hear about.
  (bool, bool) get _snapshot => (isOffline, _deviceOffline);

  void _changed() {
    _syncRecoveryTimer();
    notifyListeners();
  }

  /// Checks again every [recoveryInterval] for as long as the app is offline
  /// and has a probe to check with, and stops the moment it is not.
  void _syncRecoveryTimer() {
    if (isOffline && serverProbe != null) {
      _recoveryTimer ??= Timer.periodic(recoveryInterval, (_) => retry());
    } else {
      _recoveryTimer?.cancel();
      _recoveryTimer = null;
    }
  }
}
