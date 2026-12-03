import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/services/session_service.dart';

void main() {
  final service = SessionService.instance;

  Map<String, dynamic> record({
    String sessionId = 'sess-abc',
    String userId = '7',
    String database = 'prod',
    String serverUrl = 'https://odoo.example.com',
    Object? sessionPayload,
    List<int>? allowedCompanyIds,
    bool? usesTwoFactor,
  }) {
    return {
      'sessionId': sessionId,
      'userId': userId,
      'username': 'alice@example.com',
      'userName': 'Alice',
      'database': database,
      'serverUrl': serverUrl,
      'partnerId': 12,
      'companyId': 3,
      'selectedCompanyId': 3,
      'allowedCompanyIds': allowedCompanyIds ?? [3, 4],
      'userLang': 'en_US',
      'userTz': 'Europe/Brussels',
      'isSystem': false,
      'serverVersion': '17.0+e',
      if (usesTwoFactor != null) 'usesTwoFactor': usesTwoFactor,
      if (sessionPayload != null) 'session': sessionPayload,
    };
  }

  group('buildSessionFromStoredAccount', () {
    test('remembers that an account signed in with a second factor', () {
      // Dropped on rebuild, this account came back looking ordinary, and
      // the next expiry was "refreshed" by replaying its password — which
      // a TOTP account cannot do, leaving it with an unusable session.
      final session = service.buildSessionFromStoredAccount(
        record(usesTwoFactor: true),
        'hunter2',
      );

      expect(session, isNotNull);
      expect(session!.usesTwoFactor, isTrue);
    });

    test('an ordinary account is not marked as two-factor', () {
      expect(
        service
            .buildSessionFromStoredAccount(record(), 'hunter2')!
            .usesTwoFactor,
        isFalse,
      );
      expect(
        service
            .buildSessionFromStoredAccount(
              record(usesTwoFactor: false),
              'hunter2',
            )!
            .usesTwoFactor,
        isFalse,
      );
    });

    test('rebuilds a usable session from the flat fields', () {
      final session = service.buildSessionFromStoredAccount(
        record(),
        'hunter2',
      );

      expect(session, isNotNull);
      expect(session!.userId, 7);
      expect(session.database, 'prod');
      expect(session.serverUrl, 'https://odoo.example.com');
      expect(session.selectedCompanyId, 3);
      expect(
        session.allowedCompanyIds,
        [3, 4],
        reason: 'the allowed-company list is what the flat fields alone lost',
      );
    });

    test('returns null when the record predates the richer payload', () {
      // Exactly the shape storeAccount used to write.
      final legacy = {
        'id': '7',
        'name': 'Alice',
        'email': 'alice@example.com',
        'url': 'https://odoo.example.com',
        'database': 'prod',
        'username': 'alice@example.com',
        'userId': '7',
        'userName': 'Alice',
        'serverUrl': 'https://odoo.example.com',
        // no sessionId
      };

      expect(service.buildSessionFromStoredAccount(legacy, 'hunter2'), isNull);
    });

    test('refuses to rebuild without a password', () {
      expect(service.buildSessionFromStoredAccount(record(), ''), isNull);
    });

    test('refuses a record missing its session id', () {
      expect(
        service.buildSessionFromStoredAccount(record(sessionId: ''), 'hunter2'),
        isNull,
      );
    });

    test('ignores a stored payload belonging to a different account', () {
      // Identity guard: a payload naming another user must not be trusted
      // just because it sits in this record.
      const foreign =
          '{"id":"sess-abc","userId":99,"partnerId":1,"companyId":1,'
          '"allowedCompanies":[1],"userLogin":"mallory","userName":"Mallory",'
          '"userLang":"en_US","userTz":"UTC","isSystem":false,'
          '"dbName":"prod","serverVersion":"17.0+e"}';

      final session = service.buildSessionFromStoredAccount(
        record(sessionPayload: foreign),
        'hunter2',
      );

      // Falls back to the flat fields rather than adopting the foreign one.
      expect(session, isNotNull);
      expect(session!.userId, 7);
      expect(session.odooSession.userLogin, 'alice@example.com');
    });

    test('survives a corrupt stored payload', () {
      final session = service.buildSessionFromStoredAccount(
        record(sessionPayload: 'not json at all'),
        'hunter2',
      );

      expect(session, isNotNull);
      expect(session!.userId, 7);
    });
  });
}
