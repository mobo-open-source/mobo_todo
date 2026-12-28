import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:mobo_todo/core/services/database_service.dart';
import 'package:mobo_todo/core/services/device_user_agent.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/session_service.dart';
import '../../../core/services/todo_access_service.dart';
import '../../../core/utils/database_expiry.dart';
import '../services/odoo_server_database.dart';
import '../utils/auth_failure.dart';
import '../utils/server_unreachable.dart';

/// The set of outcomes that a [LoginProvider.login] call can produce.
enum LoginResult {
  /// Authentication succeeded.
  success,

  /// The server requires a TOTP or email OTP before access is granted.
  twoFactorRequired,

  /// The supplied credentials were rejected by the server.
  invalidCredentials,

  /// A network-level error (socket, timeout) prevented the request.
  networkError,

  /// Credentials were valid, but the server does not have the required
  /// To-do module installed. [LoginProvider.errorMessage] holds the
  /// user-facing text; the login this attempt would have created has
  /// already been undone.
  moduleMissing,

  /// Credentials were valid, but the user is a portal user or lacks To-do
  /// access. [LoginProvider.errorMessage] holds the user-facing text; the
  /// login this attempt would have created has already been undone.
  accessDenied,

  /// Credentials were valid, but the database's subscription has expired.
  /// [LoginProvider.errorMessage] holds the user-facing text. Refused before
  /// anything was saved, so there is nothing to undo.
  databaseExpired,
}

/// Provider for managing the login flow, including server validation and database fetching.
class LoginProvider with ChangeNotifier {
  GlobalKey<FormState> formKey = GlobalKey<FormState>();

  /// Why the last attempt was refused, when it returned
  /// [LoginResult.accessDenied] — the UI needs the reason itself, not just
  /// [errorMessage], to show the portal-specific wording in its dialog.
  AccessDenial? accessDenial;

  bool urlCheck = false;
  bool disableFields = false;
  String? database;
  String? errorMessage;
  bool isLoading = false;
  bool isLoadingDatabases = false;
  List<String> dropdownItems = [];

  /// The server hides its database list (`list_db = False`) but picks its own
  /// database (`db_name` / `dbfilter`): there is nothing to choose, and
  /// [login] signs in through [signInOnServerDatabase].
  bool serverPicksDatabase = false;

  /// The server hides its database list and the database is settled without
  /// the user: its own ([serverPicksDatabase]) or the one last signed into on
  /// it. The server screen shows no database UI then.
  bool databaseSettled = false;

  /// Counts the calls to [fetchDatabaseList], and the edits that outdate one.
  /// The URL is checked while it is being typed, and a check of a half-typed
  /// one can fail long after the full URL was found: only the latest may
  /// report.
  int _databaseCheck = 0;

  OdooClient? client;
  bool obscurePassword = true;
  List<String> _previousUrls = [];
  List<String> get previousUrls => _previousUrls;
  final Map<String, String> _serverDatabaseMap = {};
  bool _disposed = false;
  String _selectedProtocol = 'https://';
  String get selectedProtocol => _selectedProtocol;
  bool _isInitialized = false;
  bool get isInitialized => _isInitialized;

  final TextEditingController urlController = TextEditingController();
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();

  final OdooClient Function(String)? clientFactory;
  final DatabaseService _databaseService;

  /// Whether to seed [urlController] from the most recent server in history
  /// and immediately fetch its database list.
  ///
  /// Right for the server-setup screen, where a returning user only has to
  /// press Next. Wrong for any screen that already knows which server and
  /// database it is for: the seeded fetch is both a pointless request and a
  /// race, because it finishes *after* the screen has set its own values and
  /// overwrites [database] with whatever it auto-selected — which could sign
  /// the user in to a different database than the one they chose.
  final bool prefillFromHistory;

  LoginProvider({
    this.clientFactory,
    DatabaseService? databaseService,
    this.prefillFromHistory = true,
  }) : _databaseService = databaseService ?? DatabaseService() {
    _loadSavedCredentials();
  }

  /// Resolves the most recently used database for a specific server URL from history.
  String? _resolveSavedDatabaseForUrl(String fullUrl) {
    if (_serverDatabaseMap.containsKey(fullUrl)) {
      return _serverDatabaseMap[fullUrl];
    }

    String alt;
    if (fullUrl.startsWith('https://')) {
      alt = 'http://${fullUrl.substring(8)}';
    } else if (fullUrl.startsWith('http://')) {
      alt = 'https://${fullUrl.substring(7)}';
    } else {
      alt = 'https://$fullUrl';
      if (_serverDatabaseMap.containsKey(alt)) return _serverDatabaseMap[alt];
      alt = 'http://$fullUrl';
      if (_serverDatabaseMap.containsKey(alt)) return _serverDatabaseMap[alt];
      return null;
    }
    if (_serverDatabaseMap.containsKey(alt)) {
      return _serverDatabaseMap[alt];
    }

    String stripSlash(String u) =>
        u.endsWith('/') ? u.substring(0, u.length - 1) : u;
    final noSlash = stripSlash(fullUrl);
    if (_serverDatabaseMap.containsKey(noSlash)) {
      return _serverDatabaseMap[noSlash];
    }
    final altNoSlash = stripSlash(alt);
    if (_serverDatabaseMap.containsKey(altNoSlash)) {
      return _serverDatabaseMap[altNoSlash];
    }
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    urlController.dispose();
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  void _safeNotifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Toggles whether the password input is obscured or visible.
  void togglePasswordVisibility() {
    obscurePassword = !obscurePassword;
    _safeNotifyListeners();
  }

  /// Updates the network protocol (e.g., http or https) prefix.
  void setProtocol(String protocol) {
    _selectedProtocol = protocol;
    _safeNotifyListeners();
  }

  /// Updates the loading state and notifies listeners.
  void setLoading(bool value) {
    isLoading = value;
    if (value) {
      disableFields = true;
      errorMessage = null;
    } else {
      disableFields = false;
    }
    _safeNotifyListeners();
  }

  /// Sets [isLoading] and [disableFields] together, *without* clearing
  /// [errorMessage].
  ///
  /// Used by [CredentialsScreen]'s add-account flow, which drives the same
  /// [isLoading]-backed `LoginButton` as [login] but runs its own request
  /// outside this class. It clears the message itself before starting, and
  /// sets it on failure — so the `setBusy(false)` that ends the attempt must
  /// leave that message alone, which [setLoading] would not.
  void setBusy(bool busy) {
    isLoading = busy;
    disableFields = busy;
    _safeNotifyListeners();
  }

  /// Seeds the local URL history from a provided full URL.
  Future<void> seedUrlToHistory(String fullUrl) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (fullUrl.isEmpty) return;
      List<String> urls = prefs.getStringList('previous_server_urls') ?? [];

      String u = fullUrl.endsWith('/')
          ? fullUrl.substring(0, fullUrl.length - 1)
          : fullUrl;

      urls.removeWhere((e) => e == u);
      urls.insert(0, u);
      if (urls.length > 10) {
        urls = urls.take(10).toList();
      }
      await prefs.setStringList('previous_server_urls', urls);
      _previousUrls = urls;
      _safeNotifyListeners();
    } catch (_) {}
  }

  Future<void> _loadSavedCredentials() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final historyUrls = prefs.getStringList('previous_server_urls') ?? [];

      final Set<String> orderedUnique = <String>{};

      String _normalize(String url) {
        String u = url.trim();
        if (u.isEmpty) return u;

        if (!u.startsWith('http://') && !u.startsWith('https://')) {
          u = '$_selectedProtocol$u';
        }
        if (u.endsWith('/')) u = u.substring(0, u.length - 1);
        return u;
      }

      // Adds a unique URL to the persistent history list.
      void addUrl(String? url) {
        if (url == null) return;
        final normalized = _normalize(url);
        if (normalized.isEmpty) return;
        orderedUnique.add(normalized);
      }

      try {
        final lastFromPrefs = prefs.getString('lastServerUrl');

        if (lastFromPrefs != null && lastFromPrefs.isNotEmpty) {
          addUrl(lastFromPrefs);
        } else {
          final lastViaMgr = await OdooSessionManager.getLastServerUrl();
          addUrl(lastViaMgr);
        }
      } catch (_) {}

      try {
        final current = await OdooSessionManager.getCurrentSession();
        addUrl(current?.serverUrl);
      } catch (_) {}

      try {
        final accounts = SessionService.instance.storedAccounts;
        for (final acc in accounts) {
          addUrl(acc['url']?.toString());
          addUrl(acc['serverUrl']?.toString());
        }
      } catch (_) {}

      for (final u in historyUrls) {
        addUrl(u);
      }

      _previousUrls = orderedUnique.toList();

      try {
        final rawMap = prefs.getString('server_db_map');
        if (rawMap != null && rawMap.isNotEmpty) {
          final Map<String, dynamic> decoded = Map<String, dynamic>.from(
            jsonDecode(rawMap),
          );
          decoded.forEach((k, v) {
            if (v is String && v.isNotEmpty) {
              _serverDatabaseMap[k] = v;
            }
          });
        }
      } catch (_) {}

      try {
        final mappingKeys = prefs.getKeys().where(
          // 'server_db_map' is the JSON blob read just above, not a
          // per-server entry — without excluding it this scan added a bogus
          // 'map' key whose value was the whole encoded map.
          (key) => key.startsWith('server_db_') && key != 'server_db_map',
        );
        for (final key in mappingKeys) {
          final serverUrl = key.substring(10);
          final dbName = prefs.getString(key);
          if (dbName != null) {
            _serverDatabaseMap[serverUrl] = dbName;
          }
        }
      } catch (_) {}

      final lastServer = prefs.getString('lastServerUrl');
      final lastDb = prefs.getString('lastDatabase');
      if ((lastServer != null && lastServer.isNotEmpty) &&
          (lastDb != null && lastDb.isNotEmpty)) {
        _serverDatabaseMap[lastServer] = lastDb;
      }

      // Prefills the server-setup screen with the most recently used server
      // and starts fetching its database list straight away, so a returning
      // user only has to press Next. Skipped when the field already carries
      // text — the add-account and re-authenticate flows seed it themselves
      // with the specific server they are targeting.
      if (prefillFromHistory &&
          _previousUrls.isNotEmpty &&
          urlController.text.isEmpty) {
        final fullUrl = _previousUrls.first;

        _selectedProtocol = extractProtocol(fullUrl);
        urlController.text = extractDomain(fullUrl);

        Future.microtask(() {
          if (_disposed) return;
          if (isValidUrl(urlController.text)) {
            fetchDatabaseList();
          }
        });
      }

      _isInitialized = true;
      _safeNotifyListeners();
    } catch (e) {
      _isInitialized = true;
      _safeNotifyListeners();
    }
  }

  Future<void> _saveCredentials() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final fullUrl = getFullUrl();

      List<String> urls = prefs.getStringList('previous_server_urls') ?? [];
      if (fullUrl.isNotEmpty && !urls.contains(fullUrl)) {
        urls.insert(0, fullUrl);
        if (urls.length > 10) {
          urls = urls.take(10).toList();
        }
        await prefs.setStringList('previous_server_urls', urls);
        _previousUrls = urls;
      }

      if (fullUrl.isNotEmpty && database != null && database!.isNotEmpty) {
        await prefs.setString('server_db_$fullUrl', database!);
        _serverDatabaseMap[fullUrl] = database!;

        try {
          final existing = prefs.getString('server_db_map');
          final Map<String, dynamic> map =
              existing != null && existing.isNotEmpty
              ? Map<String, dynamic>.from(jsonDecode(existing))
              : <String, dynamic>{};
          map[fullUrl] = database!;
          await prefs.setString('server_db_map', jsonEncode(map));
        } catch (_) {}
      }
    } catch (e) {}
  }

  String _normalizeUrl(String url) {
    String normalizedUrl = url.trim();
    if (!normalizedUrl.startsWith('http://') &&
        !normalizedUrl.startsWith('https://')) {
      normalizedUrl = '$_selectedProtocol$normalizedUrl';
    }
    if (normalizedUrl.endsWith('/')) {
      normalizedUrl = normalizedUrl.substring(0, normalizedUrl.length - 1);
    }
    return normalizedUrl;
  }

  /// Returns the complete URL string (e.g., 'https://demo.odoo.com').
  String getFullUrl() {
    final url = urlController.text.trim();
    if (url.isEmpty) return '';
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return url;
    }
    return '$_selectedProtocol$url';
  }

  /// Parses and returns the protocol part of a full URL.
  String extractProtocol(String fullUrl) {
    if (fullUrl.startsWith('https://')) return 'https://';
    if (fullUrl.startsWith('http://')) return 'http://';
    return _selectedProtocol;
  }

  /// Parses and returns the domain part of a full URL.
  String extractDomain(String fullUrl) {
    if (fullUrl.startsWith('https://')) return fullUrl.substring(8);
    if (fullUrl.startsWith('http://')) return fullUrl.substring(7);
    return fullUrl;
  }

  /// Sets internal state by decomposing a full URL.
  void setUrlFromFullUrl(String fullUrl) {
    final protocol = extractProtocol(fullUrl);
    final domain = extractDomain(fullUrl);
    _selectedProtocol = protocol;
    urlController.text = domain;
  }

  /// Resets the entire login form to its default state.
  void clearForm() {
    _databaseCheck++;
    urlController.clear();
    emailController.clear();
    passwordController.clear();
    database = null;
    dropdownItems.clear();
    serverPicksDatabase = false;
    databaseSettled = false;
    urlCheck = false;
    errorMessage = null;
    isLoading = false;
    isLoadingDatabases = false;
    disableFields = false;
    _safeNotifyListeners();
  }

  /// Fetches the list of available databases from the configured server URL.
  Future<void> fetchDatabaseList() async {
    final check = ++_databaseCheck;
    bool outdated() => _disposed || check != _databaseCheck;
    isLoadingDatabases = false;

    if (urlController.text.trim().isEmpty) {
      _resetDatabaseState();
      errorMessage = 'Please enter a server URL first.';
      _safeNotifyListeners();
      return;
    }

    if (!isValidUrl(urlController.text.trim())) {
      _resetDatabaseState();
      errorMessage = 'Please enter a valid server URL.';
      _safeNotifyListeners();
      return;
    }

    final String? previousSelection = database;

    isLoadingDatabases = true;
    urlCheck = false;
    errorMessage = null;

    dropdownItems.clear();
    serverPicksDatabase = false;
    databaseSettled = false;
    _safeNotifyListeners();

    try {
      final baseUrl = _normalizeUrl(urlController.text);

      final List<String> dbList;
      try {
        dbList = await _databaseService
            .fetchDatabaseList(baseUrl)
            .timeout(const Duration(seconds: 15));
      } on DatabaseListingDisabledException {
        if (outdated()) return;
        if (await _serverPicksDatabase(baseUrl, outdated) ||
            await _useRememberedDatabase(baseUrl, outdated)) {
          return;
        }
        rethrow;
      } on FormatException {
        // Not a JSON answer, e.g. a proxy that blocks `/web/database/*`.
        if (outdated()) return;
        if (await _serverPicksDatabase(baseUrl, outdated) ||
            await _useRememberedDatabase(baseUrl, outdated)) {
          return;
        }
        rethrow;
      }
      if (outdated()) return;

      if (dbList.isEmpty &&
          (await _serverPicksDatabase(baseUrl, outdated) ||
              await _useRememberedDatabase(baseUrl, outdated))) {
        return;
      }

      if (dbList.isEmpty) {
        errorMessage = 'No databases found on this server.';
        urlCheck = false;
      } else {
        final uniqueDbList = dbList.toSet().toList();
        uniqueDbList.sort((a, b) => a.toString().compareTo(b.toString()));
        dropdownItems = uniqueDbList.map((e) => e.toString()).toList();
        urlCheck = true;

        try {
          final prefs = await SharedPreferences.getInstance();
          if (outdated()) return;
          final fullUrl = getFullUrl();
          if (fullUrl.isNotEmpty) {
            List<String> urls =
                prefs.getStringList('previous_server_urls') ?? [];
            if (!urls.contains(fullUrl)) {
              urls.insert(0, fullUrl);
              if (urls.length > 10) {
                urls = urls.take(10).toList();
              }
              await prefs.setStringList('previous_server_urls', urls);
              _previousUrls = urls;
            }
          }
        } catch (_) {}
        if (outdated()) return;

        final fullUrl = getFullUrl();
        final savedDatabase = _resolveSavedDatabaseForUrl(fullUrl);

        if (savedDatabase != null && dropdownItems.contains(savedDatabase)) {
          database = savedDatabase;
        } else if (previousSelection != null &&
            dropdownItems.contains(previousSelection)) {
          database = previousSelection;
        } else {
          try {
            final lastUrl = await OdooSessionManager.getLastServerUrl();
            final lastDb = await OdooSessionManager.getLastDatabase();
            if (outdated()) return;

            String normalize(String u) {
              String x = u.trim();
              if (x.endsWith('/')) x = x.substring(0, x.length - 1);
              return x;
            }

            bool urlsMatch(String? a, String? b) {
              if (a == null || b == null) return false;
              final A = normalize(a);
              final B = normalize(b);

              String stripProto(String s) =>
                  s.replaceFirst(RegExp('^https?://'), '');
              return stripProto(A) == stripProto(B);
            }

            if (lastUrl != null &&
                lastDb != null &&
                dropdownItems.contains(lastDb) &&
                urlsMatch(lastUrl, fullUrl)) {
              database = lastDb;
            }
          } catch (_) {}

          // Also in place of a database kept from another server that this
          // one does not have.
          if (!dropdownItems.contains(database)) {
            database = uniqueDbList.first.toString();
          }
        }
      }
    } on HandshakeException catch (e) {
      if (outdated()) return;
      final msg = e.toString().toLowerCase();
      errorMessage =
          (msg.contains('tls') ||
              msg.contains('ssl') ||
              msg.contains('handshake'))
          ? 'SSL/TLS handshake failed. The server may not support HTTPS. '
                'Try switching to HTTP instead of HTTPS.'
          : 'Secure connection failed. Try using HTTP instead of HTTPS, '
                'or contact your administrator.';
      _resetDatabaseState();
    } on SocketException catch (e) {
      if (outdated()) return;
      final msg = e.toString().toLowerCase();
      if (msg.contains('network is unreachable') ||
          msg.contains('no route to host')) {
        errorMessage = serverUnreachableMessage(
          _normalizeUrl(urlController.text),
          networkDown: msg.contains('network is unreachable'),
        );
      } else if (msg.contains('connection refused')) {
        errorMessage =
            'Connection refused. Please verify the server URL and port are correct, '
            'and that the server is running.';
      } else if (msg.contains('connection timed out') ||
          msg.contains('timed out')) {
        errorMessage =
            'Connection timed out. The server may be slow or unreachable. Please try again.';
      } else if (msg.contains('host lookup failed') ||
          msg.contains('failed host lookup')) {
        errorMessage =
            'Server not found. Please check the server URL for typos and verify your DNS settings.';
      } else if (msg.contains('ssl') ||
          msg.contains('certificate') ||
          msg.contains('tls')) {
        errorMessage =
            'SSL certificate error. Try switching from HTTPS to HTTP, '
            'or contact your administrator about the server certificate.';
      } else {
        errorMessage =
            'Network error. Please check your internet connection and server URL.';
      }
      _resetDatabaseState();
    } on TimeoutException catch (_) {
      if (outdated()) return;
      errorMessage =
          'Connection timed out. The server may be slow or unreachable. '
          'Try switching between HTTP and HTTPS, then try again.';
      _resetDatabaseState();
    } on TlsException {
      if (outdated()) return;
      errorMessage =
          'TLS/SSL error. The server certificate may be invalid or the server '
          'does not support HTTPS. Try switching to HTTP.';
      _resetDatabaseState();
    } on OdooException catch (e) {
      if (outdated()) return;
      errorMessage = _formatOdooError(e);
      _resetDatabaseState();
    } on DatabaseListingDisabledException {
      if (outdated()) return;
      // Odoo's own words for a hidden list with no database it picks.
      errorMessage =
          'The database manager has been disabled by the administrator';
      _resetDatabaseState();
    } on FormatException catch (e) {
      if (outdated()) return;
      final msg = e.toString().toLowerCase();
      // The raw exception (a FormatException whose message is often the
      // server's own HTML error page, doctype and all) must never reach the
      // user directly — shown as a short, actionable sentence instead.
      errorMessage =
          (msg.contains('html') ||
              msg.contains('<!doctype') ||
              msg.contains('<html'))
          ? 'Invalid server response. This may not be an Odoo server. '
                'Check if HTTPS should be HTTP.'
          : 'Server returned an unexpected data format. '
                'Please verify this is a valid Odoo server URL.';
      _resetDatabaseState();
    } on HttpException catch (e) {
      if (outdated()) return;
      final msg = e.message.toLowerCase();
      errorMessage =
          (msg.contains('301') ||
              msg.contains('302') ||
              msg.contains('redirect'))
          ? 'Server redirected the request. Try switching between HTTP and HTTPS.'
          : 'HTTP error. Please verify the server URL is correct.';
      _resetDatabaseState();
    } catch (e) {
      if (outdated()) return;
      final msg = e.toString().toLowerCase();
      if (msg.contains('ssl') ||
          msg.contains('certificate') ||
          msg.contains('tls') ||
          msg.contains('handshake')) {
        errorMessage =
            'SSL/Certificate error. Try switching from HTTPS to HTTP '
            'or contact your administrator.';
      } else if (msg.contains('http') && msg.contains('https')) {
        errorMessage =
            'Protocol mismatch. Try switching between HTTP and HTTPS.';
      } else if (msg.contains('refused') || msg.contains('unreachable')) {
        errorMessage =
            'Cannot reach the server. Please check the URL and your internet connection.';
      } else {
        errorMessage =
            'Unable to connect to server. Please verify the server URL is correct.';
      }
      _resetDatabaseState();
    } finally {
      if (!outdated()) {
        isLoadingDatabases = false;
        _safeNotifyListeners();
      }
    }
  }

  /// [fetchDatabaseList] for the server of an account that is signed in, then
  /// selects that account's [accountDatabase], unless the URL was edited
  /// meanwhile or the server does not list it.
  Future<void> fetchDatabaseListFor(String? accountDatabase) async {
    final lookup = fetchDatabaseList();
    final check = _databaseCheck;
    await lookup;
    if (_disposed || check != _databaseCheck) return;
    if (dropdownItems.contains(accountDatabase)) setDatabase(accountDatabase);
  }

  /// Resets database-specific state when server context changes.
  void _resetDatabaseState() {
    database = null;
    urlCheck = false;
    dropdownItems.clear();
    serverPicksDatabase = false;
    databaseSettled = false;
  }

  /// Switches to [serverPicksDatabase] when the server, whose list is hidden or
  /// empty, picks its own database. Returns whether it does; an [outdated]
  /// lookup also returns true and leaves the screen to the latest one.
  Future<bool> _serverPicksDatabase(
    String baseUrl,
    bool Function() outdated,
  ) async {
    // Checked over the same strict TLS the sign-in itself uses, so this mode
    // is only offered where that sign-in can go through.
    final client = DeviceUserAgentClient();
    final bool picks;
    try {
      picks = await OdooServerDatabase.serverPicksDatabase(
        baseUrl,
        client: client,
      );
    } finally {
      client.close();
    }
    if (outdated()) return true;
    if (!picks) return false;
    _resetDatabaseState();
    serverPicksDatabase = true;
    databaseSettled = true;
    urlCheck = true;
    errorMessage = null;
    return true;
  }

  /// Settles on the database last signed into on [baseUrl]'s server, as a
  /// browser falls back to the one in its session cookie. Only for a server
  /// that hides its list and picks no database itself. Returns whether there
  /// was one; an [outdated] lookup also returns true and leaves the screen to
  /// the latest one.
  Future<bool> _useRememberedDatabase(
    String baseUrl,
    bool Function() outdated,
  ) async {
    final remembered = await OdooServerDatabase.rememberedDatabase(baseUrl);
    if (outdated()) return true;
    if (remembered == null) return false;
    _resetDatabaseState();
    dropdownItems = [remembered];
    database = remembered;
    databaseSettled = true;
    urlCheck = true;
    errorMessage = null;
    return true;
  }

  /// Signs in through Odoo's login form on the database a
  /// [serverPicksDatabase] server picks. The returned session is the sign-in
  /// itself, to adopt rather than sign in again by name (see
  /// [OdooServerDatabase.signInOnServerDatabase] for what it throws).
  Future<ServerDatabaseSession> signInOnServerDatabase({
    required String serverUrl,
    required String login,
    required String password,
  }) async {
    final client = DeviceUserAgentClient();
    try {
      return await OdooServerDatabase.signInOnServerDatabase(
        serverUrl: serverUrl,
        login: login,
        password: password,
        client: client,
      );
    } finally {
      client.close();
    }
  }

  /// Forgets the database list and the selection, and says nothing about it.
  ///
  /// For when the server URL is emptied: the old list belongs to a server that
  /// is no longer being asked about, but there is nothing to report as an
  /// error, which is what a [fetchDatabaseList] on an empty URL would do.
  void clearDatabaseList() {
    _databaseCheck++;
    isLoadingDatabases = false;
    _resetDatabaseState();
    _safeNotifyListeners();
  }

  /// Drops what was found for the server URL as it was, once the URL or its
  /// protocol is edited, and any check of it still under way. Next stays off
  /// until the new URL is found.
  void clearSettledDatabase() {
    _databaseCheck++;
    isLoadingDatabases = false;
    urlCheck = false;
    if (databaseSettled) _resetDatabaseState();
    _safeNotifyListeners();
  }

  /// Drops the current [errorMessage], notifying only if there was one.
  ///
  /// The screens keep a copy of the message and re-read it from here whenever
  /// they rebuild, so clearing only the copy brings the message straight back.
  void clearError() {
    if (errorMessage == null) return;
    errorMessage = null;
    _safeNotifyListeners();
  }

  String _formatOdooError(OdooException e) {
    final message = e.message.toLowerCase();
    if (message.contains('404') || message.contains('not found')) {
      return 'Server not found. Please verify your server URL is correct and the server is running.';
    } else if (message.contains('403') || message.contains('forbidden')) {
      return 'Access denied. The server may not allow database listing or requires authentication.';
    } else if (message.contains('500') ||
        message.contains('internal server error')) {
      return 'Server error occurred. Please contact your system administrator or try again later.';
    } else if (message.contains('timeout') || message.contains('timed out')) {
      return 'Connection timed out. Please check your internet connection and try again.';
    } else if (message.contains('ssl') || message.contains('certificate')) {
      return 'SSL certificate error. Try using HTTP instead of HTTPS, or contact your administrator.';
    } else if (message.contains('connection refused') ||
        message.contains('refused')) {
      return 'Connection refused. Please verify the server URL and port number are correct.';
    } else {
      return 'Unable to connect to server. Please check your server URL and internet connection.';
    }
  }

  void setDatabase(String? value) {
    database = value;
    _safeNotifyListeners();
  }

  /// Validates the form and performs the Odoo login, returning a
  /// [LoginResult] that describes the outcome to the calling screen.
  Future<LoginResult> login(BuildContext context) async {
    if (!(formKey.currentState?.validate() ?? false)) {
      return LoginResult.invalidCredentials;
    }
    if (!serverPicksDatabase && (database == null || database!.isEmpty)) {
      errorMessage = 'Please select a database first.';
      _safeNotifyListeners();
      return LoginResult.invalidCredentials;
    }

    isLoading = true;
    errorMessage = null;
    accessDenial = null;
    disableFields = true;
    _safeNotifyListeners();

    try {
      final serverUrl = _normalizeUrl(urlController.text);
      final userLogin = emailController.text.trim();
      final password = passwordController.text.trim();

      if (serverUrl.isEmpty || userLogin.isEmpty || password.isEmpty) {
        throw Exception('Please fill in all required fields.');
      }

      // A server that hides its database list names the database it picks
      // only to a signed-in user, so the account signs in through Odoo's
      // login form and that session is kept as the sign-in.
      String? sessionId;
      if (serverPicksDatabase && (database == null || database!.isEmpty)) {
        try {
          final signIn = await signInOnServerDatabase(
            serverUrl: serverUrl,
            login: userLogin,
            password: password,
          );
          database = signIn.database;
          sessionId = signIn.sessionId;
        } on ServerDatabaseTwoFactorRequired {
          // The two-factor screen signs in through the login form itself,
          // which needs no database name, and reads the name back after.
          database ??= '';
          return LoginResult.twoFactorRequired;
        }
      }

      // The account switcher opens this sign-in too, while another account is
      // active: a refused sign-in goes back to that one.
      final previousSession = await OdooSessionManager.getCurrentSession();
      Future<void> undo() => previousSession != null
          ? OdooSessionManager.updateSession(previousSession)
          : OdooSessionManager.logout();

      final loginStatus = await OdooSessionManager.loginAndSaveSession(
        serverUrl: serverUrl,
        database: database!,
        userLogin: userLogin,
        password: password,
        sessionId: sessionId,
      );

      if (loginStatus == LoginStatus.success) {
        // Module is checked first: a server without the To-do module is
        // always reported as that, rather than blamed on the user's own
        // access rights (admins typically never bother granting them on a
        // server that doesn't have the module installed anyway).
        // Portal/access is only checked once the module is confirmed
        // present.
        //
        // A session that ends during these checks is the new one, not that of
        // the account that was active: nobody is signed out for it.
        final accessService = TodoAccessService();
        final bool todoInstalled;
        final AccessDenial? denial;
        try {
          todoInstalled = await OdooSessionManager.withoutEndingSession(
            accessService.isTodoModuleInstalled,
          );
          denial = todoInstalled
              ? await OdooSessionManager.withoutEndingSession(
                  accessService.checkUserAccess,
                )
              : null;
        } catch (_) {
          await undo();
          rethrow;
        }
        if (!todoInstalled) {
          // This attempt already committed a session
          // (loginAndSaveSession persists it), so it is undone outright
          // rather than left half logged-in for the next app start to trip
          // over.
          await undo();
          errorMessage =
              'The required "To-do" module is not installed on this '
              'server. Please contact your administrator.';
          return LoginResult.moduleMissing;
        }

        if (denial != null) {
          await undo();
          accessDenial = denial;
          errorMessage = denial.message;
          return LoginResult.accessDenied;
        }

        await _saveCredentials();
        await _setAuthenticationTimestamp();

        try {
          final sessionService = SessionService.instance;
          final currentSession = await OdooSessionManager.getCurrentSession();

          if (currentSession != null) {
            await sessionService.storeAccount(currentSession, password);
          }
        } catch (_) {}

        return LoginResult.success;
      } else if (loginStatus == LoginStatus.twoFactorEnabled) {
        // Deliberately left without a message: the caller pushes the OTP
        // screen, and an inline error under the form behind it would be
        // both unreachable and wrong — the account was not refused, it
        // just needs a second factor.
        return LoginResult.twoFactorRequired;
      } else {
        errorMessage = 'Login failed. Please check your credentials.';
        return LoginResult.invalidCredentials;
      }
    } on DatabaseExpiredException {
      errorMessage = DatabaseExpiredException.message;
      return LoginResult.databaseExpired;
    } on ServerDatabaseSignInException catch (e) {
      errorMessage = e.message;
      return LoginResult.invalidCredentials;
    } on SocketException catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('network is unreachable') ||
          msg.contains('no route to host')) {
        errorMessage = serverUnreachableMessage(
          _normalizeUrl(urlController.text),
          networkDown: msg.contains('network is unreachable'),
        );
      } else if (msg.contains('connection refused')) {
        errorMessage =
            'Server is not responding. Please verify the server URL is correct.';
      } else if (msg.contains('host lookup failed') ||
          msg.contains('failed host lookup')) {
        errorMessage =
            'Server not found. Please check the server URL for typos and '
            'verify your DNS settings.';
      } else {
        errorMessage =
            'Network error occurred. Please check your internet connection '
            'and server URL.';
      }
      return LoginResult.networkError;
    } on TimeoutException {
      errorMessage =
          'Connection timed out. The server may be slow or unreachable. '
          'Please try again.';
      return LoginResult.networkError;
    } on NoInternetException {
      errorMessage =
          'No internet connection. Please check your network settings.';
      return LoginResult.networkError;
    } on ServerUnreachableException {
      errorMessage =
          'Cannot reach the server. Please verify the server URL is correct.';
      return LoginResult.networkError;
    } on OdooException catch (e) {
      // A 2FA-protected account normally comes back as
      // [LoginStatus.twoFactorEnabled] above; this covers the servers that
      // report it as a proper Odoo error instead.
      if (isTwoFactorError(e)) {
        return LoginResult.twoFactorRequired;
      }

      final message = e.message.toLowerCase();
      if (message.contains('invalid login') ||
          message.contains('access denied')) {
        errorMessage =
            'Incorrect email or password. Please check your login credentials.';
      } else if (message.contains('database')) {
        errorMessage =
            'Database access failed. Please verify the selected database is '
            'correct.';
      } else {
        errorMessage = _formatOdooError(e);
      }
      return LoginResult.invalidCredentials;
    } catch (e) {
      if (isTwoFactorError(e)) {
        return LoginResult.twoFactorRequired;
      }

      errorMessage = authFailureMessage(e);
      return classifyAuthFailure(e) == AuthFailure.network
          ? LoginResult.networkError
          : LoginResult.invalidCredentials;
    } finally {
      isLoading = false;
      disableFields = false;
      _safeNotifyListeners();
    }
  }

  Future<void> _setAuthenticationTimestamp() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final currentTime = DateTime.now().millisecondsSinceEpoch;
      await prefs.setInt('lastSuccessfulAuth', currentTime);
    } catch (_) {}
  }

  /// Performs basic regex validation of the provided server URL.
  bool isValidUrl(String url) {
    try {
      String urlToValidate = url.trim();
      if (urlToValidate.isEmpty) return false;

      final urlRegExp = RegExp(
        r'^(https?:\/\/)?'
        r'(([a-z\d]([a-z\d-]*[a-z\d])*)\.)+[a-z]{2,}|'
        r'((\d{1,3}\.){3}\d{1,3})'
        r'(\:\d+)?(\/[-a-z\d%_.~+]*)*'
        r'(\?[;&a-z\d%_.~+=-]*)?'
        r'(\#[-a-z\d_]*)?$',
        caseSensitive: false,
      );

      if (!urlRegExp.hasMatch(urlToValidate)) {
        if (urlToValidate.contains(' ') || urlToValidate.contains('!!'))
          return false;
      }

      if (!urlToValidate.startsWith('http://') &&
          !urlToValidate.startsWith('https://')) {
        urlToValidate = '$_selectedProtocol$urlToValidate';
      }
      final uri = Uri.parse(urlToValidate);
      return uri.hasScheme && uri.host.isNotEmpty && !uri.host.contains(' ');
    } catch (e) {
      return false;
    }
  }

  bool get isFormReady {
    return urlController.text.trim().isNotEmpty &&
        emailController.text.trim().isNotEmpty &&
        passwordController.text.trim().isNotEmpty &&
        (serverPicksDatabase || (database != null && database!.isNotEmpty)) &&
        !isLoading &&
        !isLoadingDatabases;
  }
}
