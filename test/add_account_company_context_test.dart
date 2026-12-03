import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/models/appsession.dart';
import 'package:mobo_todo/core/services/odoo_session_manager.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';

AppSessionData _session({
  int userId = 7,
  int companyId = 3,
  List<int> allowedCompanyIds = const [],
}) => AppSessionData(
  odooSession: OdooSession(
    id: 'sess-abc',
    userId: userId,
    partnerId: 12,
    companyId: companyId,
    allowedCompanies: const [],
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
  allowedCompanyIds: allowedCompanyIds,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const secureStorage = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );
  final vault = <String, String>{};

  setUp(() {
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
            default:
              return null;
          }
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorage, null);
  });

  group('companyScopeFor', () {
    test('a session uses its own companies', () {
      expect(
        OdooSessionManager.companyScopeFor(
          _session(allowedCompanyIds: const [3, 4]),
          storedFallback: const [91, 92],
        ),
        [3, 4],
      );
    });

    test('a session with none does not inherit the stored ones', () {
      // Adding an account publishes the new session before its companies
      // are known. The stored preference is global, so it still described
      // the account signed in before — and the new user's first calls named
      // companies they have no access to. Odoo refused them, and that
      // refusal surfaced as "this user account does not have To-do access"
      // for an account that logs in perfectly well on its own.
      final scope = OdooSessionManager.companyScopeFor(
        _session(userId: 55, companyId: 7),
        storedFallback: const [91, 92],
      );

      expect(scope, isEmpty, reason: 'empty means "let the server decide"');
      expect(scope, isNot(contains(91)));
      expect(scope, isNot(contains(92)));
    });

    test('with no session at all the stored ones are the only clue', () {
      expect(
        OdooSessionManager.companyScopeFor(null, storedFallback: const [5]),
        [5],
      );
    });
  });
}
