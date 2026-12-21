import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/services/database_service.dart';
import 'package:mobo_todo/features/login/providers/login_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FailingDatabaseService extends DatabaseService {
  _FailingDatabaseService(this.error);

  final Object error;

  @override
  Future<List<String>> fetchDatabaseList(String url) async => throw error;
}

SocketException _socketError(String osMessage, int errno) =>
    SocketException('Connection failed', osError: OSError(osMessage, errno));

final _noRouteToHost = _socketError('No route to host', 113);
final _networkUnreachable = _socketError('Network is unreachable', 101);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// What the server-setup screen shows after fetching the database list of
  /// [host] (typed as the user would, no scheme) fails with [error].
  Future<String?> messageFor(
    WidgetTester tester, {
    required String host,
    required Object error,
    String protocol = 'http://',
  }) async {
    SharedPreferences.setMockInitialValues({});
    final provider = LoginProvider(
      databaseService: _FailingDatabaseService(error),
      prefillFromHistory: false,
    );
    provider
      ..setProtocol(protocol)
      ..urlController.text = host;

    await provider.fetchDatabaseList();
    final message = provider.errorMessage;

    // The request races a 15 s timeout that is never cancelled.
    await tester.pump(const Duration(seconds: 16));
    provider.dispose();
    return message;
  }

  group('a server on the local network that cannot be reached', () {
    testWidgets('"no route to host" is not blamed on the internet', (
      tester,
    ) async {
      final message = await messageFor(
        tester,
        host: '10.0.20.17:8019',
        error: _noRouteToHost,
      );

      expect(message, isNot(contains('internet')));
      expect(
        message,
        'Cannot reach 10.0.20.17:8019. Make sure the server is running and '
        'that your device is on the same Wi-Fi or VPN as the server.',
      );
    });

    testWidgets('"network is unreachable" says the same', (tester) async {
      final message = await messageFor(
        tester,
        host: '10.0.20.17:8019',
        error: _networkUnreachable,
      );

      expect(
        message,
        'Cannot reach 10.0.20.17:8019. Make sure the server is running and '
        'that your device is on the same Wi-Fi or VPN as the server.',
      );
    });

    for (final host in [
      '192.168.1.5',
      '172.16.0.1:8069',
      '172.31.255.255',
      '10.1.2.3',
      '169.254.10.20',
      'localhost:8069',
      'odoo.local',
      'odoo.home.arpa',
      'erp-server',
    ]) {
      testWidgets('$host counts as a local address', (tester) async {
        final message = await messageFor(
          tester,
          host: host,
          error: _noRouteToHost,
        );

        expect(message, startsWith('Cannot reach $host.'));
        expect(message, contains('same Wi-Fi or VPN'));
      });
    }
  });

  group('a server on the internet that cannot be reached', () {
    testWidgets('"network is unreachable" means the device is offline', (
      tester,
    ) async {
      final message = await messageFor(
        tester,
        host: 'demo.example.com',
        error: _networkUnreachable,
        protocol: 'https://',
      );

      expect(
        message,
        'No internet connection. Please check your network settings and try '
        'again.',
      );
    });

    testWidgets('"no route to host" means the server, not the device', (
      tester,
    ) async {
      final message = await messageFor(
        tester,
        host: 'demo.example.com',
        error: _noRouteToHost,
        protocol: 'https://',
      );

      expect(message, isNot(contains('internet connection')));
      expect(
        message,
        'Cannot reach demo.example.com. The server may be down or the '
        'address may be wrong. Please check the URL and try again.',
      );
    });

    for (final host in ['172.32.0.1', '8.8.8.8', '192.169.0.1']) {
      testWidgets('$host is not mistaken for a local address', (tester) async {
        final message = await messageFor(
          tester,
          host: host,
          error: _noRouteToHost,
        );

        expect(message, isNot(contains('same Wi-Fi or VPN')));
        expect(message, startsWith('Cannot reach $host.'));
      });
    }
  });

  group('other socket failures keep their own message', () {
    testWidgets('connection refused', (tester) async {
      final message = await messageFor(
        tester,
        host: '10.0.20.17:8019',
        error: _socketError('Connection refused', 111),
      );

      expect(message, startsWith('Connection refused.'));
    });

    testWidgets('host lookup failure', (tester) async {
      final message = await messageFor(
        tester,
        host: 'demo.exmaple.com',
        error: _socketError('Failed host lookup', 7),
        protocol: 'https://',
      );

      expect(message, startsWith('Server not found.'));
    });
  });

  group('a server that hides its database list', () {
    testWidgets('with nothing to fall back on, it says what Odoo says', (
      tester,
    ) async {
      // The binding's stand-in HTTP client answers the login page with a
      // 400, so the server picks no database, and nothing is remembered.
      final message = await messageFor(
        tester,
        host: 'erp.example.com',
        error: const DatabaseListingDisabledException(
          'The listing database is currently disabled.',
        ),
        protocol: 'https://',
      );

      expect(
        message,
        'The database manager has been disabled by the administrator',
      );
    });
  });
}
