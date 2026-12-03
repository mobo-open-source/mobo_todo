import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobo_todo/core/utils/database_expiry.dart';
import 'package:odoo_rpc/odoo_rpc.dart';

void main() {
  group('DatabaseExpiredException', () {
    test('reads as exactly the message shown to the user', () {
      const e = DatabaseExpiredException();

      expect(
        e.toString(),
        'This database has expired. Please contact your administrator or Odoo '
        'to renew the subscription.',
      );
      expect(e.toString(), DatabaseExpiredException.message);
    });
  });

  group('DatabaseExpiry.hasExpired', () {
    // Noon UTC on 15 June 2025, so "12 hours" lands on midnight boundaries.
    final now = DateTime.utc(2025, 6, 15, 12);

    bool expired(Object? value, {DateTime? at}) =>
        DatabaseExpiry.hasExpired(value, now: at ?? now);

    test('a date in the past has expired', () {
      expect(expired('2025-06-10 08:30:00'), isTrue);
    });

    test('a date in the future has not', () {
      expect(expired('2025-07-01 00:00:00'), isFalse);
    });

    test('a bare date counts as midnight UTC', () {
      expect(expired('2025-06-10'), isTrue);
      expect(expired('2025-06-20'), isFalse);
    });

    test('the very moment of expiry has expired', () {
      expect(expired('2025-06-15 12:00:00'), isTrue);
    });

    // The Odoo web client's rule is Math.round(daysLeft) <= 0, so the line is
    // half a day: just under it is expired, exactly on it is not.
    test('11 h 59 min left counts as expired', () {
      expect(expired('2025-06-15 23:59:00'), isTrue);
    });

    test('exactly 12 h left does not', () {
      expect(expired('2025-06-16 00:00:00'), isFalse);
      expect(expired('2025-06-16'), isFalse);
    });

    test('12 h past has expired', () {
      expect(expired('2025-06-15 00:00:00'), isTrue);
    });

    test('a day left has not', () {
      expect(expired('2025-06-16 12:00:00'), isFalse);
    });

    test('accepts the ISO "T" form', () {
      expect(expired('2025-06-10T08:30:00'), isTrue);
      expect(expired('2025-06-20T08:30:00'), isFalse);
    });

    test('ignores a fractional-second or zone tail', () {
      expect(expired('2025-06-10T08:30:00.123456'), isTrue);
      expect(expired('2025-06-10 08:30:00Z'), isTrue);
      expect(expired('2025-06-10T08:30:00+02:00'), isTrue);
      expect(expired('2025-06-20T08:30:00.999Z'), isFalse);
    });

    test('anything that is not a date string is not expired', () {
      expect(expired(null), isFalse);
      expect(expired(false), isFalse);
      expect(expired(true), isFalse);
      expect(expired(''), isFalse);
      expect(expired('never'), isFalse);
      expect(expired(20200101), isFalse);
      expect(expired(const ['2020-01-01']), isFalse);
      expect(expired(' 2020-01-01'), isFalse);
      expect(expired('01/01/2020'), isFalse);
      expect(expired('2020-1-1'), isFalse);
    });

    // Each of these would roll over into a real, long-past date if it were
    // parsed as written, and so read as expired.
    test('a date that does not exist is not expired', () {
      expect(expired('2020-13-01'), isFalse, reason: 'month 13');
      expect(expired('2020-00-10'), isFalse, reason: 'month 0');
      expect(expired('2020-02-30'), isFalse, reason: '30 February');
      expect(expired('2021-02-29'), isFalse, reason: 'not a leap year');
      expect(expired('2020-04-31'), isFalse, reason: '31 April');
      expect(expired('2020-01-00'), isFalse, reason: 'day 0');
      expect(expired('2020-01-01 24:00:00'), isFalse, reason: 'hour 24');
      expect(expired('2020-01-01 10:60:00'), isFalse, reason: 'minute 60');
      expect(expired('2020-01-01 10:00:60'), isFalse, reason: 'second 60');
    });

    test('a leap day that does exist is read as written', () {
      expect(expired('2024-02-29'), isTrue);
    });

    test('a non-UTC clock gives the same answer', () {
      final local = now.toLocal();

      for (final value in [
        '2025-06-15 23:59:00',
        '2025-06-16 00:00:00',
        '2025-06-15 00:00:00',
        '2025-07-01',
      ]) {
        expect(
          expired(value, at: local),
          expired(value),
          reason: '$value judged from a local-time clock',
        );
      }
    });

    test('uses the real clock when none is given', () {
      expect(DatabaseExpiry.hasExpired('2000-01-01'), isTrue);
      expect(DatabaseExpiry.hasExpired('2999-12-31'), isFalse);
    });
  });

  group('DatabaseExpiry.check', () {
    const past = '2000-01-01 00:00:00';
    const future = '2999-12-31 00:00:00';

    late int parameterReads;

    Future<dynamic> parameter(Object? value) async {
      parameterReads++;
      return value;
    }

    Future<bool> check({
      required Future<dynamic> Function() info,
      Object? parameterValue,
    }) => DatabaseExpiry.check(
      readSessionInfo: info,
      readParameter: () => parameter(parameterValue),
    );

    setUp(() => parameterReads = 0);

    test('expired', () async {
      expect(
        await check(info: () async => {'uid': 2, 'expiration_date': past}),
        isTrue,
      );
      expect(parameterReads, 0);
    });

    test('valid', () async {
      expect(
        await check(info: () async => {'uid': 2, 'expiration_date': future}),
        isFalse,
      );
      expect(parameterReads, 0);
    });

    test('a map without the key (Community) is not expired and does not '
        'read the parameter', () async {
      expect(await check(info: () async => {'uid': 2}), isFalse);
      expect(parameterReads, 0);
    });

    test(
      'a false value is not expired and does not read the parameter',
      () async {
        expect(
          await check(info: () async => {'expiration_date': false}),
          isFalse,
        );
        expect(parameterReads, 0);
      },
    );

    test('an answer that is not a map is not expired and does not read the '
        'parameter', () async {
      for (final answer in [
        null,
        'expired',
        7,
        const ['x'],
        true,
      ]) {
        expect(await check(info: () async => answer), isFalse);
      }
      expect(parameterReads, 0);
    });

    test(
      'falls back to the parameter when the session-info call fails',
      () async {
        Future<dynamic> failing() async => throw Exception('offline');

        expect(await check(info: failing, parameterValue: past), isTrue);
        expect(parameterReads, 1);

        expect(await check(info: failing, parameterValue: future), isFalse);
        expect(await check(info: failing, parameterValue: false), isFalse);
        expect(await check(info: failing, parameterValue: null), isFalse);
      },
    );

    test('is not expired when everything fails', () async {
      final result = await DatabaseExpiry.check(
        readSessionInfo: () async => throw Exception('offline'),
        readParameter: () async => throw Exception('also offline'),
      );

      expect(result, isFalse);
    });

    test(
      'a synchronous throw counts as the session-info call failing',
      () async {
        final result = await DatabaseExpiry.check(
          readSessionInfo: () => throw StateError('no client'),
          readParameter: () async => '2000-01-01',
        );

        expect(result, isTrue);
      },
    );
  });

  group('DatabaseExpiry.isExpired', () {
    /// Every request the fake server saw, as `path` plus decoded `params`.
    late List<({String path, Map<String, dynamic> params})> requests;

    http.Response ok(Object? result) => http.Response(
      jsonEncode({'jsonrpc': '2.0', 'id': 1, 'result': result}),
      200,
      headers: {'content-type': 'application/json'},
    );

    http.Response odooError() => http.Response(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 1,
        'error': {'code': 200, 'message': 'Odoo Server Error'},
      }),
      200,
      headers: {'content-type': 'application/json'},
    );

    OdooClient clientFor(
      FutureOr<http.Response> Function(http.Request request) answer,
    ) {
      requests = [];
      return OdooClient(
        'https://odoo.example.com',
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          requests.add((
            path: request.url.path,
            params: Map<String, dynamic>.from(body['params'] as Map),
          ));
          return answer(request);
        }),
      );
    }

    test('reads expiration_date from /web/session/get_session_info', () async {
      final client = clientFor(
        (_) => ok({'uid': 2, 'expiration_date': '2000-01-01 00:00:00'}),
      );

      expect(await DatabaseExpiry.isExpired(client), isTrue);
      expect(requests.map((r) => r.path), ['/web/session/get_session_info']);
    });

    test('a valid date is not expired', () async {
      final client = clientFor(
        (_) => ok({'uid': 2, 'expiration_date': '2999-12-31 00:00:00'}),
      );

      expect(await DatabaseExpiry.isExpired(client), isFalse);
    });

    test(
      'a Community session (no key) is not expired and asks only once',
      () async {
        final client = clientFor((_) => ok({'uid': 2}));

        expect(await DatabaseExpiry.isExpired(client), isFalse);
        expect(requests, hasLength(1));
      },
    );

    test(
      'falls back to ir.config_parameter when the session info fails',
      () async {
        final client = clientFor((request) {
          if (request.url.path == '/web/session/get_session_info') {
            return odooError();
          }
          return ok('2000-01-01 00:00:00');
        });

        expect(await DatabaseExpiry.isExpired(client), isTrue);

        expect(requests.map((r) => r.path), [
          '/web/session/get_session_info',
          '/web/dataset/call_kw',
        ]);
        expect(requests.last.params['model'], 'ir.config_parameter');
        expect(requests.last.params['method'], 'get_param');
        expect(requests.last.params['args'], ['database.expiration_date']);
      },
    );

    test('is not expired when both calls fail', () async {
      final client = clientFor((_) => odooError());

      expect(await DatabaseExpiry.isExpired(client), isFalse);
      expect(requests, hasLength(2));
    });

    testWidgets('gives up after ten seconds and lets the user in', (
      tester,
    ) async {
      final neverAnswered = Completer<http.Response>();
      final client = clientFor((_) => neverAnswered.future);

      bool? result;
      DatabaseExpiry.isExpired(client).then((v) => result = v);

      await tester.pump(const Duration(seconds: 9, milliseconds: 999));
      expect(result, isNull, reason: 'still waiting just inside the limit');

      await tester.pump(const Duration(milliseconds: 1));
      expect(result, isFalse);
    });
  });
}
