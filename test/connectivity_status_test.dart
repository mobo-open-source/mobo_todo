import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mobo_todo/core/services/connectivity_service.dart';
import 'package:mobo_todo/core/services/connectivity_status.dart';

void main() {
  late StreamController<List<ConnectivityResult>> device;
  late List<ConnectivityResult> deviceNow;
  late ConnectivityStatus status;
  var notifications = 0;

  setUp(() {
    device = StreamController<List<ConnectivityResult>>.broadcast();
    deviceNow = [ConnectivityResult.wifi];
    notifications = 0;
    status = ConnectivityStatus(
      checkDevice: () async => deviceNow,
      deviceChanges: () => device.stream,
    )..addListener(() => notifications++);
  });

  tearDown(() async {
    status.dispose();
    await device.close();
  });

  Future<void> deviceBecomes(List<ConnectivityResult> results) async {
    deviceNow = results;
    device.add(results);
    await Future<void>.delayed(Duration.zero);
  }

  group('the device signal', () {
    test('starts online', () {
      expect(status.isOffline, isFalse);
    });

    test('no network at all is offline, and says it is the device', () async {
      await status.start();
      await deviceBecomes([ConnectivityResult.none]);

      expect(status.isOffline, isTrue);
      expect(status.isDeviceOffline, isTrue);
    });

    test('is already offline when the app starts without a network', () async {
      deviceNow = [ConnectivityResult.none];
      await status.start();

      expect(status.isOffline, isTrue);
    });

    test('any network at all is not offline', () async {
      await status.start();
      await deviceBecomes([ConnectivityResult.mobile, ConnectivityResult.vpn]);

      expect(status.isOffline, isFalse);
    });

    test('the network coming back clears it', () async {
      await status.start();
      await deviceBecomes([ConnectivityResult.none]);
      await deviceBecomes([ConnectivityResult.wifi]);

      expect(status.isOffline, isFalse);
    });
  });

  group('the request signal', () {
    test('a failed request is offline, but not the device being offline', () {
      status.reportNetworkFailure();

      expect(status.isOffline, isTrue);
      expect(status.isDeviceOffline, isFalse);
    });

    test('a request that got through clears it', () {
      status.reportNetworkFailure();
      status.reportReachable();

      expect(status.isOffline, isFalse);
    });

    test('listeners are told once per change, not once per report', () {
      status.reportNetworkFailure();
      status.reportNetworkFailure();
      status.reportNetworkFailure();
      expect(notifications, 1);

      status.reportReachable();
      status.reportReachable();
      expect(notifications, 2);
    });

    test(
      'a request that got through outranks a stale device reading',
      () async {
        await status.start();
        await deviceBecomes([ConnectivityResult.none]);

        status.reportReachable();

        expect(status.isOffline, isFalse);
      },
    );

    test(
      'a network coming back gives a failed request a fresh chance',
      () async {
        await status.start();
        status.reportNetworkFailure();

        await deviceBecomes([ConnectivityResult.mobile]);

        expect(status.isOffline, isFalse);
      },
    );
  });

  group('retry', () {
    test('clears a failed request when the device is connected', () async {
      status.reportNetworkFailure();

      final online = await status.retry();

      expect(online, isTrue);
      expect(status.isOffline, isFalse);
    });

    test('stays offline when the device still has no network', () async {
      deviceNow = [ConnectivityResult.none];

      final online = await status.retry();

      expect(online, isFalse);
      expect(status.isOffline, isTrue);
    });

    test(
      'tells listeners when the reason changes, though it stays offline',
      () async {
        status.reportNetworkFailure();
        final before = notifications;
        deviceNow = [ConnectivityResult.none];

        await status.retry();

        expect(status.isOffline, isTrue);
        expect(status.isDeviceOffline, isTrue);
        expect(notifications, greaterThan(before));
      },
    );

    test('fails open when connectivity cannot be read', () async {
      final broken = ConnectivityStatus(
        checkDevice: () async => throw StateError('no platform channel'),
        deviceChanges: () => const Stream.empty(),
      );
      addTearDown(broken.dispose);
      broken.reportNetworkFailure();

      expect(await broken.retry(), isTrue);
    });
  });

  group('which errors mean "could not reach the server"', () {
    test('transport failures do', () {
      expect(
        ConnectivityStatus.isNetworkFailure(const SocketException('x')),
        isTrue,
      );
      expect(
        ConnectivityStatus.isNetworkFailure(TimeoutException('x')),
        isTrue,
      );
      expect(
        ConnectivityStatus.isNetworkFailure(http.ClientException('x')),
        isTrue,
      );
      expect(
        ConnectivityStatus.isNetworkFailure(NoInternetException('x')),
        isTrue,
      );
      expect(
        ConnectivityStatus.isNetworkFailure(ServerUnreachableException('x')),
        isTrue,
      );
    });

    test('an answer from the server, even a failing one, does not', () {
      expect(
        ConnectivityStatus.isNetworkFailure(Exception('Access Denied')),
        isFalse,
      );
      expect(ConnectivityStatus.isNetworkFailure(StateError('bad')), isFalse);
      expect(
        ConnectivityStatus.isNetworkFailure(const FormatException('x')),
        isFalse,
      );
    });
  });

  group('retry verifies the server instead of trusting the device', () {
    late int probes;
    Future<void> Function() probeBody = () async {};

    setUp(() {
      probes = 0;
      probeBody = () async {};
      status.serverProbe = () {
        probes++;
        return probeBody();
      };
    });

    test(
      'a connected device with an unreachable server stays offline',
      () async {
        status.reportNetworkFailure();
        probeBody = () async => throw const SocketException('no route');

        final online = await status.retry();

        // The old behaviour cleared the flag here, dismissing the offline view
        // for a server that could not be reached.
        expect(online, isFalse);
        expect(status.isOffline, isTrue);
        expect(status.isDeviceOffline, isFalse);
        expect(probes, 1);
      },
    );

    test('a server that answers brings it back', () async {
      status.reportNetworkFailure();

      expect(await status.retry(), isTrue);
      expect(status.isOffline, isFalse);
    });

    test('a server that answers with an error is still reachable', () async {
      status.reportNetworkFailure();
      probeBody = () async => throw StateError('Odoo Server Error');

      expect(await status.retry(), isTrue);
      expect(status.isOffline, isFalse);
    });

    test('a probe that never answers counts as unreachable', () async {
      final slow = ConnectivityStatus(
        checkDevice: () async => deviceNow,
        deviceChanges: () => device.stream,
        probeTimeout: const Duration(milliseconds: 20),
      )..serverProbe = () => Completer<void>().future;
      addTearDown(slow.dispose);
      slow.reportNetworkFailure();

      expect(await slow.retry(), isFalse);
      expect(slow.isOffline, isTrue);
    });

    test('with no network at all, the server is not even tried', () async {
      deviceNow = [ConnectivityResult.none];

      expect(await status.retry(), isFalse);
      expect(probes, 0);
    });

    test('overlapping retries share one probe', () async {
      status.reportNetworkFailure();
      final gate = Completer<void>();
      probeBody = () => gate.future;

      final first = status.retry();
      final second = status.retry();
      await Future<void>.delayed(Duration.zero);
      gate.complete();

      expect(await first, isTrue);
      expect(await second, isTrue);
      expect(probes, 1);
    });

    test('a network appearing is verified before it is believed', () async {
      await status.start();
      await deviceBecomes([ConnectivityResult.none]);
      expect(status.isOffline, isTrue);

      final answer = Completer<void>();
      probeBody = () => answer.future;
      await deviceBecomes([ConnectivityResult.wifi]);

      // The interface is up, but nothing has shown the server is reachable.
      expect(status.isOffline, isTrue);
      expect(probes, 1);

      answer.complete();
      await Future<void>.delayed(Duration.zero);
      expect(status.isOffline, isFalse);
    });

    test(
      'a network appearing that still cannot reach the server stays offline',
      () async {
        await status.start();
        await deviceBecomes([ConnectivityResult.none]);
        probeBody = () async => throw const SocketException('no route');

        await deviceBecomes([ConnectivityResult.wifi]);
        await Future<void>.delayed(Duration.zero);

        expect(status.isOffline, isTrue);
        expect(status.isDeviceOffline, isFalse);
      },
    );
  });

  group('recovering by itself', () {
    testWidgets('keeps checking while offline and stops once it is back', (
      tester,
    ) async {
      var probes = 0;
      var serverUp = false;
      final polling =
          ConnectivityStatus(
              checkDevice: () async => [ConnectivityResult.wifi],
              deviceChanges: () => const Stream.empty(),
              recoveryInterval: const Duration(seconds: 5),
            )
            ..serverProbe = () async {
              probes++;
              if (!serverUp) throw const SocketException('down');
            };
      addTearDown(polling.dispose);

      polling.reportNetworkFailure();
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 5));
      expect(polling.isOffline, isTrue);
      expect(probes, 2);

      serverUp = true;
      await tester.pump(const Duration(seconds: 5));
      expect(polling.isOffline, isFalse);
      expect(probes, 3);

      // Back online: no more checks.
      await tester.pump(const Duration(seconds: 30));
      expect(probes, 3);
    });

    testWidgets('does not poll when there is nothing to probe with', (
      tester,
    ) async {
      status.reportNetworkFailure();
      await tester.pump(const Duration(minutes: 1));

      // Still offline: with no probe it is the requests that decide.
      expect(status.isOffline, isTrue);
    });
  });
}
