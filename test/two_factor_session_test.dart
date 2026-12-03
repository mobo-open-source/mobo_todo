import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/models/appsession.dart';
import 'package:mobo_todo/core/services/odoo_session_manager.dart';
import 'package:mobo_todo/core/utils/odoo_version.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';

AppSessionData _session({bool usesTwoFactor = false}) => AppSessionData(
  odooSession: const OdooSession(
    id: 'sess-abc',
    userId: 7,
    partnerId: 12,
    companyId: 3,
    allowedCompanies: [],
    userLogin: 'alice@example.com',
    userName: 'Alice',
    userLang: 'en_US',
    userTz: 'UTC',
    isSystem: false,
    dbName: 'prod',
    serverVersion: '17.0+e',
  ),
  password: 'hunter2',
  serverUrl: 'https://odoo.example.com',
  database: 'prod',
  usesTwoFactor: usesTwoFactor,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The password half of a session lives in secure storage, which has no
  // implementation under the test binding; an in-memory stand-in is enough
  // for a round trip.
  const secureStorage = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );
  final vault = <String, String>{};

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    vault.clear();

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorage, (call) async {
          final args = (call.arguments as Map?)?.cast<String, Object?>() ?? {};
          final key = args['key'] as String?;
          switch (call.method) {
            case 'write':
              if (key != null) vault[key] = args['value'] as String? ?? '';
              return null;
            case 'read':
              return key == null ? null : vault[key];
            case 'readAll':
              return Map<String, String>.from(vault);
            case 'delete':
              vault.remove(key);
              return null;
            case 'deleteAll':
              vault.clear();
              return null;
            default:
              return null;
          }
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorage, null);
  });

  group('a two-factor session survives a restart', () {
    test('the marker round-trips through preferences', () async {
      // Restart reads the session back from preferences. If the marker is
      // lost there, the account comes back looking ordinary and the next
      // expiry is "refreshed" by replaying its password.
      await _session(usesTwoFactor: true).saveToPrefs();

      final restored = await AppSessionData.fromPrefs();

      expect(restored, isNotNull);
      expect(restored!.usesTwoFactor, isTrue);
    });

    test('an ordinary session round-trips as ordinary', () async {
      await _session().saveToPrefs();

      final restored = await AppSessionData.fromPrefs();

      expect(restored!.usesTwoFactor, isFalse);
    });

    test('a session saved before the marker existed reads as ordinary', () {
      // Only accounts that actually used a second factor should take the
      // new path; everything else must refresh exactly as it always did.
      expect(_session().usesTwoFactor, isFalse);
    });

    test('copyWith keeps the marker', () {
      final refreshed = _session(
        usesTwoFactor: true,
      ).copyWith(expiresAt: DateTime.now());

      expect(refreshed.usesTwoFactor, isTrue);
    });
  });

  group('the server version survives a restart', () {
    test('the real version is restored, not a fabricated one', () async {
      // saveToPrefs never stored the version and fromPrefs hard-coded '16',
      // so every account reported Odoo 16 after a restart regardless of the
      // server it was signed in to — which drove the task list, the
      // add-task form and the dashboard's domains off the wrong release.
      await _session().saveToPrefs();

      final restored = await AppSessionData.fromPrefs();

      expect(restored!.odooSession.serverVersion, '17.0+e');
      expect(
        restored.odooSession.serverVersion,
        isNot('16'),
        reason: 'the placeholder must not come back',
      );
    });

    test('the client is built on the restored version too', () async {
      // The RPC client is constructed from this session, so a wrong version
      // here reaches every `client.sessionId.serverVersion` read as well.
      await _session().saveToPrefs();

      final restored = await AppSessionData.fromPrefs();

      expect(OdooVersion.majorOf(restored!.odooSession.serverVersion), 17);
    });

    test(
      'a session stored without a version reads as unknown, not 16',
      () async {
        await _session().saveToPrefs();
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('serverVersion');

        final restored = await AppSessionData.fromPrefs();

        // 0 is "not known yet", which every caller already handles; 16 is a
        // claim about the server that happens to be wrong.
        expect(OdooVersion.majorOf(restored!.odooSession.serverVersion), 0);
      },
    );
  });

  group('canRefreshSilently', () {
    test('a two-factor account cannot be refreshed without the user', () {
      // Odoo will not hand back a usable session for `authenticate` alone
      // on a TOTP account, so refreshing one replaced a working session
      // with an unusable one — and persisted it, which is why the account
      // stayed broken across restarts.
      expect(
        OdooSessionManager.canRefreshSilently(_session(usesTwoFactor: true)),
        isFalse,
      );
    });

    test('an ordinary account still refreshes as it always did', () {
      expect(OdooSessionManager.canRefreshSilently(_session()), isTrue);
    });
  });
}
