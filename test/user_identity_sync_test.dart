import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/models/appsession.dart';
import 'package:mobo_todo/core/services/odoo_session_manager.dart';
import 'package:mobo_todo/core/services/session_service.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';

OdooSession _odooSession({String name = 'Old Name', int userId = 7}) =>
    OdooSession(
      id: 'sess-1',
      userId: userId,
      partnerId: 12,
      companyId: 3,
      allowedCompanies: [Company(id: 3, name: 'Acme')],
      userLogin: 'alice@example.com',
      userName: name,
      userLang: 'en_US',
      userTz: 'UTC',
      isSystem: false,
      dbName: 'prod',
      serverVersion: '20.0',
    );

AppSessionData _session({String name = 'Old Name', int userId = 7}) =>
    AppSessionData(
      odooSession: _odooSession(name: name, userId: userId),
      password: 'pw',
      serverUrl: 'https://odoo.example.com',
      database: 'prod',
    );

/// Shaped like what `SessionService.storeAccount` writes.
Map<String, dynamic> _storedAccount({
  String name = 'Old Name',
  String userId = '7',
  String? image = 'OLDIMAGE',
}) => {
  'id': userId,
  'userId': userId,
  'name': name,
  'userName': name,
  'username': 'alice@example.com',
  'url': 'https://odoo.example.com',
  'serverUrl': 'https://odoo.example.com',
  'database': 'prod',
  'sessionId': 'sess-1',
  'imageBase64': image,
  'partnerId': 12,
  'companyId': 3,
  'serverVersion': '20.0',
  'session': jsonEncode(_odooSession(name: name).toJson()),
};

void main() {
  final service = SessionService.instance;

  Map<String, dynamic> stored() => service.storedAccounts.first;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    OdooSessionManager.resetForTesting();
    OdooSessionManager.setSessionForTesting(_session());
    // The same wiring SessionService.initialize() installs.
    OdooSessionManager.setSessionCallbacks(
      onSessionUpdated: service.updateSession,
    );
    service.updateSession(_session());
    service.storedAccounts
      ..clear()
      ..add(_storedAccount());
  });

  tearDown(() {
    OdooSessionManager.resetForTesting();
    service.storedAccounts.clear();
  });

  group('a changed name', () {
    test('reaches the active session', () async {
      await service.updateCurrentUserIdentity(name: 'New Name');

      final session = await OdooSessionManager.getCurrentSession();
      expect(session!.odooSession.userName, 'New Name');
      expect(
        service.currentSession!.odooSession.userName,
        'New Name',
        reason: 'what SessionService hands to the rest of the app',
      );
    });

    test('keeps the rest of the session as it was', () async {
      await service.updateCurrentUserIdentity(name: 'New Name');

      final session = (await OdooSessionManager.getCurrentSession())!;
      expect(session.odooSession.id, 'sess-1');
      expect(session.odooSession.userId, 7);
      expect(session.odooSession.allowedCompanies.single.id, 3);
      expect(session.odooSession.serverVersion, '20.0');
    });

    test('reaches the switch-account record', () async {
      await service.updateCurrentUserIdentity(name: 'New Name');

      expect(stored()['userName'], 'New Name');
      expect(stored()['name'], 'New Name');
    });

    test('reaches the session payload a switch back restores from', () async {
      // The record's embedded session is what buildSessionFromStoredAccount
      // restores. Left stale, switching away and back would bring the old
      // name straight back.
      await service.updateCurrentUserIdentity(name: 'New Name');

      final payload =
          jsonDecode(stored()['session'] as String) as Map<String, dynamic>;
      expect(payload['userName'], 'New Name');
      expect(payload['id'], 'sess-1');
      expect(payload['userId'], 7);

      final restored = service.buildSessionFromStoredAccount(stored(), 'pw');
      expect(restored!.odooSession.userName, 'New Name');
    });

    test('is written to disk, not just held in memory', () async {
      await service.updateCurrentUserIdentity(name: 'New Name');

      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList('stored_accounts')!;
      expect(jsonDecode(saved.single)['userName'], 'New Name');
    });

    test('ignores null and blank names', () async {
      await service.updateCurrentUserIdentity(name: null);
      await service.updateCurrentUserIdentity(name: '   ');

      expect(stored()['userName'], 'Old Name');
      expect(
        (await OdooSessionManager.getCurrentSession())!.odooSession.userName,
        'Old Name',
      );
    });

    test('is trimmed', () async {
      await service.updateCurrentUserIdentity(name: '  New Name  ');
      expect(stored()['userName'], 'New Name');
    });
  });

  group('a changed photo', () {
    test('reaches the switch-account record', () async {
      await service.updateCurrentUserIdentity(
        imageBase64: 'NEWIMAGE',
        updateImage: true,
      );

      expect(stored()['imageBase64'], 'NEWIMAGE');
    });

    test('a removed photo clears it', () async {
      await service.updateCurrentUserIdentity(
        imageBase64: null,
        updateImage: true,
      );

      expect(stored()['imageBase64'], isNull);
    });

    test('is left alone when the image field was not read', () async {
      // A read that never asked for the image says nothing about the photo,
      // so it must not be mistaken for "removed".
      await service.updateCurrentUserIdentity(name: 'New Name');

      expect(stored()['imageBase64'], 'OLDIMAGE');
    });

    test('does not touch the session', () async {
      await service.updateCurrentUserIdentity(
        imageBase64: 'NEWIMAGE',
        updateImage: true,
      );

      expect(
        (await OdooSessionManager.getCurrentSession())!.odooSession.userName,
        'Old Name',
      );
    });
  });

  group('listeners', () {
    test('are told when the record changes', () async {
      var notified = 0;
      void listener() => notified++;
      service.addListener(listener);
      addTearDown(() => service.removeListener(listener));

      await service.updateCurrentUserIdentity(name: 'New Name');

      expect(notified, greaterThan(0));
    });

    test('are not woken and nothing is rewritten when nothing changed', () async {
      var notified = 0;
      void listener() => notified++;
      service.addListener(listener);
      addTearDown(() => service.removeListener(listener));

      await service.updateCurrentUserIdentity(
        name: 'Old Name',
        imageBase64: 'OLDIMAGE',
        updateImage: true,
      );

      expect(notified, 0);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('stored_accounts'), isNull);
    });
  });

  group('the account the values belong to', () {
    test('values read for another account are dropped', () async {
      // The profile read is async; if the user switched accounts while it was
      // in flight, the name it returns belongs to the account they left.
      await service.updateCurrentUserIdentity(
        name: 'Someone Else',
        imageBase64: 'OTHERIMAGE',
        updateImage: true,
        userId: 99,
      );

      expect(stored()['userName'], 'Old Name');
      expect(stored()['imageBase64'], 'OLDIMAGE');
      expect(
        (await OdooSessionManager.getCurrentSession())!.odooSession.userName,
        'Old Name',
      );
    });

    test('only the matching saved account is changed', () async {
      service.storedAccounts.add(_storedAccount(name: 'Bob', userId: '8'));

      await service.updateCurrentUserIdentity(name: 'New Name', userId: 7);

      expect(service.storedAccounts[0]['userName'], 'New Name');
      expect(service.storedAccounts[1]['userName'], 'Bob');
    });

    test('an account missing from the saved list does not throw', () async {
      service.storedAccounts.clear();

      await service.updateCurrentUserIdentity(name: 'New Name');

      expect(
        (await OdooSessionManager.getCurrentSession())!.odooSession.userName,
        'New Name',
        reason: 'the live session still follows the rename',
      );
    });

    test('with no session it does nothing', () async {
      OdooSessionManager.setSessionForTesting(null);

      await service.updateCurrentUserIdentity(name: 'New Name');

      expect(stored()['userName'], 'Old Name');
    });
  });

  group('a record without the session payload', () {
    test('still gets its flat name updated', () async {
      service.storedAccounts
        ..clear()
        ..add(_storedAccount()..remove('session'));

      await service.updateCurrentUserIdentity(name: 'New Name');

      expect(stored()['userName'], 'New Name');
      expect(stored().containsKey('session'), isFalse);
    });
  });
}
