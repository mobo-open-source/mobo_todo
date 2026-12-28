import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import '../../features/login/services/odoo_server_database.dart';
import '../models/appsession.dart';
import '../utils/database_expiry.dart';
import 'secure_storage_service.dart';
import 'connectivity_service.dart';
import 'connectivity_status.dart';
import 'device_user_agent.dart';

/// Possible outcomes of a login attempt.
///
/// [twoFactorEnabled] is deliberately a result rather than an exception: the
/// credentials were accepted, the server is simply asking for a second
/// factor, and every caller has to route to the TOTP screen instead of
/// showing an error.
enum LoginStatus { success, twoFactorEnabled, failed }

/// The server no longer accepts the active session: it was logged out in
/// Odoo (Preferences → Devices), the password changed, or `db_name` moved the
/// server to another database. A [OdooSessionExpiredException], so every
/// screen that already handles an expired session handles this one too.
class SessionEndedException extends OdooSessionExpiredException {
  SessionEndedException() : super(userMessage);

  /// What the user is told.
  static const String userMessage =
      'Your session has expired. Please sign in again.';

  @override
  String toString() => userMessage;
}

/// Static manager class for handling raw Odoo sessions and RPC clients.
class OdooSessionManager {
  /// Every [OdooClient] the app calls Odoo through: its requests carry
  /// [DeviceUserAgent.value], so Odoo's Devices list names this phone, only
  /// Odoo's own answers can change its session, and an id Odoo replaces the
  /// session's with is stored at once.
  static OdooClient _newClient(String serverUrl, {OdooSession? sessionId}) {
    final client = OdooClient(
      serverUrl,
      sessionId: sessionId,
      httpClient: DeviceUserAgentClient(JsonCookiesClient()),
    );
    _followRotation(client, sessionId?.id ?? '');
    return client;
  }

  /// Add to every request that sends the session cookie outside the client
  /// above. Those answers are never read for a new session id, so they must
  /// not be the request that makes Odoo 19 replace it: the new id would be
  /// lost, and the old one is deleted two minutes later.
  static const Map<String, String> skipSessionRotationHeader = {
    'X-Odoo-Skip-Session-Rotation-Interval': '1',
  };

  static OdooClient? _client;
  static AppSessionData? _cachedSession;
  static DateTime? _lastAuthTime;

  static const int _maxRetries = 3;
  static const Duration _baseDelay = Duration(milliseconds: 500);
  static const Duration _sessionCacheValidDuration = Duration(minutes: 5);

  static Function(AppSessionData)? _onSessionUpdated;
  static Function()? _onSessionCleared;
  static Future<void> Function(String previousId, String sessionId)?
  _onSessionIdRotated;

  @visibleForTesting
  static void setClientForTesting(OdooClient? client) {
    _client = client;
    _lastAuthTime = DateTime.now();
  }

  @visibleForTesting
  static void setSessionForTesting(AppSessionData? session) {
    _cachedSession = session;
    _lastAuthTime = DateTime.now();
  }

  @visibleForTesting
  static void resetForTesting() {
    _client = null;
    _cachedSession = null;
    _lastAuthTime = null;
    _onSessionUpdated = null;
    _onSessionCleared = null;
    _onSessionIdRotated = null;
    _authenticateMock = null;
    onSessionEnded = null;
    _quietDepth = 0;
    _check = null;
    _ending = null;
    _restoring = null;
    _replacedIds.clear();
  }

  static Future<AppSessionData?> Function({
    required String serverUrl,
    required String database,
    required String username,
    required String password,
  })?
  _authenticateMock;

  @visibleForTesting
  static void setAuthenticateForTesting(
    Future<AppSessionData?> Function({
      required String serverUrl,
      required String database,
      required String username,
      required String password,
    })?
    mock,
  ) {
    _authenticateMock = mock;
  }

  /// Sets global callbacks for session lifecycle events.
  ///
  /// [onSessionIdRotated] hears of the id Odoo replaced a session's old one
  /// with; nothing else about the account changed.
  static void setSessionCallbacks({
    Function(AppSessionData)? onSessionUpdated,
    Function()? onSessionCleared,
    Future<void> Function(String previousId, String sessionId)?
    onSessionIdRotated,
  }) {
    _onSessionUpdated = onSessionUpdated;
    _onSessionCleared = onSessionCleared;
    _onSessionIdRotated = onSessionIdRotated;
  }

  /// Determines if an error is network-related or temporary.
  static bool _isRetryableError(Object e) {
    // A definite answer from the server, not a hiccup: asking again can only
    // get the same one.
    if (e is DatabaseExpiredException) return false;
    if (e is SocketException) return true;
    if (e is TimeoutException) return true;
    if (e is http.ClientException) return true;

    final errorStr = e.toString().toLowerCase();
    return errorStr.contains('connection reset') ||
        errorStr.contains('timed out') ||
        errorStr.contains('connection refused');
  }

  /// Restores a previously saved session and forces a specific company context.
  static Future<bool> restoreSession({required int companyId}) async {
    if (companyId <= 0) return false;

    final saved = await getCurrentSession();
    if (saved == null) return false;

    try {
      await ConnectivityService.instance.ensureInternetOrThrow();
      await ConnectivityService.instance.ensureServerReachable(saved.serverUrl);

      final OdooClient client = _newClient(
        saved.serverUrl,
        sessionId: saved.odooSession,
      );

      List<int> allowed = [...saved.allowedCompanyIds];

      if (allowed.isEmpty && saved.userId != 0) {
        try {
          final userCompanies = await _fetchUserCompanies(client, saved.userId);
          final loadedAllowed =
              (userCompanies['company_ids'] as List<int>? ?? []);
          if (loadedAllowed.isNotEmpty) allowed = loadedAllowed;
        } catch (e) {}
      }

      if (!allowed.contains(companyId)) {
        allowed.add(companyId);
      }

      // The user may have signed out or switched accounts meanwhile; the old
      // session must not be saved again.
      final current = await getCurrentSession();
      if (current == null || await _switchedSince(saved)) return false;

      final refreshed = current.copyWith(
        expiresAt: DateTime.now().add(const Duration(hours: 24)),
        selectedCompanyId: companyId,
        allowedCompanyIds: <int>{...allowed}.toList(),
      );

      _client = client;
      _cachedSession = refreshed;
      _lastAuthTime = DateTime.now();
      await refreshed.saveToPrefs();
      ConnectivityService.instance.setCurrentServerUrl(refreshed.serverUrl);
      _onSessionUpdated?.call(refreshed);
      return true;
    } on NoInternetException catch (_) {
      return false;
    } on ServerUnreachableException catch (_) {
      return false;
    } catch (e) {
      return false;
    }
  }

  /// Detects authentication-related errors in Odoo responses.
  static bool _isAuthError(Object e) {
    final errorStr = e.toString().toLowerCase();
    return errorStr.contains('401') ||
        errorStr.contains('unauthorized') ||
        errorStr.contains('access denied') ||
        errorStr.contains('invalid session') ||
        errorStr.contains('session expired') ||
        errorStr.contains('authentication') ||
        errorStr.contains('forbidden') ||
        errorStr.contains('403');
  }

  /// Retrieves the current session data from cache or preferences.
  static Future<AppSessionData?> getCurrentSession() async {
    if (_cachedSession != null) return _cachedSession;
    return _restoring ??= _restoreSavedSession().whenComplete(
      () => _restoring = null,
    );
  }

  /// Shared in-flight restore, so callers that arrive together at app start
  /// get one session and one client.
  static Future<AppSessionData?>? _restoring;

  static Future<AppSessionData?> _restoreSavedSession() async {
    try {
      var saved = await AppSessionData.fromPrefs();
      if (saved == null) return null;

      // The user may have signed in or out while it was being read; a session
      // that was signed out must not come back.
      final prefs = await SharedPreferences.getInstance();
      if (_cachedSession != null) return _cachedSession;
      if (prefs.getBool('isLoggedIn') != true ||
          prefs.getString('sessionId') != saved.sessionId) {
        return null;
      }

      if (!saved.isExpired) saved = _extendExpiry(saved, prefs);

      _client = _newClient(saved.serverUrl, sessionId: saved.odooSession);
      _cachedSession = saved;
      _lastAuthTime = DateTime.now();
      // From here on callers find it above; none has to wait for the rest.
      _restoring = null;
      ConnectivityService.instance.setCurrentServerUrl(saved.serverUrl);

      // Sessions stored before the version was persisted have none, and
      // every version check would read them as 0 forever. Asked for once,
      // then saved, so this costs a single call on the first launch after
      // updating and nothing afterwards.
      if (saved.odooSession.serverVersion.isEmpty && !_serverVersionRepaired) {
        _serverVersionRepaired = true;
        await _repairServerVersion(saved);
      }

      return _cachedSession;
    } catch (e) {
      return null;
    }
  }

  /// [session] with its app-side expiry moved on. Only the expiry is saved: a
  /// sign-out that runs at the same time must not find the session back.
  static AppSessionData _extendExpiry(
    AppSessionData session,
    SharedPreferences prefs,
  ) {
    final expiresAt = DateTime.now().add(const Duration(hours: 24));
    unawaited(prefs.setString('expiresAt', expiresAt.toIso8601String()));
    return session.copyWith(expiresAt: expiresAt);
  }

  /// Attempted at most once per run, successful or not, so an unreachable
  /// server does not mean a request on every session read.
  static bool _serverVersionRepaired = false;

  /// Reads the server's version for a session that was saved without one, and
  /// puts it on the active session.
  static Future<void> _repairServerVersion(AppSessionData session) async {
    try {
      // The loading screen waits for this, so a silent server gets a limit.
      final info = await sessionInfoOf(
        serverUrl: session.serverUrl,
        sessionId: session.sessionId,
      ).timeout(const Duration(seconds: 15));
      final version = info?['server_version']?.toString() ?? '';
      // The user may have signed out or switched accounts meanwhile.
      final current = _cachedSession;
      if (version.isEmpty ||
          current == null ||
          !_isSameAccount(session, current)) {
        return;
      }

      final previous = current.odooSession;
      final repaired = current.copyWith(
        odooSession: OdooSession(
          id: previous.id,
          userId: previous.userId,
          partnerId: previous.partnerId,
          companyId: previous.companyId,
          allowedCompanies: previous.allowedCompanies,
          userLogin: previous.userLogin,
          userName: previous.userName,
          userLang: previous.userLang,
          userTz: previous.userTz,
          isSystem: previous.isSystem,
          dbName: previous.dbName,
          serverVersion: version,
        ),
      );
      _cachedSession = repaired;
      _client = _newClient(repaired.serverUrl, sessionId: repaired.odooSession);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('serverVersion', version);
    } catch (_) {
      // Left as it was; the next successful login records it anyway.
    }
  }

  static Future<bool> isSessionValid() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('isLoggedIn') ?? false;
  }

  /// Performs login against the Odoo server and saves the resulting session.
  static Future<LoginStatus> loginAndSaveSession({
    required String serverUrl,
    required String database,
    required String userLogin,
    required String password,
    String? sessionId,
    String? serverVersion,

    // True when the caller completed a second factor to obtain this
    // session. Recorded on the session so it is never later refreshed by
    // replaying the password, which cannot work for such an account.
    bool usesTwoFactor = false,
    bool autoLoadCompanies = true,
  }) async {
    if (serverUrl.isEmpty || database.isEmpty || userLogin.isEmpty) {
      throw Exception('Invalid login parameters');
    }

    if (_authenticateMock != null) {
      final session = await _authenticateMock!(
        serverUrl: serverUrl,
        database: database,
        username: userLogin,
        password: password,
      );
      if (session != null) {
        _cachedSession = session;
        _lastAuthTime = DateTime.now();
        await session.saveToPrefs();
        ConnectivityService.instance.setCurrentServerUrl(session.serverUrl);
        _onSessionUpdated?.call(session);
        return LoginStatus.success;
      }
      return LoginStatus.failed;
    }

    String normalizedUrl = serverUrl.trim();
    if (!normalizedUrl.startsWith('http://') &&
        !normalizedUrl.startsWith('https://')) {
      normalizedUrl = 'https://$normalizedUrl';
    }

    // Connectivity checks
    try {
      await ConnectivityService.instance.ensureInternetOrThrow();
      await ConnectivityService.instance.ensureServerReachable(normalizedUrl);
    } catch (e) {
      rethrow;
    }

    OdooClient client = _newClient(normalizedUrl);

    // Retry authentication on transient failures
    for (int attempt = 1; attempt <= _maxRetries; attempt++) {
      try {
        OdooSession odooSession;
        if (sessionId != null && sessionId.isNotEmpty) {
          final adopted = await _sessionFromId(
            normalizedUrl,
            sessionId,
            database: database,
            userLogin: userLogin,
            serverVersion: serverVersion,
          );
          if (adopted == null) return LoginStatus.failed;
          odooSession = adopted;
          client = _newClient(normalizedUrl, sessionId: odooSession);

          // The same check as a password sign-in below; the two-factor page
          // makes it itself before handing its session over.
          if (!usesTwoFactor && await DatabaseExpiry.isExpired(client)) {
            throw const DatabaseExpiredException();
          }
        } else {
          odooSession = await client.authenticate(
            database,
            userLogin,
            password,
          );

          // The first thing once the password is accepted — the server only
          // reveals the expiry to an authenticated user — and ahead of
          // everything below that saves or caches this account. Nothing has
          // been committed yet, so refusing here leaves nothing to undo.
          if (await DatabaseExpiry.isExpired(client)) {
            throw const DatabaseExpiredException();
          }
        }

        List<int> allowedCompanyIds = [];
        int? selectedCompanyId;

        if (autoLoadCompanies) {
          try {
            final userInfo = await _fetchUserCompanies(
              client,
              odooSession.userId,
            );

            // Only override if company 1 is actually allowed, otherwise keep 1 as default.
            final fetchedAllowed =
                (userInfo['company_ids'] as List?)?.cast<int>() ?? [];

            if (fetchedAllowed.isNotEmpty) {
              selectedCompanyId =
                  userInfo['company_id'] ?? fetchedAllowed.first;
              allowedCompanyIds = fetchedAllowed.isNotEmpty
                  ? fetchedAllowed
                  : [1];
            }
          } catch (e) {
            // Fallback: keep company 1
            selectedCompanyId = 3;
            allowedCompanyIds = [1];
          }
        }

        final sessionData = AppSessionData(
          odooSession: _withLiveId(odooSession, client),
          password: password,
          serverUrl: normalizedUrl,
          database: database,
          expiresAt: DateTime.now().add(const Duration(hours: 24)),
          selectedCompanyId: selectedCompanyId,
          allowedCompanyIds: allowedCompanyIds,
          usesTwoFactor: usesTwoFactor,
        );

        await sessionData.saveToPrefs();

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('lastServerUrl', normalizedUrl);
        await prefs.setString('lastDatabase', database);
        await OdooServerDatabase.rememberDatabase(normalizedUrl, database);

        _client = client;
        _cachedSession = sessionData;
        _lastAuthTime = DateTime.now();

        ConnectivityService.instance.setCurrentServerUrl(normalizedUrl);
        _onSessionUpdated?.call(sessionData);

        return LoginStatus.success;
      } catch (e) {
        // Ahead of every classification below: its text mentions the
        // database, and it must neither be retried nor reported as `failed`.
        if (e is DatabaseExpiredException) rethrow;

        // Handle HTML response error
        if (e is FormatException && e.toString().contains('<html>')) {
          throw Exception(
            'Server returned HTML instead of JSON. Please check server URL and ensure Odoo is running.',
          );
        }

        final errorStr = e.toString().toLowerCase();

        // A 2FA-protected account is reported as its own outcome rather than
        // rethrown: the credentials were accepted, so every caller has to
        // route to the TOTP screen instead of treating this as a failure.
        // The null-typed cast failure is how the RPC client surfaces it — it
        // trips over the session map Odoo omits when it wants a second
        // factor — and the exclusions keep an HTML error page or a gateway
        // timeout from being mistaken for the same thing.
        final isNullTypeParseFailure =
            errorStr.contains("type 'null'") &&
            (errorStr.contains('map<string') || errorStr.contains('subtype')) &&
            !errorStr.contains('html') &&
            !errorStr.contains('502') &&
            !errorStr.contains('timeout');

        if (isNullTypeParseFailure ||
            errorStr.contains('two factor') ||
            errorStr.contains('two-factor') ||
            errorStr.contains('2fa') ||
            errorStr.contains('totp') ||
            errorStr.contains('token_expired')) {
          return LoginStatus.twoFactorEnabled;
        }

        // Don't retry credential errors
        if (errorStr.contains('access denied') ||
            errorStr.contains('wrong login/password') ||
            errorStr.contains('invalid database')) {
          return LoginStatus.failed;
        }

        // Retry on connection errors
        if (attempt < _maxRetries && _isRetryableError(e)) {
          final delay = _baseDelay * attempt;
          await Future.delayed(delay);
          continue;
        }

        // Non-retryable error or exhausted retries
        if (e is NoInternetException || e is ServerUnreachableException) {
          rethrow;
        }
        return LoginStatus.failed;
      }
    }

    return LoginStatus.failed;
  }

  /// The signed-in session [sessionId] on [serverUrl], described by Odoo's
  /// `/web/session/get_session_info`, or null when it has no signed-in user.
  static Future<OdooSession?> _sessionFromId(
    String serverUrl,
    String sessionId, {
    required String database,
    required String userLogin,
    String? serverVersion,
  }) async {
    final sessionInfo = await sessionInfoOf(
      serverUrl: serverUrl,
      sessionId: sessionId,
    );
    if (sessionInfo == null || sessionInfo['uid'] is! int) return null;

    // Odoo sends `false` for a user without a timezone or language.
    final context = sessionInfo['user_context'];
    final lang = context is Map ? context['lang'] : null;
    final tz = context is Map ? context['tz'] : null;

    return OdooSession(
      id: sessionId,
      dbName: database,
      userId: sessionInfo['uid'] as int,
      partnerId: sessionInfo['partner_id'] is int
          ? sessionInfo['partner_id']
          : 0,
      userLogin: sessionInfo['username']?.toString() ?? userLogin,
      userName: sessionInfo['name']?.toString() ?? '',
      userLang: lang is String ? lang : 'en_US',
      userTz: tz is String ? tz : 'UTC',
      isSystem: sessionInfo['is_system'] == true,
      serverVersion:
          sessionInfo['server_version']?.toString() ?? serverVersion ?? '',
      companyId: sessionInfo['company_id'] is int
          ? sessionInfo['company_id']
          : 1,
      allowedCompanies: [],
    );
  }

  /// [session] under the id [client] uses now, which Odoo may have replaced
  /// during the calls that followed the sign-in.
  static OdooSession _withLiveId(OdooSession session, OdooClient client) {
    final live = client.sessionId?.id ?? '';
    return live.isEmpty ? session : session.updateSessionId(live);
  }

  static Future<Map<String, dynamic>> _fetchUserCompanies(
    OdooClient client,
    int userId,
  ) async {
    try {
      final result = await client.callKw({
        'model': 'res.users',
        'method': 'read',
        'args': [
          [userId],
          ['company_id', 'company_ids'],
        ],
        'kwargs': {},
      });

      if (result is List && result.isNotEmpty) {
        final userData = result[0];

        int? companyId;
        if (userData['company_id'] is int) {
          companyId = userData['company_id'];
        } else if (userData['company_id'] is List &&
            userData['company_id'].isNotEmpty) {
          companyId = userData['company_id'][0];
        }

        List<int> companyIds = [];
        if (userData['company_ids'] is List) {
          companyIds = (userData['company_ids'] as List)
              .map((e) => e is int ? e : null)
              .whereType<int>()
              .toList();
        }

        return {'company_id': companyId, 'company_ids': companyIds};
      }

      return {};
    } catch (e) {
      return {};
    }
  }

  /// Performs raw Odoo authentication RPC.
  ///
  /// If [sessionId] is given (a session already signed in through Odoo's login
  /// form) it is adopted as the sign-in: its user is read with
  /// `/web/session/get_session_info` instead of signing in with [password]
  /// again, and null is returned when it has none.
  static Future<AppSessionData?> authenticate({
    required String serverUrl,
    required String database,
    required String username,
    required String password,
    String? sessionId,
  }) async {
    if (serverUrl.isEmpty || database.isEmpty || username.isEmpty) {
      throw Exception('Invalid authentication parameters');
    }

    if (password.isEmpty) {
      throw Exception('Empty password - account needs re-authentication');
    }

    String normalizedUrl = serverUrl.trim();
    if (!normalizedUrl.startsWith('http://') &&
        !normalizedUrl.startsWith('https://')) {
      normalizedUrl = 'https://$normalizedUrl';
    }

    await ConnectivityService.instance.ensureInternetOrThrow();
    await ConnectivityService.instance.ensureServerReachable(normalizedUrl);

    var client = _newClient(normalizedUrl);

    for (int attempt = 1; attempt <= _maxRetries; attempt++) {
      try {
        final OdooSession odooSession;
        if (sessionId != null && sessionId.isNotEmpty) {
          final adopted = await _sessionFromId(
            normalizedUrl,
            sessionId,
            database: database,
            userLogin: username,
          );
          if (adopted == null) return null;
          odooSession = adopted;
          client = _newClient(normalizedUrl, sessionId: odooSession);
        } else {
          odooSession = await client.authenticate(database, username, password);
        }

        // Ahead of everything that points this manager at the new account, so
        // a refused account leaves the one that was active exactly as it was.
        if (await DatabaseExpiry.isExpired(client)) {
          throw const DatabaseExpiredException();
        }

        // Read before the session is published, because the access checks
        // the add-account flow runs next go through callKwWithCompany —
        // which, on a session with no companies of its own, falls back to
        // the `selected_allowed_company_ids` preference. That preference
        // still holds the *previous* account's companies, so the new user's
        // very first calls were made naming companies they have no access
        // to, and Odoo refused them. The refusal surfaced as "this user
        // account does not have To-do access" for an account that logs in
        // perfectly well on its own — the plain login path never hit it
        // because loginAndSaveSession already fills these in here.
        var allowedCompanyIds = <int>[];
        int? selectedCompanyId;
        try {
          final userInfo = await _fetchUserCompanies(
            client,
            odooSession.userId,
          );
          final fetchedAllowed =
              (userInfo['company_ids'] as List?)?.cast<int>() ?? [];
          if (fetchedAllowed.isNotEmpty) {
            selectedCompanyId = userInfo['company_id'] ?? fetchedAllowed.first;
            allowedCompanyIds = fetchedAllowed;
          }
        } catch (_) {
          // Left empty rather than guessed: an empty list sends no
          // allowed_company_ids at all, which is the server's own default,
          // where a wrong guess would deny the user outright.
        }

        final sessionData = AppSessionData(
          odooSession: _withLiveId(odooSession, client),
          password: password,
          serverUrl: normalizedUrl,
          database: database,
          expiresAt: DateTime.now().add(const Duration(hours: 24)),
          selectedCompanyId: selectedCompanyId,
          allowedCompanyIds: allowedCompanyIds,
        );

        _cachedSession = sessionData;
        // Without these, getClientEnsured() — used by every RPC call,
        // including the module and access checks the add-account flow runs
        // right after this returns — would keep serving the previous
        // account's still-fresh-by-cache-duration _client instead of the
        // one just authenticated here, silently checking the wrong
        // account until something else happened to reset _client.
        _client = client;
        _lastAuthTime = DateTime.now();
        ConnectivityService.instance.setCurrentServerUrl(normalizedUrl);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('lastServerUrl', normalizedUrl);
        await prefs.setString('lastDatabase', database);
        await OdooServerDatabase.rememberDatabase(normalizedUrl, database);

        return sessionData;
      } catch (e) {
        if (e is DatabaseExpiredException) rethrow;

        if (e is FormatException && e.toString().contains('<html>')) {
          throw Exception(
            'Server returned HTML instead of JSON. Please check server URL.',
          );
        }

        if (e.toString().toLowerCase().contains('access denied') ||
            e.toString().toLowerCase().contains('wrong login/password')) {
          throw e;
        }

        if (attempt < _maxRetries && _isRetryableError(e)) {
          final delay = _baseDelay * attempt;
          await Future.delayed(delay);
          continue;
        }

        throw e;
      }
    }

    throw Exception('Authentication failed after $_maxRetries attempts');
  }

  /// Persists [newSession] metadata to local storage and updates current state.
  static Future<void> updateSession(AppSessionData newSession) async {
    newSession = withNewestId(newSession);
    _cachedSession = newSession;
    // The client of the account used so far must not answer for this one.
    _client = null;
    _lastAuthTime = null;
    await newSession.saveToPrefs();

    ConnectivityService.instance.setCurrentServerUrl(newSession.serverUrl);
    _onSessionUpdated?.call(newSession);
  }

  /// Records a renamed user on the active session and returns the updated
  /// session, or null when there is none.
  ///
  /// Unlike [updateSession] this leaves the client alone: a rename changes
  /// nothing the server checks, so there is no reason to drop the cached
  /// client and re-authenticate — which for a 2FA account would mean the
  /// whole TOTP flow again. The name is not part of what
  /// [AppSessionData.saveToPrefs] persists, so nothing is written here; the
  /// stored account record carries it (see
  /// `SessionService.updateCurrentUserIdentity`).
  static Future<AppSessionData?> updateUserName(String userName) async {
    final session = await getCurrentSession();
    if (session == null) return null;

    final previous = session.odooSession;
    if (previous.userName == userName) return session;

    final updated = session.copyWith(
      odooSession: OdooSession(
        id: previous.id,
        userId: previous.userId,
        partnerId: previous.partnerId,
        companyId: previous.companyId,
        allowedCompanies: previous.allowedCompanies,
        userLogin: previous.userLogin,
        userName: userName,
        userLang: previous.userLang,
        userTz: previous.userTz,
        isSystem: previous.isSystem,
        dbName: previous.dbName,
        serverVersion: previous.serverVersion,
      ),
    );
    _cachedSession = updated;
    _onSessionUpdated?.call(updated);
    return updated;
  }

  /// Centralized error formatting logic ported from mobo_attendance
  static String formatError(dynamic error) {
    if (error == null) return 'Authentication failed.';
    if (error is DatabaseExpiredException) {
      return DatabaseExpiredException.message;
    }

    final errorStr = error.toString().toLowerCase();

    if (errorStr.contains('accessdenied') ||
        errorStr.contains('access denied') ||
        errorStr.contains('wrong login/password') ||
        errorStr.contains('invalid login') ||
        (errorStr.contains('{code: 200') &&
            errorStr.contains('accessdenied'))) {
      return 'Incorrect username or password. Please check your login credentials.';
    } else if (errorStr.contains('html instead of json') ||
        errorStr.contains('formatexception') ||
        errorStr.contains('<html>')) {
      return 'Server configuration issue. This may not be an Odoo server or the URL is incorrect.';
    } else if (errorStr.contains('user not found') ||
        errorStr.contains('no such user')) {
      return 'User account not found. Please check your email address or contact your administrator.';
    } else if (errorStr.contains('database') &&
        (errorStr.contains('not found') ||
            errorStr.contains('does not exist'))) {
      return 'Selected database is not available. Please choose a different database.';
    } else if (errorStr.contains('network') ||
        errorStr.contains('socket') ||
        errorStr.contains('unreachable')) {
      return 'Network connection failed. Please check your internet connection.';
    } else if (errorStr.contains('timeout')) {
      return 'Connection timed out. The server may be slow or unreachable.';
    } else if (errorStr.contains('unauthorized') || errorStr.contains('403')) {
      return 'Access denied. Your account may not have permission to access this database.';
    } else if (errorStr.contains('server') || errorStr.contains('500')) {
      return 'Server error occurred. Please try again later or contact your administrator.';
    } else if (errorStr.contains('ssl') || errorStr.contains('certificate')) {
      return 'SSL connection failed. Try using HTTP instead of HTTPS.';
    } else if (errorStr.contains('connection refused')) {
      return 'Server is not responding. Please verify the server URL and try again.';
    } else if (errorStr.contains('null') && errorStr.contains('subtype')) {
      // 2FA redirection indicator
      return '';
    } else if (errorStr.contains('two factor') ||
        errorStr.contains('2fa') ||
        errorStr.contains('totp')) {
      return ''; // Handled by redirection
    } else {
      return 'Login failed. Please check your credentials and server settings.';
    }
  }

  /// Whether an expired session can be re-established on the user's behalf.
  ///
  /// Only from a password. A second factor cannot be replayed from stored
  /// credentials: Odoo does not hand back a usable session for
  /// `authenticate` alone on a TOTP account — the login is carried only as
  /// far as the code prompt — so refreshing one would replace a working
  /// session with one that cannot make a single RPC call, and persist it.
  /// That is what made a 2FA account sign in fine but break on the next
  /// restart, and stay broken. Such a session is left untouched so the user
  /// can be sent back through the TOTP screen instead.
  static bool canRefreshSilently(AppSessionData session) =>
      !session.usesTwoFactor;

  /// Provides access to the shared [OdooClient] instance.
  static Future<OdooClient?> getClient() async {
    try {
      return await getClientEnsured();
    } catch (e) {
      // Returning null hides why, and the callers that go on to use the
      // client then fail on the null instead — which looks like an empty
      // list, not a dropped connection. Said here so the offline state still
      // hears about it.
      if (ConnectivityStatus.isNetworkFailure(e)) {
        ConnectivityStatus.instance.reportNetworkFailure();
      }
      return null;
    }
  }

  /// One small request, for [ConnectivityStatus] to check the server can be
  /// reached. Throws while it can't be, or while it can't reach PostgreSQL.
  ///
  /// Asks for the session, never for a page that works without a database such
  /// as `/web/webclient/version_info`: while PostgreSQL is down, Odoo 18 and 19
  /// answer such a page by ending the session that came with it.
  static Future<void> pingServer() async {
    final session = await getCurrentSession();
    if (session == null) return;
    await sessionInfoOf(
      serverUrl: session.serverUrl,
      sessionId: await liveSessionId(),
    );
  }

  static Future<OdooClient> getClientEnsured() async {
    final session = await getCurrentSession();
    if (session == null) {
      throw StateError('No Odoo session available. Please login.');
    }

    // Reuse the existing client while it is fresh, but only for the account it
    // was built for: one left over from the account just switched away from
    // would keep answering for the new one.
    if (_client != null &&
        !_isClientOfAnother(_client!, session) &&
        _lastAuthTime != null &&
        DateTime.now().difference(_lastAuthTime!) <
            _sessionCacheValidDuration) {
      return _client!;
    }

    // Create new client using existing session
    try {
      await ConnectivityService.instance.ensureInternetOrThrow();
      await ConnectivityService.instance.ensureServerReachable(
        session.serverUrl,
      );

      // The client being replaced may have followed a new session id on a
      // call made straight through it; that id is the one Odoo still knows.
      final previous = _client;
      if (previous != null) await _persistRotatedSessionId(previous);

      // The user may have signed out or switched accounts while the server
      // was looked up.
      final prefs = await SharedPreferences.getInstance();
      final current = await getCurrentSession();
      if (current == null) {
        throw StateError('No Odoo session available. Please login.');
      }

      // Use the stored session to avoid password-based re-authentication which breaks 2FA
      final client = _newClient(
        current.serverUrl,
        sessionId: current.odooSession,
      );

      _client = client;
      _lastAuthTime = DateTime.now();
      _cachedSession = _extendExpiry(current, prefs);

      return client;
    } on NoInternetException {
      // The request still gets to try with the saved session: a server in the
      // office can answer without public internet. Not kept, so it can't
      // outlive the outage.
      return _newClient(session.serverUrl, sessionId: session.odooSession);
    }
  }

  /// Whether [client] was built for another account than [session]'s, or has
  /// lost its session. The same user id exists on other servers too.
  static bool _isClientOfAnother(OdooClient client, AppSessionData session) {
    final own = client.sessionId;
    return own != null &&
        (own.userId != session.userId ||
            own.dbName != session.odooSession.dbName ||
            client.baseURL != Uri.parse(session.serverUrl).origin);
  }

  /// Execute action with auto session refresh on auth errors
  static Future<T> callWithSession<T>(
    Future<T> Function(OdooClient client) action,
  ) async {
    // Every request reports how it went, which is what keeps the app's
    // offline state (ConnectivityStatus) true: it is the only evidence that
    // does not depend on guessing at a reachability probe.
    try {
      final result = await _callWithSession(action);
      ConnectivityStatus.instance.reportReachable();
      return result;
    } catch (e) {
      if (ConnectivityStatus.isNetworkFailure(e)) {
        ConnectivityStatus.instance.reportNetworkFailure();
      }
      rethrow;
    }
  }

  /// Runs [action] with the active session.
  ///
  /// A failure that looks like a dead session is settled by asking the server
  /// ([_sessionStillValid]) rather than by signing in again with the saved
  /// password. A session the user or the server ended (Odoo's Preferences →
  /// Devices → Log out, a password change, `db_name` moving to another
  /// database) has to stay ended, as it does in the browser:
  /// - the session is gone: the app signs out and opens the server screen
  ///   ([onSessionEnded]), and the call throws [SessionEndedException];
  /// - the server cannot be reached: the error is thrown as it is, and the
  ///   user stays signed in;
  /// - the session holds: the call is retried once.
  static Future<T> _callWithSession<T>(
    Future<T> Function(OdooClient client) action,
  ) async {
    final account = await getCurrentSession();
    final client = await getClientEnsured();
    // Read before the call: `odoo_rpc` clears the client's id itself when
    // Odoo answers that the session expired.
    final sessionId = client.sessionId?.id ?? '';

    try {
      final result = await action(client);
      await _persistRotatedSessionId(client);
      return result;
    } catch (e) {
      // Don't retry on connectivity issues
      if (ConnectivityStatus.isNetworkFailure(e)) rethrow;
      // Never retried: signing in again would only meet the same expired
      // database.
      if (e is DatabaseExpiredException) rethrow;
      if (!_mayBeEndedSession(e)) {
        // The response that failed may still have carried the rotated cookie.
        // Not so for a dead session: its cookie is a new, anonymous one.
        await _persistRotatedSessionId(client);
        rethrow;
      }

      // A client without a session says nothing about the user's.
      if (sessionId.isEmpty) rethrow;

      // Nor does the session of an account the user has switched away from
      // while the call ran, and the call is not one to repeat on the new one.
      if (await _switchedSince(account)) rethrow;

      if ((client.sessionId?.id ?? '').isEmpty && identical(client, _client)) {
        // The client dropped its id. Whatever the check below finds, even
        // nothing, the next call needs one built from the stored id.
        _client = null;
        _lastAuthTime = null;
      }

      // About the id in use now: Odoo may have replaced the one this call
      // started with, or the user has signed in again since.
      final current = await liveSessionId();
      if (!await _checkSessionOnce(current)) {
        await _endSession(current);
        throw SessionEndedException();
      }
      final retry = await getClientEnsured();
      if (await _switchedSince(account)) rethrow;
      final result = await action(retry);
      await _persistRotatedSessionId(retry);
      return result;
    }
  }

  /// Called once the server has ended the active session, to sign the user
  /// out and show the server screen. Registered by the app at start-up.
  static Future<void> Function()? onSessionEnded;

  /// Set while [withoutEndingSession] runs.
  static int _quietDepth = 0;

  /// Shared in-flight check, so concurrent failures ask the server once.
  static Future<bool>? _check;

  /// Shared in-flight sign-out, so concurrent failures sign out once.
  static Future<void>? _ending;

  /// Runs [body] without signing out when a session turns out to be ended:
  /// the call still throws [SessionEndedException], and [body] decides.
  static Future<T> withoutEndingSession<T>(Future<T> Function() body) async {
    _quietDepth++;
    try {
      return await body();
    } finally {
      _quietDepth--;
    }
  }

  /// Asks the server whether the active session still holds, and signs out
  /// if it does not.
  ///
  /// For moments with no call to fail, such as the app coming back to the
  /// foreground after the user logged the device out in Odoo. An unreachable
  /// server, or no one signed in, changes nothing.
  static Future<void> verifySession() async {
    try {
      if (await getCurrentSession() == null) return;
      final sessionId = await liveSessionId();
      if (sessionId.isEmpty) return;
      if (!await _checkSessionOnce(sessionId)) await _endSession(sessionId);
    } catch (_) {
      // Unreachable is not ended; the next call will tell.
    }
  }

  /// Whether [e] is what Odoo answers a session it no longer has: its
  /// session-expired fault, or an HTML page where JSON was due (its login
  /// page, or a 404 once `db_name` has moved the server to another database).
  static bool _mayBeEndedSession(Object e) =>
      e is OdooSessionExpiredException ||
      e is FormatException ||
      _isAuthError(e) ||
      _isNotFound(e);

  /// Whether [e] is Odoo's JSON "404 Not Found" (`werkzeug.exceptions.NotFound`).
  /// Once `db_name` moves the server to another database, the old session
  /// names no database, so Odoo finds no route for the call and answers 404
  /// instead of "session expired". A genuine 404 passes the session check
  /// and is thrown as before.
  static bool _isNotFound(Object e) {
    if (e is! OdooException) return false;
    final text = e.toString();
    return text.contains('werkzeug.exceptions.NotFound') ||
        text.contains('404 Not Found');
  }

  static Future<bool> _checkSessionOnce(String sessionId) => _check ??=
      _sessionStillValid(sessionId).whenComplete(() => _check = null);

  /// Whether [sessionId] is still the signed-in user's session. Throws when
  /// that can't be told (see [sessionInfoOf]).
  static Future<bool> _sessionStillValid(String sessionId) async {
    final session = await getCurrentSession();
    if (session == null) return false;
    final info = await sessionInfoOf(
      serverUrl: session.serverUrl,
      sessionId: sessionId,
    );
    // The answer is about the account that was in use when it was asked for.
    if (await _switchedSince(session)) throw _serverFailed();
    final uid = info?['uid'];
    if (uid is int && uid > 0 && uid == session.userId) return true;
    // Nor does it say anything about an id that has replaced this one since.
    if (await liveSessionId() != sessionId) throw _serverFailed();
    return false;
  }

  /// Whether the user has switched accounts since [before] was the one in use.
  static Future<bool> _switchedSince(AppSessionData? before) async {
    final now = await getCurrentSession();
    return before != null && now != null && !_isSameAccount(before, now);
  }

  static bool _isSameAccount(AppSessionData a, AppSessionData b) =>
      a.userId == b.userId &&
      a.database == b.database &&
      a.serverUrl == b.serverUrl;

  /// What Odoo at [serverUrl] says of [sessionId], or null once it no longer
  /// has that session: its session-expired fault, or a 404 for a database it
  /// no longer serves.
  ///
  /// Throws when that can't be told: the server cannot be reached, a proxy or
  /// Wi-Fi login page answers in its place, or Odoo reports a fault of its
  /// own. None of those ends a session.
  static Future<Map<String, dynamic>?> sessionInfoOf({
    required String serverUrl,
    required String sessionId,
  }) async {
    final server = Uri.parse(Uri.parse(serverUrl).origin);
    final client = DeviceUserAgentClient();
    try {
      var response = await _askForSession(client, server, sessionId);
      if (response.statusCode == 404) {
        // Odoo 16 and later also answer 404 while PostgreSQL is down. Asked
        // again after the health check, in case it came back in between.
        await _checkDatabaseServer(client, server);
        response = await _askForSession(client, server, sessionId);
        if (response.statusCode == 404) return null;
      }
      if (response.statusCode != 200) throw _serverFailed();

      dynamic answer;
      try {
        answer = jsonDecode(response.body);
      } on FormatException {
        throw _serverFailed();
      }
      final error = answer is Map ? answer['error'] : null;
      if (error is Map && (error['code'] == 100 || error['code'] == 404)) {
        return null;
      }
      final result = answer is Map ? answer['result'] : null;
      if (result is! Map) throw _serverFailed();
      return Map<String, dynamic>.from(result);
    } finally {
      client.close();
    }
  }

  static Future<http.Response> _askForSession(
    http.Client client,
    Uri server,
    String sessionId,
  ) => client
      .post(
        server.replace(path: '/web/session/get_session_info'),
        headers: {
          'Content-Type': 'application/json',
          'Cookie': 'session_id=$sessionId',
          'ngrok-skip-browser-warning': 'true',
          ...skipSessionRotationHeader,
        },
        body: jsonEncode({
          'jsonrpc': '2.0',
          'method': 'call',
          'params': const {},
        }),
      )
      .timeout(const Duration(seconds: 20));

  /// Throws while Odoo at [server] reports that it can't reach PostgreSQL, and
  /// while it is not Odoo that answers: a proxy or tunnel can give a 404 for
  /// every page as long as Odoo is stopped.
  ///
  /// Odoo 15 and older have no health page (404), but they end the session
  /// themselves when PostgreSQL is down.
  static Future<void> _checkDatabaseServer(
    http.Client client,
    Uri server,
  ) async {
    final health = await client
        .get(
          server.replace(
            path: '/web/health',
            queryParameters: const {'db_server_status': '1'},
          ),
        )
        .timeout(const Duration(seconds: 20));
    if (health.statusCode == 200 && _isHealthAnswer(health.body)) return;
    if (health.statusCode == 404 && await _odooAnswers(client, server)) return;
    throw _serverFailed();
  }

  /// Whether [body] is Odoo's health answer. A website that answers in Odoo's
  /// place can give a 200 for every address.
  static bool _isHealthAnswer(String body) {
    try {
      final answer = jsonDecode(body);
      return answer is Map && answer['status'] != null;
    } on FormatException {
      return false;
    }
  }

  /// Whether Odoo itself answers at [server]: every version older than the
  /// health page has this one, with or without a database.
  static Future<bool> _odooAnswers(http.Client client, Uri server) async {
    final response = await client
        .post(
          server.replace(path: '/web/webclient/version_info'),
          headers: {
            'Content-Type': 'application/json',
            'ngrok-skip-browser-warning': 'true',
          },
          body: jsonEncode({
            'jsonrpc': '2.0',
            'method': 'call',
            'params': const {},
          }),
        )
        .timeout(const Duration(seconds: 20));
    try {
      final answer = jsonDecode(response.body);
      final result = answer is Map ? answer['result'] : null;
      return result is Map && result['server_version'] != null;
    } on FormatException {
      return false;
    }
  }

  static ServerUnreachableException _serverFailed() =>
      ServerUnreachableException(
        'Unable to connect to the server. It may be offline or restarting.',
      );

  /// An [OdooSession] carrying only what a request needs: its id.
  static OdooSession _bareSession(String sessionId, String database) =>
      OdooSession(
        id: sessionId,
        userId: 0,
        partnerId: 0,
        userLogin: '',
        userName: '',
        userLang: '',
        userTz: '',
        isSystem: false,
        dbName: database,
        serverVersion: '',
        companyId: 0,
        allowedCompanies: const [],
      );

  /// Signs out of [sessionId], unless the user has signed out, signed in again
  /// or switched accounts since the server was asked about it.
  static Future<void> _endSession(String sessionId) {
    if (_quietDepth > 0) return Future.value();
    return _ending ??= Future(() async {
      if (sessionId.isEmpty || await liveSessionId() != sessionId) return;
      await onSessionEnded?.call();
    }).whenComplete(() => _ending = null);
  }

  /// Ends [sessionId] on the server at [url]. Best effort: the local sign-out
  /// is what signs the user out, so this never throws.
  static Future<void> endServerSession({
    required String url,
    required String database,
    required String sessionId,
  }) async {
    if (url.isEmpty || sessionId.isEmpty) return;
    // Not one of [_newClient]'s: the id Odoo answers with is an anonymous one,
    // not a new one for this session.
    final client = OdooClient(
      url,
      sessionId: _bareSession(sessionId, database),
      httpClient: DeviceUserAgentClient(),
    );
    try {
      await client.destroySession().timeout(const Duration(seconds: 10));
    } catch (_) {
    } finally {
      client.close();
    }
  }

  /// The id the server accepts for the active session now: the live client's
  /// when it belongs to the signed-in account, else the stored one.
  static Future<String> liveSessionId() async {
    final session = await getCurrentSession();
    if (session == null) return '';
    final client = _client;
    final live = client?.sessionId?.id ?? '';
    if (client != null &&
        live.isNotEmpty &&
        !_isClientOfAnother(client, session)) {
      return live;
    }
    return session.sessionId;
  }

  /// Stores the session id the server rotated to, so the next client built,
  /// the next launch and logout use an id the server still accepts: Odoo
  /// rotates it every three hours and deletes the old one two minutes later.
  static Future<void> _persistRotatedSessionId(OdooClient client) async {
    final live = client.sessionId?.id ?? '';
    final cached = _cachedSession;
    if (live.isEmpty || cached == null) return;
    // The user may have switched accounts while the request was running; only
    // the account this client was built for may have its id replaced.
    if (!identical(client, _client) || _isClientOfAnother(client, cached)) {
      return;
    }
    await _replaceSessionId(cached.sessionId, live);
  }

  /// Stores the ids Odoo rotates [client]'s session to, starting from [id],
  /// as they arrive: also from calls made straight through the client, and
  /// from clients that are not kept.
  static void _followRotation(OdooClient client, String id) {
    var stored = id;
    client.sessionStream.listen((_) {
      // Empty by now if that answer said the session expired: the cookie it
      // came with is a new, anonymous one.
      final live = client.sessionId?.id ?? '';
      if (live.isEmpty || live == stored) return;
      final previous = stored;
      stored = live;
      unawaited(_replaceSessionId(previous, live));
    });
  }

  /// The ids Odoo has replaced since the app started, each with its successor.
  static final Map<String, String> _replacedIds = {};

  /// [session] under the id Odoo last replaced its own with. A copy kept to go
  /// back to when signing in to another account fails may be older than that.
  static AppSessionData withNewestId(AppSessionData session) {
    var id = session.sessionId;
    while (_replacedIds.containsKey(id)) {
      id = _replacedIds[id]!;
    }
    if (id == session.sessionId) return session;
    return session.copyWith(
      odooSession: session.odooSession.updateSessionId(id),
    );
  }

  /// Puts [id] wherever [previousId] is stored: the active session, the
  /// preferences and the saved accounts.
  ///
  /// Only the id changes, so nothing that keys on the account reloads.
  static Future<void> _replaceSessionId(String previousId, String id) async {
    if (previousId.isEmpty || id == previousId) return;
    _replacedIds[previousId] = id;
    _replacedIds.remove(id);
    try {
      final cached = _cachedSession;
      if (cached != null && cached.sessionId == previousId) {
        _cachedSession = cached.copyWith(
          odooSession: cached.odooSession.updateSessionId(id),
        );
      }
      if (_client?.sessionId?.id == previousId) {
        // Another client followed the rotation. The kept one must not put the
        // old id back ([_persistRotatedSessionId]).
        _client = null;
        _lastAuthTime = null;
      }
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString('sessionId') == previousId) {
        await prefs.setString('sessionId', id);
      }
      await _onSessionIdRotated?.call(previousId, id);
    } catch (_) {}
  }

  /// Safe wrapper for callKw with automatic company context injection
  /// This is the recommended method for all RPC calls to ensure proper multi-company support
  static Future<dynamic> safeCallKw(Map<String, dynamic> payload) {
    return callKwWithCompany(payload);
  }

  /// Safe wrapper for callKw WITHOUT company context injection
  /// Use this only for system-level calls that should not be company-filtered
  static Future<dynamic> safeCallKwWithoutCompany(
    Map<String, dynamic> payload,
  ) {
    return callWithSession((client) => client.callKw(payload));
  }

  /// Safe wrapper for callRPC
  static Future<dynamic> safeCallRPC(
    String path,
    String method,
    Map<String, dynamic> args,
  ) {
    return callWithSession((client) => client.callRPC(path, method, args));
  }

  /// This performs:
  /// 1) Read user's company_ids
  /// 2) search_read on res.company for id, name
  static Future<List<Map<String, dynamic>>> getAllowedCompaniesList() async {
    try {
      final client = await getClientEnsured();
      final session = await getCurrentSession();
      if (session == null) return [];

      // 1) Get the allowed company IDs from the user record
      final info = await _fetchUserCompanies(client, session.userId);
      final ids = (info['company_ids'] as List?)?.cast<int>() ?? [];

      if (ids.isEmpty) {
        // Fallback to current company if allowed list is empty
        final currentId = info['company_id'] as int?;
        if (currentId != null) {
          ids.add(currentId);
        } else {
          return [];
        }
      }

      // 2) Fetch details for ONLY those specific IDs
      final companiesRes = await safeCallKwWithoutCompany({
        'model': 'res.company',
        'method': 'search_read',
        'args': [
          [
            ['id', 'in', ids],
          ],
        ],
        'kwargs': {
          'fields': ['id', 'name'],
          'order': 'name asc',
        },
      });

      if (companiesRes is List) {
        return companiesRes.cast<Map<String, dynamic>>();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> getCompaniesForDropdown() async {
    final companies = await getAllowedCompaniesList();
    final selectedId = await getSelectedCompanyId();
    return {'companies': companies, 'selectedCompanyId': selectedId};
  }

  /// Make authenticated HTTP request with retry logic
  Future<http.Response> makeAuthenticatedRequest(
    String url, {
    Map<String, dynamic>? body,
  }) async {
    final session = await getCurrentSession();
    if (session == null) {
      throw Exception('No active Odoo session');
    }

    final sessionId = await liveSessionId();
    final headers = {
      'Cookie': 'session_id=$sessionId',
      ...skipSessionRotationHeader,
      'Content-Type': 'application/json',
      'Accept':
          'application/pdf,application/octet-stream,application/json;q=0.9,*/*;q=0.8',
      'X-Requested-With': 'XMLHttpRequest',
      'Referer': '${session.serverUrl}/web',
      'User-Agent': DeviceUserAgent.value,
    };

    http.Response? lastResponse;
    for (int attempt = 1; attempt <= _maxRetries; attempt++) {
      try {
        final uri = Uri.parse(url);
        final future = body != null
            ? http.post(uri, headers: headers, body: jsonEncode(body))
            : http.get(uri, headers: headers);
        final response = await future.timeout(const Duration(seconds: 20));

        // Check for HTML response (session expired)
        final contentType = response.headers['content-type'] ?? '';
        final isHtml =
            contentType.contains('text/html') ||
            (response.bodyBytes.isNotEmpty &&
                String.fromCharCodes(
                  response.bodyBytes.take(64),
                ).toLowerCase().contains('<!doctype html'));

        if (isHtml && attempt < _maxRetries) {
          // A page where data was due: the server settles whether the
          // session was ended, not a password sign-in.
          if (await _switchedSince(session)) return response;
          if (!await _checkSessionOnce(sessionId)) {
            await _endSession(sessionId);
            throw SessionEndedException();
          }
          final delay = _baseDelay * attempt;
          await Future.delayed(delay);
          continue;
        }

        // Retry on server errors
        if ([502, 503, 504].contains(response.statusCode) &&
            attempt < _maxRetries) {
          lastResponse = response;
          final delay = _baseDelay * attempt;
          await Future.delayed(delay);
          continue;
        }

        return response;
      } catch (e) {
        if (attempt >= _maxRetries || !_isRetryableError(e)) rethrow;
        final delay = _baseDelay * attempt;
        await Future.delayed(delay);
      }
    }

    if (lastResponse != null) return lastResponse;
    throw Exception('Request to $url failed after $_maxRetries attempts');
  }

  static Future<int?> getSelectedCompanyId() async {
    // First check if we have it in the cached session
    final session = await getCurrentSession();
    if (session?.companyId != null) {
      return session!.companyId;
    }

    // Fallback to reading from preferences directly
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt('selected_company_id');
    } catch (_) {
      return null;
    }
  }

  static Future<List<int>> getSelectedAllowedCompanyIds() async {
    // First check if we have it in the cached session
    final session = await getCurrentSession();
    if (session != null && session.allowedCompanyIds.isNotEmpty) {
      return session.allowedCompanyIds;
    }

    // Fallback to reading from preferences directly
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList('selected_allowed_company_ids') ?? [];
      return raw.map((e) => int.tryParse(e) ?? -1).where((e) => e > 0).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> updateCompanySelection({
    required int companyId,
    required List<int> allowedCompanyIds,
  }) async {
    final session = await getCurrentSession();
    if (session == null) {
      return;
    }

    // Ensure selected company is in allowed companies
    List<int> finalAllowedIds = [...allowedCompanyIds];
    if (!finalAllowedIds.contains(companyId)) {
      finalAllowedIds.add(companyId);
    }

    final updatedSession = session.copyWith(
      selectedCompanyId: companyId,
      allowedCompanyIds: finalAllowedIds,
    );

    _cachedSession = updatedSession;
    await updatedSession.saveToPrefs();

    _onSessionUpdated?.call(updatedSession);
  }

  static Future<void> clearCompanySelection() async {
    final session = await getCurrentSession();
    if (session == null) return;

    final updatedSession = session.copyWith(
      selectedCompanyId: null,
      allowedCompanyIds: [],
    );

    _cachedSession = updatedSession;
    await updatedSession.saveToPrefs();

    _onSessionUpdated?.call(updatedSession);
  }

  /// Call Odoo method with company context
  /// Automatically injects company_id and allowed_company_ids into the request context
  /// Which companies a call made for [session] may name.
  ///
  /// A session's own companies, even when it has none. The stored fallback
  /// is a global preference describing whichever account was saved last, so
  /// consulting it for a session that simply has not loaded its companies
  /// yet hands one account's calls another account's company ids — which
  /// the server refuses. That is what made adding an account report "this
  /// user account does not have To-do access" for an account that logs in
  /// perfectly well on its own. Sending none instead lets Odoo apply the
  /// user's own default, which is always right for them.
  @visibleForTesting
  static List<int> companyScopeFor(
    AppSessionData? session, {
    required List<int> storedFallback,
  }) => session != null ? session.allowedCompanyIds : storedFallback;

  static Future<dynamic> callKwWithCompany(
    Map<String, dynamic> payload, {
    int? companyId,
    List<int>? allowedCompanyIds,
  }) async {
    final map = Map<String, dynamic>.from(payload);

    Map<String, dynamic> kwargs = {};
    final rawKwargs = map['kwargs'];
    if (rawKwargs is Map) {
      kwargs = rawKwargs.map((key, value) => MapEntry(key.toString(), value));
    }

    Map<String, dynamic> ctx = {};
    final rawCtx = kwargs['context'];
    if (rawCtx is Map) {
      ctx = rawCtx.map((key, value) => MapEntry(key.toString(), value));
    }

    int? selectedCompany = companyId;
    List<int>? allowed = allowedCompanyIds;

    if (selectedCompany == null || allowed == null) {
      final session = await getCurrentSession();
      selectedCompany ??= session?.companyId ?? await getSelectedCompanyId();

      allowed ??= companyScopeFor(
        session,
        storedFallback: session == null
            ? await getSelectedAllowedCompanyIds()
            : const [],
      );
    }

    if (selectedCompany != null) {
      ctx['company_id'] = selectedCompany;

      // Odoo derives `env.company` from `allowed_company_ids[0]` and
      // ignores the `company_id` context key for that purpose
      // (`odoo/orm/environments.py` on 19, `odoo/api.py` on 16–18). Appending
      // the selected company instead of putting it first means a user
      // allowed e.g. [1, 3] who has selected company 3 would still run every
      // request as `env.company = 1` — silently misrouting anything the
      // server scopes to the active company (e.g. an employee-backed field
      // computed against `env.company`).
      final rest = <int>{...allowed}..remove(selectedCompany);
      ctx['allowed_company_ids'] = <int>[selectedCompany, ...rest];
    }

    kwargs['context'] = ctx;
    map['kwargs'] = kwargs;

    return callWithSession((client) => client.callKw(map));
  }

  static Future<void> logout() async {
    final session = _cachedSession ?? await getCurrentSession();
    final prefs = await SharedPreferences.getInstance();

    const keysToRemove = [
      'sessionId',
      'userLogin',
      'database',
      'serverUrl',
      'userId',
      'expiresAt',
      'isLoggedIn',
      'selected_company_id',
      'selected_allowed_company_ids',
    ];

    // All of it at once: a request that is starting now must find no session,
    // rather than half of one that it could save again.
    _client = null;
    _cachedSession = null;
    _lastAuthTime = null;
    final removed = [for (final key in keysToRemove) prefs.remove(key)];
    ConnectivityService.instance.setCurrentServerUrl(null);

    if (session?.userId != null) {
      await SecureStorageService.instance.deletePassword(
        'session_password_${session!.userId}',
      );
    }
    await Future.wait(removed);

    _onSessionCleared?.call();
  }

  static void clearClientCache() {
    _client = null;
    _lastAuthTime = null;
  }

  static Future<String?> getLastServerUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('lastServerUrl');
  }

  static Future<String?> getLastDatabase() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('lastDatabase');
  }

  static Future<void> setLastServerInfo({
    required String serverUrl,
    required String database,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lastServerUrl', serverUrl);
    await prefs.setString('lastDatabase', database);
  }
}
