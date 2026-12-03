import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/services/connectivity_status.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/shared/widgets/errors/offline_gate.dart';
import 'package:mobo_todo/shared/widgets/errors/offline_state_view.dart';

void main() {
  late List<ConnectivityResult> deviceNow;
  late ConnectivityStatus status;
  late int reconnects;

  setUp(() {
    deviceNow = [ConnectivityResult.wifi];
    reconnects = 0;
    status = ConnectivityStatus(
      checkDevice: () async => deviceNow,
      deviceChanges: () => const Stream.empty(),
    );
    // addTearDown, not tearDown: this runs before the binding checks for
    // pending timers, and an offline status with a probe holds one.
    addTearDown(status.dispose);
  });

  Future<void> pumpGate(WidgetTester tester, {bool dark = false}) async {
    await tester.pumpWidget(
      MaterialApp(
        // InkSparkle needs a compiled shader the test binding cannot load.
        theme: (dark ? AppTheme.darkTheme : AppTheme.lightTheme).copyWith(
          splashFactory: InkRipple.splashFactory,
        ),
        home: Scaffold(
          body: OfflineGate(
            status: status,
            onReconnect: () => reconnects++,
            child: const Center(child: Text('the data')),
          ),
        ),
      ),
    );
  }

  /// Not pumpAndSettle: the robot animation loops for as long as it is up.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('online: shows the screen and nothing else', (tester) async {
    await pumpGate(tester);

    expect(find.text('the data'), findsOneWidget);
    expect(find.byType(OfflineStateView), findsNothing);
  });

  testWidgets('offline: the data is not shown, the offline view is', (
    tester,
  ) async {
    await pumpGate(tester);

    status.reportNetworkFailure();
    await settle(tester);

    expect(find.text('the data'), findsNothing);
    expect(find.byType(OfflineStateView), findsOneWidget);
    expect(find.text('Tap Retry to refresh'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Retry'), findsOneWidget);
  });

  testWidgets('no network at all says so; a failed request says something '
      'went wrong', (tester) async {
    await pumpGate(tester);

    status.reportNetworkFailure();
    await settle(tester);
    expect(find.text('Something went wrong'), findsOneWidget);

    deviceNow = [ConnectivityResult.none];
    await status.retry();
    await settle(tester);
    // Retry re-read the device and found no network.
    expect(find.text('No internet connection'), findsOneWidget);
    expect(find.text('Something went wrong'), findsNothing);
  });

  testWidgets('Retry with the connection back returns the screen and reloads '
      'it once', (tester) async {
    await pumpGate(tester);
    status.reportNetworkFailure();
    await settle(tester);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Retry'));
    await settle(tester);

    expect(find.text('the data'), findsOneWidget);
    expect(find.byType(OfflineStateView), findsNothing);
    expect(reconnects, 1);
  });

  testWidgets('Retry with no network keeps the offline view and does not '
      'reload', (tester) async {
    deviceNow = [ConnectivityResult.none];
    await status.retry();
    await pumpGate(tester);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Retry'));
    await tester.pump();
    // Acknowledged: the button shows progress while it re-checks.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await settle(tester);

    expect(find.byType(OfflineStateView), findsOneWidget);
    expect(find.text('the data'), findsNothing);
    expect(reconnects, 0);
    expect(find.widgetWithText(OutlinedButton, 'Retry'), findsOneWidget);
  });

  testWidgets('the connection returning by itself reloads the screen', (
    tester,
  ) async {
    await pumpGate(tester);
    status.reportNetworkFailure();
    await settle(tester);

    // A request somewhere else got through.
    status.reportReachable();
    await settle(tester);

    expect(find.text('the data'), findsOneWidget);
    expect(reconnects, 1);
  });

  testWidgets('going offline never calls the reload', (tester) async {
    await pumpGate(tester);

    status.reportNetworkFailure();
    await settle(tester);

    expect(reconnects, 0);
  });

  testWidgets('a reload that throws does not escape', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OfflineGate(
            status: status,
            onReconnect: () => throw StateError('network down again'),
            child: const Text('the data'),
          ),
        ),
      ),
    );
    status.reportNetworkFailure();
    await settle(tester);
    status.reportReachable();
    await settle(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('the data'), findsOneWidget);
  });

  group('Retry verifies the server', () {
    testWidgets('server still unreachable: the view stays and says so', (
      tester,
    ) async {
      status.serverProbe = () async => throw const SocketException('no route');
      await pumpGate(tester);
      status.reportNetworkFailure();
      await settle(tester);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Retry'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await settle(tester);

      expect(find.byType(OfflineStateView), findsOneWidget);
      expect(find.text('the data'), findsNothing);
      expect(reconnects, 0);
      expect(
        find.text('Still unable to connect. Please try again.'),
        findsOneWidget,
      );
      // And Retry is usable again — a failed check must not leave it dead.
      final retry = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Retry'),
      );
      expect(retry.onPressed, isNotNull);

      // Still offline with a probe, so the status is polling; stop it before
      // the binding checks that no timer outlives the test.
      status.reset();
    });

    testWidgets('server reachable: the screen returns and reloads once', (
      tester,
    ) async {
      status.serverProbe = () async {};
      await pumpGate(tester);
      status.reportNetworkFailure();
      await settle(tester);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Retry'));
      await settle(tester);

      expect(find.text('the data'), findsOneWidget);
      expect(reconnects, 1);
      expect(
        find.text('Still unable to connect. Please try again.'),
        findsNothing,
      );
    });

    testWidgets('Retry can be tapped again after a failure, and then works', (
      tester,
    ) async {
      var up = false;
      status.serverProbe = () async {
        if (!up) throw const SocketException('no route');
      };
      await pumpGate(tester);
      status.reportNetworkFailure();
      await settle(tester);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Retry'));
      await settle(tester);
      expect(find.byType(OfflineStateView), findsOneWidget);

      up = true;
      await tester.tap(find.widgetWithText(OutlinedButton, 'Retry'));
      await settle(tester);

      expect(find.text('the data'), findsOneWidget);
      expect(reconnects, 1);
    });

    testWidgets('a check that throws does not leave Retry disabled', (
      tester,
    ) async {
      // A status whose check blows up outright.
      final broken = _ThrowingStatus();
      addTearDown(broken.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(splashFactory: InkRipple.splashFactory),
          home: Scaffold(
            body: OfflineGate(
              status: broken,
              onReconnect: () {},
              child: const Text('the data'),
            ),
          ),
        ),
      );
      broken.reportNetworkFailure();
      await settle(tester);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Retry'));
      await settle(tester);

      expect(tester.takeException(), isNull);
      final retry = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, 'Retry'),
      );
      expect(retry.onPressed, isNotNull);
    });
  });

  for (final dark in [false, true]) {
    testWidgets('lays out without overflow in ${dark ? 'dark' : 'light'} '
        'mode at a small height', (tester) async {
      tester.view.physicalSize = const Size(360, 420);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await pumpGate(tester, dark: dark);
      status.reportNetworkFailure();
      await settle(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(OfflineStateView), findsOneWidget);
    });
  }
}

class _ThrowingStatus extends ConnectivityStatus {
  _ThrowingStatus()
    : super(
        checkDevice: () async => [ConnectivityResult.wifi],
        deviceChanges: () => const Stream.empty(),
      );

  @override
  Future<bool> retry() async => throw StateError('check blew up');
}
