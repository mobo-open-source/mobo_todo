import 'dart:async';

import 'package:odoo_rpc/odoo_rpc.dart';

/// Thrown when the Odoo database behind a sign-in has expired, so the caller
/// can refuse the session and say why instead of reporting a generic failure.
///
/// Matched by type everywhere: the text contains "database", which a
/// string-based classifier reads as a wrong or missing database.
class DatabaseExpiredException implements Exception {
  const DatabaseExpiredException();

  static const String message =
      'This database has expired. Please contact your administrator or Odoo '
      'to renew the subscription.';

  @override
  String toString() => message;
}

/// Reads and judges the subscription expiry date an Odoo Enterprise server
/// reports for the signed-in user.
///
/// Enterprise's `web_enterprise` module adds `expiration_date` to the session
/// info of internal users; Community never sends it, so a Community database
/// is never "expired". The server only reveals it to an authenticated user,
/// which is why this runs right after the password (or OTP) is accepted
/// rather than when the database is picked.
///
/// Everything here fails open: a date that cannot be read is never a reason
/// to turn a user away. Only a definite "expired" blocks anyone.
class DatabaseExpiry {
  DatabaseExpiry._();

  /// How long [isExpired] waits for the server before letting the user in.
  static const Duration probeTimeout = Duration(seconds: 10);

  static final RegExp _datePattern = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}):(\d{2}))?',
  );

  /// Whether [value] — an `expiration_date` as the server sent it — is in the
  /// past by the Odoo web client's own rule: `Math.round(daysLeft) <= 0`,
  /// where `daysLeft` is the time left in days. Less than twelve hours left
  /// therefore counts as expired; exactly twelve does not.
  ///
  /// Only a string of the form `YYYY-MM-DD` or `YYYY-MM-DD HH:MM:SS` (UTC,
  /// optionally with a `T` separator and a fractional-second or zone tail)
  /// counts. Anything else — null, `false`, an empty or unrecognised string,
  /// a date that does not exist — is not expired.
  static bool hasExpired(Object? value, {DateTime? now}) {
    if (value is! String) return false;

    final match = _datePattern.firstMatch(value);
    if (match == null) return false;

    int part(int group) => int.parse(match.group(group) ?? '0');
    final year = part(1);
    final month = part(2);
    final day = part(3);
    final hour = part(4);
    final minute = part(5);
    final second = part(6);

    final expiry = DateTime.utc(year, month, day, hour, minute, second);
    // DateTime.utc rolls an impossible date over (month 13, 30 February,
    // hour 25) instead of rejecting it, so the parts are compared back.
    if (expiry.year != year ||
        expiry.month != month ||
        expiry.day != day ||
        expiry.hour != hour ||
        expiry.minute != minute ||
        expiry.second != second) {
      return false;
    }

    final nowUtc = (now ?? DateTime.now()).toUtc();
    final daysLeft =
        expiry.difference(nowUtc).inMicroseconds / Duration.microsecondsPerDay;
    return daysLeft.round() <= 0;
  }

  /// The testable core of [isExpired].
  ///
  /// Reads `expiration_date` from the session info. The
  /// `database.expiration_date` system parameter is consulted only when the
  /// session-info call itself threw: a map without the key (Community), a
  /// `false` value or an answer that is not a map all mean "no expiry
  /// reported" and are final. Any error, including the fallback's own, is not
  /// expired.
  static Future<bool> check({
    required Future<dynamic> Function() readSessionInfo,
    required Future<dynamic> Function() readParameter,
  }) async {
    try {
      final Object? info;
      try {
        info = await readSessionInfo();
      } catch (_) {
        return hasExpired(await readParameter());
      }
      if (info is! Map) return false;
      return hasExpired(info['expiration_date']);
    } catch (_) {
      return false;
    }
  }

  /// Whether the database behind the authenticated [client] has expired.
  ///
  /// Calls the client directly rather than through
  /// `OdooSessionManager.callWithSession`, which answers an auth-looking
  /// error with a password login — the very thing this check must run ahead
  /// of. Gives up after [probeTimeout] and lets the user in.
  static Future<bool> isExpired(OdooClient client) {
    return check(
      readSessionInfo: () =>
          client.callRPC('/web/session/get_session_info', 'call', {}),
      readParameter: () => client.callKw({
        'model': 'ir.config_parameter',
        'method': 'get_param',
        'args': ['database.expiration_date'],
        'kwargs': const {},
      }),
    ).timeout(probeTimeout, onTimeout: () => false);
  }
}
