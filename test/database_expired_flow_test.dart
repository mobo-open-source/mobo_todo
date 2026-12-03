import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobo_todo/app_entry.dart';
import 'package:mobo_todo/core/models/appsession.dart';
import 'package:mobo_todo/core/services/database_service.dart';
import 'package:mobo_todo/core/services/odoo_session_manager.dart';
import 'package:mobo_todo/core/services/session_service.dart';
import 'package:mobo_todo/core/utils/database_expiry.dart';
import 'package:mobo_todo/features/login/pages/credentials_screen.dart';
import 'package:mobo_todo/features/login/pages/login_layout.dart';
import 'package:mobo_todo/features/login/pages/server_setup_screen.dart';
import 'package:mobo_todo/features/login/providers/login_provider.dart';
import 'package:mobo_todo/features/login/utils/auth_failure.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _expiredMessage =
    'This database has expired. Please contact your administrator or Odoo to '
    'renew the subscription.';

class _FakeDatabaseService extends DatabaseService {
  final List<String> requestedUrls = [];

  @override
  Future<List<String>> fetchDatabaseList(String url) async {
    requestedUrls.add(url);
    return ['db_one', 'db_two'];
  }
}

/// A server that answers every request with [answer] and records the paths.
class _FakeOdoo {
  _FakeOdoo(this.answer);

  final Object? Function(String path, Map<String, dynamic> params) answer;
  final List<String> paths = [];

  OdooClient client() => OdooClient(
    'https://odoo.example.com',
    httpClient: MockClient((request) async {
      paths.add(request.url.path);
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final result = answer(
        request.url.path,
        Map<String, dynamic>.from(body['params'] as Map),
      );
      return http.Response(
        jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': result}),
        200,
      );
    }),
  );
}

AppSessionData _session() => AppSessionData(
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
);

/// The default ink-sparkle ripple loads a shader the test engine cannot
/// decode, which fails any test that taps something with a splash.
final _theme = ThemeData(splashFactory: NoSplash.splashFactory);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The password half of a session lives in secure storage, which has no
  // implementation under the test binding.
  const secureStorage = MethodChannel(
    'plugins.it_nomads.com/flutter_secure_storage',
  );

  // AppEntry starts connectivity monitoring, which listens on these.
  const connectivity = MethodChannel('dev.fluttercommunity.plus/connectivity');
  const connectivityStatus = MethodChannel(
    'dev.fluttercommunity.plus/connectivity_status',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(secureStorage, (call) async => null);
    // HapticsService, awaited before the screens move on.
    messenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => null,
    );
    messenger.setMockMethodCallHandler(
      connectivity,
      (call) async => <String>['wifi'],
    );
    messenger.setMockMethodCallHandler(
      connectivityStatus,
      (call) async => null,
    );
  });

  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(secureStorage, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    messenger.setMockMethodCallHandler(connectivity, null);
    messenger.setMockMethodCallHandler(connectivityStatus, null);
    OdooSessionManager.resetForTesting();
  });

  group('classification', () {
    test('the exception is the expired message, not a wrong database', () {
      const e = DatabaseExpiredException();

      expect(classifyAuthFailure(e), AuthFailure.databaseExpired);
      expect(authFailureMessage(e), _expiredMessage);
      expect(authFailureMessage(e), isNot(contains('Database access failed')));
      expect(OdooSessionManager.formatError(e), _expiredMessage);
    });

    test('is matched by type even before the 2FA heuristics', () {
      // Text that every string matcher in the classifier would take for
      // something else must not matter once the type is known.
      expect(
        classifyAuthFailure(const DatabaseExpiredException()),
        isNot(AuthFailure.twoFactorRequired),
      );
      expect(
        classifyAuthFailure(const DatabaseExpiredException()),
        isNot(AuthFailure.server),
      );
    });

    test('ordinary errors still classify as before', () {
      expect(
        classifyAuthFailure(Exception('invalid database')),
        AuthFailure.server,
      );
      expect(
        authFailureMessage(Exception('invalid database')),
        'Database access failed. Please verify the selected database is '
        'correct.',
      );
      expect(
        classifyAuthFailure(Exception('Access Denied')),
        AuthFailure.invalidCredentials,
      );
      expect(
        classifyAuthFailure(Exception('wrong login/password')),
        AuthFailure.invalidCredentials,
      );
      expect(
        classifyAuthFailure(Exception('database "x" does not exist')),
        AuthFailure.server,
      );
      expect(
        classifyAuthFailure(Exception('Failed host lookup')),
        AuthFailure.network,
      );
      expect(classifyAuthFailure(Exception('boom')), AuthFailure.unknown);
    });
  });

  group('LoginErrorDisplay', () {
    Future<Size> sizeFor(WidgetTester tester, String message) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 280,
                child: LoginErrorDisplay(error: message),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      return tester.getSize(find.byType(LoginErrorDisplay));
    }

    testWidgets('a short message keeps the minimum height', (tester) async {
      final size = await sizeFor(tester, 'Wrong password.');

      expect(size.height, 40);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the expiry message grows the row instead of overflowing', (
      tester,
    ) async {
      final size = await sizeFor(tester, _expiredMessage);

      expect(size.height, greaterThan(40));
      expect(find.text(_expiredMessage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('server-setup screen notice', () {
    late _FakeDatabaseService service;
    late LoginProvider provider;

    final urlField = find.descendant(
      of: find.byType(LoginUrlTextField),
      matching: find.byType(TextFormField),
    );

    Future<void> pumpScreen(
      WidgetTester tester, {
      String? initialError = _expiredMessage,
      String? initialUrl,
      String? initialDatabase,
      bool prefillFromHistory = false,
    }) async {
      service = _FakeDatabaseService();
      provider = LoginProvider(
        databaseService: service,
        prefillFromHistory: prefillFromHistory,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme,
          home: ServerSetupScreen(
            provider: provider,
            initialError: initialError,
            initialUrl: initialUrl,
            initialDatabase: initialDatabase,
          ),
        ),
      );
      await tester.pump();
    }

    /// The request in [LoginProvider.fetchDatabaseList] races a 15 s timeout
    /// it never cancels.
    Future<void> drainTimers(WidgetTester tester) =>
        tester.pump(const Duration(seconds: 16));

    testWidgets('is shown on arrival', (tester) async {
      await pumpScreen(tester);

      expect(find.text(_expiredMessage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await drainTimers(tester);
    });

    testWidgets('shows nothing when there is no reason to give', (
      tester,
    ) async {
      await pumpScreen(tester, initialError: null);

      expect(find.text(_expiredMessage), findsNothing);
      await drainTimers(tester);
    });

    testWidgets('is dropped when the URL is edited, and stays gone', (
      tester,
    ) async {
      await pumpScreen(tester);

      await tester.enterText(urlField, 'demo.example.com');
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(_expiredMessage), findsNothing);

      // The fetch that follows the edit must not bring it back either.
      await tester.pump(const Duration(seconds: 2));
      expect(service.requestedUrls, ['https://demo.example.com']);
      expect(find.text(_expiredMessage), findsNothing);
      await drainTimers(tester);
    });

    testWidgets('survives the database list loading by itself', (tester) async {
      // What a returning user gets: the last server is restored into the
      // field and its databases are fetched without a keystroke. The fetch
      // clears the provider's own message, which must not take the notice
      // with it.
      SharedPreferences.setMockInitialValues({
        'lastServerUrl': 'https://demo.example.com',
      });
      await pumpScreen(tester, prefillFromHistory: true);
      await tester.pump(const Duration(seconds: 2));

      expect(service.requestedUrls, ['https://demo.example.com']);
      expect(provider.dropdownItems, ['db_one', 'db_two']);
      expect(provider.errorMessage, isNull);
      expect(find.text(_expiredMessage), findsOneWidget);
      await drainTimers(tester);
    });

    testWidgets('survives a restored server and database', (tester) async {
      await pumpScreen(
        tester,
        initialUrl: 'https://demo.example.com',
        initialDatabase: 'db_one',
      );
      await tester.pump(const Duration(seconds: 2));

      expect(service.requestedUrls, isNotEmpty);
      expect(find.text(_expiredMessage), findsOneWidget);
      await drainTimers(tester);
    });

    testWidgets('is dropped when the protocol is changed', (tester) async {
      await pumpScreen(tester);

      await tester.tap(find.text('https://'));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('http://'));
      await tester.pump(const Duration(milliseconds: 400));

      expect(provider.selectedProtocol, 'http://');
      expect(find.text(_expiredMessage), findsNothing);
      await drainTimers(tester);
    });

    testWidgets('is dropped when the database is changed', (tester) async {
      await pumpScreen(
        tester,
        initialUrl: 'https://demo.example.com',
        initialDatabase: 'db_one',
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.text(_expiredMessage), findsOneWidget);

      await tester.tap(find.byType(LoginDropdownField));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('db_two'));
      await tester.pump(const Duration(milliseconds: 400));

      expect(provider.database, 'db_two');
      expect(find.text(_expiredMessage), findsNothing);
      await drainTimers(tester);
    });

    testWidgets('a failed fetch shows its own error over the notice', (
      tester,
    ) async {
      provider = LoginProvider(
        databaseService: _FailingService(),
        prefillFromHistory: false,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme,
          home: ServerSetupScreen(
            provider: provider,
            initialError: _expiredMessage,
          ),
        ),
      );
      await tester.pump();

      await tester.enterText(urlField, 'demo.example.com');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text(_expiredMessage), findsNothing);
      expect(provider.errorMessage, isNotNull);
      expect(find.text(provider.errorMessage!), findsOneWidget);
      await drainTimers(tester);
    });
  });

  group('sign-in refusing an expired database', () {
    late _FakeDatabaseService service;
    late LoginProvider setupProvider;

    setUp(() {
      OdooSessionManager.setAuthenticateForTesting(
        ({
          required serverUrl,
          required database,
          required username,
          required password,
        }) async => throw const DatabaseExpiredException(),
      );
    });

    Future<void> signIn(WidgetTester tester) async {
      await tester.enterText(find.byType(TextFormField).at(0), 'a@b.com');
      await tester.enterText(find.byType(TextFormField).at(1), 'secret');
      await tester.tap(find.byType(LoginButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    testWidgets('from the server-setup screen it goes back there with the '
        'message', (tester) async {
      service = _FakeDatabaseService();
      setupProvider = LoginProvider(
        databaseService: service,
        prefillFromHistory: false,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme,
          home: ServerSetupScreen(
            provider: setupProvider,
            initialUrl: 'https://demo.example.com',
            initialDatabase: 'db_one',
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(find.text(_expiredMessage), findsNothing);

      // A pushed route only comes on stage after its first frame.
      await tester.tap(find.widgetWithText(LoginButton, 'Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(CredentialsScreen), findsOneWidget);

      await signIn(tester);
      await tester.pump(const Duration(milliseconds: 500));

      expect(
        find.byType(CredentialsScreen),
        findsNothing,
        reason: 'the credentials screen closes itself',
      );
      expect(find.byType(ServerSetupScreen), findsOneWidget);
      expect(find.text(_expiredMessage), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pump(const Duration(seconds: 16));
    });

    testWidgets('with no server-setup screen beneath it shows the message '
        'inline', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme,
          home: CredentialsScreen(
            url: 'https://demo.example.com',
            database: 'db_one',
          ),
        ),
      );
      await tester.pump();

      await signIn(tester);

      expect(find.byType(CredentialsScreen), findsOneWidget);
      expect(find.text(_expiredMessage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the message is dropped again when the user edits a field', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme,
          home: CredentialsScreen(
            url: 'https://demo.example.com',
            database: 'db_one',
          ),
        ),
      );
      await tester.pump();
      await signIn(tester);
      expect(find.text(_expiredMessage), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(1), 'secre');
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text(_expiredMessage), findsNothing);
    });
  });

  group('LoginProvider.login', () {
    testWidgets('maps the exception to LoginResult.databaseExpired', (
      tester,
    ) async {
      OdooSessionManager.setAuthenticateForTesting(
        ({
          required serverUrl,
          required database,
          required username,
          required password,
        }) async => throw const DatabaseExpiredException(),
      );
      final provider = LoginProvider(prefillFromHistory: false)
        ..urlController.text = 'demo.example.com'
        ..emailController.text = 'a@b.com'
        ..passwordController.text = 'secret'
        ..database = 'db_one';

      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme,
          home: Form(
            key: provider.formKey,
            child: Builder(
              builder: (c) {
                context = c;
                return const SizedBox();
              },
            ),
          ),
        ),
      );

      final result = await provider.login(context);

      expect(result, LoginResult.databaseExpired);
      expect(provider.errorMessage, _expiredMessage);
      expect(provider.isLoading, isFalse);
      expect(provider.disableFields, isFalse);
      // Nothing was committed, so there is no session to find afterwards.
      expect(
        (await SharedPreferences.getInstance()).getBool('isLoggedIn'),
        isNull,
      );
      provider.dispose();
    });
  });

  group('restoring a saved session in the account switcher', () {
    setUp(() {
      OdooSessionManager.setSessionForTesting(_session());
    });

    test('reports an expired database', () async {
      final odoo = _FakeOdoo(
        (path, params) => {'uid': 7, 'expiration_date': '2000-01-01 00:00:00'},
      );
      OdooSessionManager.setClientForTesting(odoo.client());

      expect(await SessionService.instance.isRestoredDatabaseExpired(), isTrue);
      expect(odoo.paths, ['/web/session/get_session_info']);
    });

    test('lets a valid, or Community, database through', () async {
      var info = <String, Object?>{
        'uid': 7,
        'expiration_date': '2999-12-31 00:00:00',
      };
      final odoo = _FakeOdoo((path, params) => info);
      OdooSessionManager.setClientForTesting(odoo.client());

      expect(
        await SessionService.instance.isRestoredDatabaseExpired(),
        isFalse,
      );

      info = {'uid': 7};
      expect(
        await SessionService.instance.isRestoredDatabaseExpired(),
        isFalse,
      );
    });

    test('fails open when the server cannot be asked', () async {
      OdooSessionManager.setClientForTesting(
        OdooClient(
          'https://odoo.example.com',
          httpClient: MockClient((_) async => throw http.ClientException('x')),
        ),
      );

      expect(
        await SessionService.instance.isRestoredDatabaseExpired(),
        isFalse,
      );
    });
  });

  group('app start gate', () {
    Future<void> signInSavedSession(_FakeOdoo odoo) async {
      SharedPreferences.setMockInitialValues({'isLoggedIn': true});
      // Initialised before a session exists, so it does not file this one
      // away as a saved account (which would send the server-setup screen
      // off to fetch that account's database list).
      await SessionService.instance.initialize();
      final session = _session();
      OdooSessionManager.setSessionForTesting(session);
      OdooSessionManager.setClientForTesting(odoo.client());
      SessionService.instance.updateSession(session);
    }

    tearDown(() {
      SessionService.instance.clearSession();
    });

    testWidgets('an expired session is signed out and told why', (
      tester,
    ) async {
      final odoo = _FakeOdoo(
        (path, params) => {'uid': 7, 'expiration_date': '2000-01-01 00:00:00'},
      );
      await tester.runAsync(() => signInSavedSession(odoo));

      await tester.pumpWidget(MaterialApp(theme: _theme, home: AppEntry()));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(ServerSetupScreen), findsOneWidget);
      expect(find.text(_expiredMessage), findsOneWidget);

      // Asked for the session info, and checked it before anything else: the
      // module and access checks never ran.
      expect(odoo.paths, ['/web/session/get_session_info']);

      // Signed out — this account only.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('isLoggedIn'), isNull);

      await tester.pump(const Duration(seconds: 16));
    });

    testWidgets('a valid session goes on to the module check instead', (
      tester,
    ) async {
      // Reports the To-do module as missing, which signs the session out
      // with its own, different message — proof the expiry check let it
      // through to the checks that follow.
      final odoo = _FakeOdoo((path, params) {
        if (path == '/web/session/get_session_info') {
          return {'uid': 7, 'expiration_date': '2999-12-31 00:00:00'};
        }
        return 0;
      });
      await tester.runAsync(() => signInSavedSession(odoo));

      await tester.pumpWidget(MaterialApp(theme: _theme, home: AppEntry()));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(odoo.paths.first, '/web/session/get_session_info');
      expect(odoo.paths, contains('/web/dataset/call_kw'));
      expect(find.text(_expiredMessage), findsNothing);

      await tester.pump(const Duration(seconds: 16));
    });
  });
}

class _FailingService extends DatabaseService {
  @override
  Future<List<String>> fetchDatabaseList(String url) async =>
      throw Exception('boom');
}
