import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/services/database_service.dart';
import 'package:mobo_todo/features/login/pages/login_layout.dart';
import 'package:mobo_todo/features/login/pages/server_setup_screen.dart';
import 'package:mobo_todo/features/login/providers/login_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Counts the requests the screen makes instead of hitting a server.
class _FakeDatabaseService extends DatabaseService {
  final List<String> requestedUrls = [];

  /// When set, every request fails with this.
  Object? failWith;

  @override
  Future<List<String>> fetchDatabaseList(String url) async {
    requestedUrls.add(url);
    if (failWith != null) throw failWith!;
    return ['db_one', 'db_two'];
  }
}

/// What [LoginProvider.fetchDatabaseList] reports for an unclassified error.
const _connectError =
    'Unable to connect to server. Please verify the server URL is correct.';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeDatabaseService service;
  late LoginProvider provider;

  final urlField = find.descendant(
    of: find.byType(LoginUrlTextField),
    matching: find.byType(TextFormField),
  );

  Future<void> pumpScreen(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    service = _FakeDatabaseService();
    provider = LoginProvider(
      databaseService: service,
      prefillFromHistory: false,
    );
    await tester.pumpWidget(
      MaterialApp(
        // The default ink-sparkle ripple loads a shader the test engine
        // cannot decode, which fails the test that taps the protocol menu.
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        home: ServerSetupScreen(provider: provider),
      ),
    );
    await tester.pump();
  }

  /// [LoginProvider.fetchDatabaseList] races the request against a 15 s
  /// timeout it never cancels; let it run out so the test ends with no timer
  /// pending.
  Future<void> drainTimers(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 16));

  /// Pumps [total] in short steps, so animations are driven frame by frame
  /// rather than skipped over in one jump.
  Future<void> pumpFor(WidgetTester tester, Duration total) async {
    const step = Duration(milliseconds: 50);
    var elapsed = Duration.zero;
    while (elapsed < total) {
      await tester.pump(step);
      elapsed += step;
    }
  }

  group('URL field debounce', () {
    testWidgets('does not fetch until the field has been idle for a second', (
      tester,
    ) async {
      await pumpScreen(tester);

      await tester.enterText(urlField, 'demo.example.com');
      expect(service.requestedUrls, isEmpty);

      await tester.pump(const Duration(milliseconds: 999));
      expect(
        service.requestedUrls,
        isEmpty,
        reason: 'one millisecond short of the delay',
      );

      await tester.pump(const Duration(milliseconds: 1));
      expect(service.requestedUrls, ['https://demo.example.com']);

      await drainTimers(tester);
      expect(service.requestedUrls, hasLength(1));
    });

    testWidgets('typing again inside the second restarts the wait', (
      tester,
    ) async {
      await pumpScreen(tester);

      await tester.enterText(urlField, 'demo.example.com');
      await tester.pump(const Duration(milliseconds: 600));

      await tester.enterText(urlField, 'demo2.example.com');
      await tester.pump(const Duration(milliseconds: 800));
      expect(
        service.requestedUrls,
        isEmpty,
        reason:
            '1400 ms after the first keystroke, but only 800 after the last',
      );

      await tester.pump(const Duration(milliseconds: 200));
      expect(service.requestedUrls, ['https://demo2.example.com']);

      await drainTimers(tester);
      expect(service.requestedUrls, hasLength(1));
    });

    testWidgets('a pasted full URL fetches once, after the delay', (
      tester,
    ) async {
      await pumpScreen(tester);

      // The field strips the scheme, flips the protocol selector and reports
      // the change to the screen more than once while doing so.
      await tester.enterText(urlField, 'http://demo.example.com');
      expect(provider.urlController.text, 'demo.example.com');
      expect(provider.selectedProtocol, 'http://');
      expect(
        service.requestedUrls,
        isEmpty,
        reason: 'protocol auto-detection must not fetch straight away',
      );

      await tester.pump(const Duration(milliseconds: 999));
      expect(service.requestedUrls, isEmpty);

      await tester.pump(const Duration(milliseconds: 1));
      await drainTimers(tester);
      expect(service.requestedUrls, ['http://demo.example.com']);
    });

    testWidgets('switching protocol waits for the same delay', (tester) async {
      await pumpScreen(tester);

      await tester.enterText(urlField, 'demo.example.com');
      await tester.pump(const Duration(seconds: 1));
      await drainTimers(tester);
      expect(service.requestedUrls, ['https://demo.example.com']);

      // The protocol menu opens 250 ms after the tap, then animates in.
      await tester.tap(find.text('https://'));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('http://'));
      await tester.pump();
      expect(provider.selectedProtocol, 'http://');

      await tester.pump(const Duration(milliseconds: 999));
      expect(service.requestedUrls, hasLength(1));

      await tester.pump(const Duration(milliseconds: 1));
      await drainTimers(tester);
      expect(service.requestedUrls, [
        'https://demo.example.com',
        'http://demo.example.com',
      ]);
    });

    testWidgets('never fetches for an invalid URL', (tester) async {
      await pumpScreen(tester);

      await tester.enterText(urlField, 'not a url');
      await pumpFor(tester, const Duration(seconds: 2));

      expect(service.requestedUrls, isEmpty);
      expect(find.text(_connectError), findsNothing);
      await drainTimers(tester);
    });

    testWidgets('clearing the field neither fetches nor reports an error', (
      tester,
    ) async {
      await pumpScreen(tester);

      await tester.enterText(urlField, 'demo.example.com');
      await tester.pump(const Duration(seconds: 1));
      await drainTimers(tester);
      expect(provider.urlCheck, isTrue);
      expect(service.requestedUrls, hasLength(1));

      await tester.enterText(urlField, '');
      await pumpFor(tester, const Duration(seconds: 2));

      expect(service.requestedUrls, hasLength(1));
      expect(provider.errorMessage, isNull);
      expect(find.text('Please enter a server URL first.'), findsNothing);
      expect(
        provider.urlCheck,
        isFalse,
        reason: 'the database list of the cleared URL must not linger',
      );
      expect(provider.dropdownItems, isEmpty);
      await drainTimers(tester);
    });

    testWidgets('a timer still pending when the screen goes away is harmless', (
      tester,
    ) async {
      await pumpScreen(tester);

      await tester.enterText(urlField, 'demo.example.com');
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pump(const Duration(seconds: 2));

      expect(service.requestedUrls, isEmpty);
      expect(tester.takeException(), isNull);
    });
  });

  group('URL field error line', () {
    /// Fetches against a server that fails, so the screen is showing a real
    /// error from the provider.
    Future<void> showFetchError(WidgetTester tester) async {
      service.failWith = Exception('boom');
      await tester.enterText(urlField, 'demo.example.com');
      await tester.pump(const Duration(seconds: 1));
      await pumpFor(tester, const Duration(milliseconds: 500));
      expect(find.text(_connectError), findsOneWidget);
      expect(provider.errorMessage, _connectError);
    }

    testWidgets('typing clears the error and it stays gone', (tester) async {
      await pumpScreen(tester);
      await showFetchError(tester);

      // Well inside the debounce, well past the 320 ms fade.
      await tester.enterText(urlField, 'demo.example.co');
      await pumpFor(tester, const Duration(milliseconds: 500));
      expect(find.text(_connectError), findsNothing);
      expect(provider.errorMessage, isNull);

      await tester.enterText(urlField, 'demo.example.c');
      await pumpFor(tester, const Duration(milliseconds: 400));
      expect(find.text(_connectError), findsNothing);
      expect(provider.errorMessage, isNull);

      await drainTimers(tester);
    });

    testWidgets('the error only fades out, it never fades back in', (
      tester,
    ) async {
      await pumpScreen(tester);
      await showFetchError(tester);

      await tester.enterText(urlField, 'demo.example.co');
      expect(
        provider.errorMessage,
        isNull,
        reason: 'the provider is the source of truth, not the screen copy',
      );

      // AnimatedSwitcher keeps the outgoing message in the tree while it
      // fades. A second copy appearing next to it means the screen put the
      // message back and a new fade-in has started.
      for (var frame = 0; frame < 20; frame++) {
        await tester.pump(const Duration(milliseconds: 30));
        expect(
          find.text(_connectError).evaluate().length,
          lessThanOrEqualTo(1),
          reason: 'frame $frame: the error was re-inserted while fading out',
        );
      }
      expect(find.text(_connectError), findsNothing);

      await drainTimers(tester);
    });

    testWidgets('an error from a new fetch still shows after typing stops', (
      tester,
    ) async {
      await pumpScreen(tester);
      await showFetchError(tester);

      await tester.enterText(urlField, 'other.example.com');
      await pumpFor(tester, const Duration(milliseconds: 500));
      expect(find.text(_connectError), findsNothing);

      await tester.pump(const Duration(milliseconds: 500));
      await pumpFor(tester, const Duration(milliseconds: 500));
      expect(service.requestedUrls.last, 'https://other.example.com');
      expect(find.text(_connectError), findsOneWidget);

      await drainTimers(tester);
    });
  });
}
