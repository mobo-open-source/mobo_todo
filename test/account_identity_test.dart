import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/services/session_service.dart';

Map<String, dynamic> _account({
  String userId = '2',
  String serverUrl = 'https://one.odoo.com',
  String database = 'prod',
  String userName = 'Mitchell Admin',
}) => {
  'userId': userId,
  'id': userId,
  'serverUrl': serverUrl,
  'url': serverUrl,
  'database': database,
  'userName': userName,
};

void main() {
  group('which stored row is this account', () {
    test('the same user on the same server and database matches', () {
      expect(SessionService.isSameAccount(_account(), _account()), isTrue);
    });

    test('the same user id on a different server is a different account', () {
      // This is the case that broke removal: `admin` is user 2 on
      // practically every Odoo database, so matching on the user id alone
      // found whichever row was stored first. Removing the second account
      // silently removed the first, and the row actually tapped stayed.
      expect(
        SessionService.isSameAccount(
          _account(serverUrl: 'https://one.odoo.com'),
          _account(serverUrl: 'https://two.odoo.com'),
        ),
        isFalse,
      );
    });

    test('the same user on the same server but another database differs', () {
      expect(
        SessionService.isSameAccount(
          _account(database: 'prod'),
          _account(database: 'staging'),
        ),
        isFalse,
      );
    });

    test('different users on one server differ', () {
      expect(
        SessionService.isSameAccount(
          _account(userId: '2'),
          _account(userId: '7'),
        ),
        isFalse,
      );
    });

    test('a user id stored as a number matches one stored as a string', () {
      // These records round-trip through JSON, where the id may have been
      // written either way.
      final numeric = Map<String, dynamic>.from(_account())
        ..['userId'] = 2
        ..['id'] = 2;

      expect(SessionService.isSameAccount(numeric, _account()), isTrue);
    });

    test('a record carrying only the legacy keys still matches', () {
      // Older rows were written with `id`/`url` rather than
      // `userId`/`serverUrl`.
      final legacy = {
        'id': '2',
        'url': 'https://one.odoo.com',
        'database': 'prod',
      };

      expect(SessionService.isSameAccount(legacy, _account()), isTrue);
    });
  });
}
