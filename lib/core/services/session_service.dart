import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import '../models/appsession.dart';
import '../utils/database_expiry.dart';
import '../utils/odoo_binary.dart';
import 'odoo_session_manager.dart';
import 'secure_storage_service.dart';

/// Service that manages the application session state, account storage, and authentication lifecycle.
///
/// This service acts as a central hub for session management, coordinating between
/// [OdooSessionManager] for backend interaction and local storage for account persistence.
class SessionService extends ChangeNotifier {
  static final SessionService instance = SessionService._internal();
  factory SessionService() => instance;
  SessionService._internal();

  AppSessionData? _currentSession;
  bool _isInitialized = false;
  List<Map<String, dynamic>> _storedAccounts = [];

  AppSessionData? get currentSession => _currentSession;
  bool get isInitialized => _isInitialized;
  bool get hasValidSession => _currentSession != null;
  List<Map<String, dynamic>> get storedAccounts => _storedAccounts;

  /// Initializes the [SessionService].
  ///
  /// This sets up global session callbacks, loads the current session from persistent storage,
  /// retrieves the list of stored accounts, performing necessary password migrations,
  /// and ensures the current session is registered in the account list.
  Future<void> initialize() async {
    if (_isInitialized) {
      return;
    }

    OdooSessionManager.setSessionCallbacks(
      onSessionUpdated: (sessionModel) {
        updateSession(sessionModel);
      },
      onSessionCleared: () {
        clearSession();
      },
      onSessionIdRotated: adoptRotatedSessionId,
    );

    _currentSession = await OdooSessionManager.getCurrentSession();

    await _loadStoredAccounts();

    // Migrate passwords from SharedPreferences to secure storage
    await _migratePasswordsToSecureStorage();

    // Auto-store current session if not already stored
    if (_currentSession != null) {
      await _autoStoreCurrentSession();
    }

    _isInitialized = true;

    notifyListeners();
  }

  /// Updates the current session state and notifies listeners.
  void updateSession(AppSessionData newSession) {
    _currentSession = newSession;
    notifyListeners();
  }

  /// Clears the current session from memory and notifies listeners.
  void clearSession() {
    _currentSession = null;
    notifyListeners();
  }

  /// Takes on the id Odoo replaced [previousId] with, in the session held here
  /// and in the saved account that has it, so switching back to the account or
  /// logging out uses an id the server still accepts.
  ///
  /// Listeners are not told: nothing they show depends on the id.
  @visibleForTesting
  Future<void> adoptRotatedSessionId(
    String previousId,
    String sessionId,
  ) async {
    final current = _currentSession;
    if (current != null && current.sessionId == previousId) {
      _currentSession = current.copyWith(
        odooSession: current.odooSession.updateSessionId(sessionId),
      );
    }
    var changed = false;
    for (final account in _storedAccounts) {
      if (account['sessionId']?.toString() == previousId) {
        account['sessionId'] = sessionId;
        changed = true;
      }
    }
    if (changed) await _saveStoredAccountsWithRetry();
  }

  /// Performs a full logout.
  ///
  /// This ends the session on the Odoo server, wipes stored account metadata,
  /// removes all cached passwords, and resets the local service state.
  ///
  /// Every session the device forgets is ended on the server too: the active
  /// one under the id Odoo last rotated it to, and each saved account's,
  /// which would otherwise stay live in Odoo's Devices list with nothing left
  /// on the device to use or end it. Fired and not awaited: a slow or
  /// unreachable server must not hold up the logout itself.
  Future<void> logout() async {
    try {
      final ending = await _sessionsToEnd();

      // Clear the session on the backend
      await OdooSessionManager.logout();

      // Clear stored accounts for privacy
      await _clearStoredAccountsData();

      await _clearPasswordCaches();

      clearSession();

      for (final session in ending) {
        unawaited(
          OdooSessionManager.endServerSession(
            url: session['url']!,
            database: session['database']!,
            sessionId: session['sessionId']!,
          ),
        );
      }
    } catch (e, stackTrace) {}
  }

  /// Signs out of the active account only, after the server ended its
  /// session (Odoo's Preferences → Devices → Log out, a password change,
  /// `db_name` moving to another database).
  ///
  /// Unlike [logout], the other saved accounts stay, and the server is not
  /// asked to end a session it already ended.
  Future<void> signOutEndedSession() async {
    try {
      final session =
          _currentSession ?? await OdooSessionManager.getCurrentSession();
      await OdooSessionManager.logout();
      if (session != null) {
        final identity = _identityOf(session);
        _storedAccounts.removeWhere(
          (stored) => isSameAccount(stored, identity),
        );
        await _saveStoredAccountsWithRetry();
        final secureStorage = SecureStorageService.instance;
        await secureStorage.deletePassword(
          'password_${session.userId}_${session.database}',
        );
        await secureStorage.deletePassword(
          'password_${session.userLogin}_${session.database}',
        );
        await secureStorage.deletePassword(
          'session_password_username_${session.userLogin}',
        );
      }
    } catch (_) {}
    clearSession();
  }

  /// The sessions [logout] ends on the server: the active one under its live
  /// id, and every saved account's.
  Future<List<Map<String, String>>> _sessionsToEnd() async {
    final ending = <Map<String, String>>[];
    try {
      final session = await OdooSessionManager.getCurrentSession();
      if (session != null) {
        ending.add({
          'url': session.serverUrl,
          'database': session.database,
          'sessionId': await OdooSessionManager.liveSessionId(),
        });
      }
      for (final account in _storedAccounts) {
        if (session != null && isSameAccount(account, _identityOf(session))) {
          continue;
        }
        ending.add(_sessionOf(account));
      }
    } catch (_) {}
    return ending;
  }

  /// [session]'s account, keyed the way the stored records are.
  static Map<String, dynamic> _identityOf(AppSessionData session) => {
    'userId': session.userId.toString(),
    'serverUrl': session.serverUrl,
    'database': session.database,
  };

  /// What [OdooSessionManager.endServerSession] needs of a stored [account].
  static Map<String, String> _sessionOf(Map<String, dynamic> account) => {
    'url': (account['serverUrl'] ?? account['url'] ?? '').toString(),
    'database': (account['database'] ?? '').toString(),
    'sessionId': (account['sessionId'] ?? '').toString(),
  };

  // Account management methods

  /// Loads the list of accounts previously saved to [SharedPreferences].
  Future<void> _loadStoredAccounts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      List<String> storedAccountsJson =
          prefs.getStringList('stored_accounts') ?? [];

      _storedAccounts = storedAccountsJson
          .map((json) {
            try {
              final decoded = Map<String, dynamic>.from(jsonDecode(json));

              return decoded;
            } catch (e) {
              return null;
            }
          })
          .where((account) => account != null)
          .cast<Map<String, dynamic>>()
          .toList();

      // Clean up any duplicate accounts
      await _cleanupDuplicateAccounts();

      notifyListeners();
    } catch (e) {
      _storedAccounts = [];
    }
  }

  /// Ensures the active session is present in the persistent account list.
  Future<void> _autoStoreCurrentSession() async {
    if (_currentSession == null) return;

    final currentExists = _storedAccounts.any(
      (account) =>
          account['userId'] == _currentSession!.userId.toString() &&
          account['serverUrl'] == _currentSession!.serverUrl &&
          account['database'] == _currentSession!.database,
    );

    if (!currentExists) {
      // Stored with an empty password at first. A server that never answers
      // must not hold up the start of the app; the account is still stored if
      // the answer comes later.
      await storeAccount(
        _currentSession!,
        '',
      ).timeout(const Duration(seconds: 15), onTimeout: () {});
    }
  }

  /// Removes duplicate account entries from the local storage list.
  Future<void> _cleanupDuplicateAccounts() async {
    final uniqueAccounts = <String, Map<String, dynamic>>{};

    for (final account in _storedAccounts) {
      final userId = account['userId']?.toString() ?? '';
      final serverUrl = account['serverUrl']?.toString() ?? '';
      final database = account['database']?.toString() ?? '';

      if (userId.isEmpty || serverUrl.isEmpty || database.isEmpty) {
        continue;
      }

      final key = '${userId}_${serverUrl}_$database';

      if (!uniqueAccounts.containsKey(key)) {
        uniqueAccounts[key] = account;
      } else {
        final existing = uniqueAccounts[key]!;
        final currentHasPassword =
            account['password']?.toString().isNotEmpty == true;
        final existingHasPassword =
            existing['password']?.toString().isNotEmpty == true;

        if (currentHasPassword && !existingHasPassword) {
          uniqueAccounts[key] = account;
        }
      }
    }

    final originalCount = _storedAccounts.length;
    _storedAccounts = uniqueAccounts.values.toList();

    if (_storedAccounts.length != originalCount) {
      await _saveStoredAccountsWithRetry();
    }
  }

  /// Saves an account's metadata and password for future sessions.
  ///
  /// Metadata such as user name and server URL are stored in [SharedPreferences],
  /// while the [password] is stored using [SecureStorageService].
  Future<void> storeAccount(
    AppSessionData session,
    String password, {
    bool markAsCurrent = true,
  }) async {
    try {
      // Kept when the server does not answer the question below.
      final identity = _identityOf(session);
      final known = _storedAccounts
          .where((account) => isSameAccount(account, identity))
          .firstOrNull;
      String? imageBase64 = known?['imageBase64']?.toString();
      String userDisplayName =
          known?['userName']?.toString() ?? session.userLogin;

      // Try to fetch user details including image
      try {
        final client = await OdooSessionManager.getClient();

        if (client != null && session.userId != null) {
          final userDetails = await client.callKw({
            'model': 'res.users',
            'method': 'read',
            'args': [
              [session.userId],
              ['name', 'image_1920'],
            ],
            'kwargs': {},
          });

          if (userDetails is List && userDetails.isNotEmpty) {
            final user = userDetails.first as Map;
            final n = user['name'];
            if (n != null && n != false) {
              userDisplayName = n.toString();
            }
            // `toString()` here stored the whole {filename, content, size}
            // map as text on Odoo 20, which never decodes as an image.
            imageBase64 = odooImageToBase64(user['image_1920']);
          }
        }
      } catch (e) {}

      // The call above may have had Odoo replace the session id.
      session = OdooSessionManager.withNewestId(session);

      // Create account data (WITHOUT password - stored securely)
      final accountData = {
        'id': session.userId.toString(),
        'name': userDisplayName,
        'email': session.userLogin,
        'url': session.serverUrl.trim(),
        'database': session.database,
        'username': session.userLogin,
        'isCurrent': markAsCurrent,
        'lastLogin': DateTime.now().toIso8601String(),
        'imageBase64': imageBase64?.isNotEmpty == true ? imageBase64 : null,
        // Keep compatibility fields
        'userId': session.userId.toString(),
        'userName': userDisplayName,
        'serverUrl': session.serverUrl,
        // DON'T store password here - use secure storage
        'sessionId': session.sessionId,

        // Everything below is what makes an account switch able to *reuse*
        // the saved session instead of doing a fresh password login. Without
        // it the stored record could not rebuild an OdooSession, so every
        // switch re-authenticated — and, for a 2FA account, replayed the
        // whole TOTP flow.
        'partnerId': session.odooSession.partnerId,
        'companyId': session.odooSession.companyId,
        'selectedCompanyId': session.selectedCompanyId,
        'allowedCompanyIds': session.allowedCompanyIds,
        'userLang': session.odooSession.userLang,
        'userTz': session.odooSession.userTz,
        'isSystem': session.odooSession.isSystem,
        'serverVersion': session.odooSession.serverVersion,
        // Carried so switching back to this account does not rebuild it as
        // an ordinary one and then try to refresh it with the password.
        'usesTwoFactor': session.usesTwoFactor,
        // The full payload. The flat fields above are kept as a fallback for
        // records written before this existed; they cannot carry the allowed
        // company list.
        'session': jsonEncode(session.odooSession.toJson()),
      };

      // Mark all other accounts as not current only if this account is being marked as current
      if (markAsCurrent) {
        for (var account in _storedAccounts) {
          account['isCurrent'] = false;
        }
      }

      final existingIndex = _storedAccounts.indexWhere(
        (account) =>
            account['id'] == accountData['id'] &&
            account['url'] == accountData['url'] &&
            account['database'] == accountData['database'],
      );

      if (existingIndex != -1) {
        _storedAccounts[existingIndex] = accountData;
      } else {
        _storedAccounts.insert(0, accountData);
      }

      await _saveStoredAccountsWithRetry();

      // Store password with multiple patterns
      if (password.isNotEmpty) {
        await _storePasswordWithMultiplePatterns(session, password);
      }

      notifyListeners();
    } catch (e) {
      rethrow;
    }
  }

  /// Carries a changed display name and/or photo of the signed-in user to every
  /// place the app keeps them, so an edit on the profile screen shows up
  /// everywhere at once instead of only after the next login:
  ///
  ///  * the active session — what `session.odooSession.userName` readers see;
  ///  * the saved account record — the switch-account list reads `userName` /
  ///    `imageBase64` from it, and its embedded `session` payload is what a
  ///    switch *back* to this account restores, so it has to carry the new name
  ///    too or the session would come back with the old one.
  ///
  /// [name] is ignored when null or blank — a failed read must never blank a
  /// good name. A photo can legitimately be removed, so [imageBase64] null
  /// means "no photo"; it is only applied when [updateImage] is true, i.e. when
  /// the caller actually read the image field.
  ///
  /// [userId] is the account the values were read for. The read is async, so
  /// an account switch can land in between; values for a different account are
  /// dropped rather than written onto whichever account is active by then.
  Future<void> updateCurrentUserIdentity({
    String? name,
    String? imageBase64,
    bool updateImage = false,
    int? userId,
  }) async {
    final session = await OdooSessionManager.getCurrentSession();
    if (session == null) return;
    if (userId != null && userId != session.userId) return;

    final newName = name?.trim();
    final hasName = newName != null && newName.isNotEmpty;

    var active = session;
    if (hasName && newName != session.odooSession.userName) {
      // Also reaches [updateSession] through the session callback, which is
      // what tells listeners of this service the session changed.
      active = await OdooSessionManager.updateUserName(newName) ?? session;
    }

    final index = _storedAccounts.indexWhere(
      (stored) => isSameAccount(stored, {
        'userId': active.userId.toString(),
        'serverUrl': active.serverUrl,
        'database': active.database,
      }),
    );
    if (index == -1) return;

    final account = Map<String, dynamic>.from(_storedAccounts[index]);
    var changed = false;

    if (hasName &&
        (account['userName'] != newName || account['name'] != newName)) {
      account['userName'] = newName;
      account['name'] = newName;
      // Only a record that has a payload gets one written back; an older
      // record without it must not sprout an empty `session` key.
      if (account['session'] is String) {
        account['session'] = _sessionPayloadWithUserName(
          account['session'],
          newName,
        );
      }
      changed = true;
    }

    if (updateImage && account['imageBase64'] != imageBase64) {
      account['imageBase64'] = imageBase64;
      changed = true;
    }

    if (!changed) return;

    _storedAccounts[index] = account;
    await _saveStoredAccountsWithRetry();
    notifyListeners();
  }

  /// A stored account's serialized `session` with `userName` replaced, leaving
  /// every other field (session id, companies, ...) exactly as it was saved.
  /// Returned untouched when it is absent or unreadable — records written
  /// before the payload existed rebuild the name from the flat fields instead.
  static Object? _sessionPayloadWithUserName(Object? raw, String userName) {
    if (raw is! String || raw.isEmpty) return raw;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return raw;
      return jsonEncode({...decoded, 'userName': userName});
    } catch (_) {
      return raw;
    }
  }

  /// Rebuilds a full [AppSessionData] from a stored account record, or null
  /// when the record is too old or incomplete to reconstruct one.
  ///
  /// This is what lets a switch skip re-authentication: the saved session
  /// cookie is reinstated directly, and only if the server rejects it (see
  /// [isRestoredSessionLive]) does the caller fall back to a password login.
  AppSessionData? buildSessionFromStoredAccount(
    Map<String, dynamic> account,
    String password,
  ) {
    try {
      final sessionId = account['sessionId']?.toString();
      final userLogin =
          account['username']?.toString() ?? account['userName']?.toString();
      final database = account['database']?.toString();
      final serverUrl = account['serverUrl']?.toString();
      final userId = int.tryParse(account['userId']?.toString() ?? '');

      if (sessionId == null ||
          sessionId.isEmpty ||
          userLogin == null ||
          userLogin.isEmpty ||
          database == null ||
          database.isEmpty ||
          serverUrl == null ||
          serverUrl.isEmpty ||
          userId == null ||
          password.isEmpty) {
        return null;
      }

      final partnerId =
          int.tryParse(account['partnerId']?.toString() ?? '') ?? 0;
      final companyId =
          int.tryParse(account['companyId']?.toString() ?? '') ?? 0;
      final selectedCompanyId = int.tryParse(
        account['selectedCompanyId']?.toString() ?? '',
      );
      final allowedCompanyIds =
          (account['allowedCompanyIds'] as List?)
              ?.map((e) => int.tryParse(e.toString()) ?? -1)
              .where((e) => e > 0)
              .toList() ??
          const <int>[];

      final odooSession =
          _restoreStoredSession(
            account['session'],
            userId: userId,
            database: database,
            sessionId: sessionId,
          ) ??
          OdooSession(
            id: sessionId,
            userId: userId,
            partnerId: partnerId,
            companyId: companyId,
            allowedCompanies: const [],
            userLogin: userLogin,
            userName:
                account['userName']?.toString() ??
                account['name']?.toString() ??
                userLogin,
            userLang: account['userLang']?.toString() ?? 'en_US',
            userTz: account['userTz']?.toString() ?? 'UTC',
            isSystem: account['isSystem'] == true,
            dbName: database,
            serverVersion: account['serverVersion']?.toString() ?? '',
          );

      return AppSessionData(
        odooSession: odooSession,
        password: password,
        serverUrl: serverUrl,
        database: database,
        selectedCompanyId: selectedCompanyId,
        allowedCompanyIds: allowedCompanyIds,
        usesTwoFactor: account['usesTwoFactor'] == true,
      );
    } catch (_) {
      return null;
    }
  }

  /// Rebuilds a stored account's [OdooSession] from its saved payload, or
  /// null when the record predates it, cannot be parsed, or names a
  /// different account than the record's own flat fields — an identity
  /// guard, so a corrupted record can never hand back someone else's
  /// session.
  static OdooSession? _restoreStoredSession(
    Object? raw, {
    required int userId,
    required String database,
    required String sessionId,
  }) {
    if (raw is! String || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final restored = OdooSession.fromJson(Map<String, dynamic>.from(decoded));
      if (restored.userId != userId || restored.dbName != database) return null;
      return restored.id == sessionId
          ? restored
          : restored.updateSessionId(sessionId);
    } catch (_) {
      return null;
    }
  }

  /// Whether the server still accepts [session]'s saved cookie, asked without
  /// doing a password login or making [session] the active one.
  ///
  /// A session the server ended answers false. A server that can't tell is not
  /// a dead session: that error is thrown, so the switch reports it instead of
  /// asking for a sign-in.
  Future<bool> isRestoredSessionLive(AppSessionData session) async {
    final info = await OdooSessionManager.sessionInfoOf(
      serverUrl: session.serverUrl,
      sessionId: session.sessionId,
    );
    return info != null && info['uid'] == session.userId;
  }

  /// Whether the database behind the restored session that is now active has
  /// expired.
  ///
  /// A restored session never goes through `authenticate()`, where the check
  /// runs for a password login, so the account switcher asks here once
  /// [isRestoredSessionLive] has said the cookie still works. Fails open, like
  /// the check itself.
  Future<bool> isRestoredDatabaseExpired() async {
    try {
      final client = await OdooSessionManager.getClientEnsured();
      return await DatabaseExpiry.isExpired(client);
    } catch (_) {
      return false;
    }
  }

  /// Securely stores the [password] using multiple key patterns for robustness.
  Future<void> _storePasswordWithMultiplePatterns(
    AppSessionData session,
    String password,
  ) async {
    if (password.isEmpty) return;

    try {
      final secureStorage = SecureStorageService.instance;

      // Store password with multiple patterns for reliable retrieval
      await secureStorage.storePassword(
        'password_${session.userId}_${session.database}',
        password,
      );
      await secureStorage.storePassword(
        'password_${session.userLogin}_${session.database}',
        password,
      );
    } catch (e) {}
  }

  /// Attempts to retrieve a password from secure storage using various key patterns.
  Future<String?> retrievePasswordWithMultiplePatterns(
    Map<String, dynamic> accountData,
  ) async {
    try {
      final secureStorage = SecureStorageService.instance;
      final userId = accountData['id'] ?? accountData['userId'];
      final username = accountData['username'] ?? accountData['email'];
      final database = accountData['database'];

      // Try multiple password patterns in secure storage
      List<String> passwordKeys = [
        'password_${userId}_$database',
        'password_${username}_$database',
      ];

      for (String key in passwordKeys) {
        final password = await secureStorage.getPassword(key);
        if (password != null && password.isNotEmpty) {
          return password;
        }
      }

      return null;
    } catch (e) {
      return null;
    }
  }

  /// Persists the [_storedAccounts] list to local storage with exponential backoff retry.
  Future<void> _saveStoredAccountsWithRetry() async {
    int maxRetries = 3;
    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      try {
        final prefs = await SharedPreferences.getInstance();

        // JSON encode accounts
        final updatedAccountsJson = _storedAccounts
            .map((account) => jsonEncode(account))
            .toList();

        await prefs.setStringList('stored_accounts', updatedAccountsJson);

        return;
      } catch (e) {
        if (attempt == maxRetries) {
        } else {
          await Future.delayed(Duration(milliseconds: 100 * attempt));
        }
      }
    }
  }

  /// Removes an account and its metadata from the stored account list.
  Future<void> removeStoredAccount(int accountIndex) async {
    if (accountIndex < 0 || accountIndex >= _storedAccounts.length) {
      return;
    }

    _storedAccounts.removeAt(accountIndex);
    await _saveStoredAccountsWithRetry();
    notifyListeners();
  }

  /// Removes the stored account that [account] identifies.
  ///
  /// An account is the triple (user, server, database) — the same key
  /// [_cleanupDuplicateAccounts] dedupes on and [_autoStoreCurrentSession]
  /// matches on. The remove path used to look the row up by `userId`
  /// alone, which is not unique: `admin` is user 2 on practically every
  /// Odoo database, so with two such accounts saved, `indexWhere` returned
  /// whichever was stored first. Removing the second silently removed the
  /// first instead, leaving the row the user actually tapped still sitting
  /// there — "sometimes it doesn't remove".
  ///
  /// Returns whether a row was found and removed.
  ///
  /// Nothing on the device could end the removed account's session once it
  /// is gone, so it is ended on the server now (fired and not awaited)
  /// rather than left live in Odoo's Devices list.
  Future<bool> removeStoredAccountMatching(Map<String, dynamic> account) async {
    final index = _storedAccounts.indexWhere(
      (stored) => isSameAccount(stored, account),
    );
    if (index == -1) return false;

    final session = _sessionOf(_storedAccounts[index]);
    await removeStoredAccount(index);
    unawaited(
      OdooSessionManager.endServerSession(
        url: session['url']!,
        database: session['database']!,
        sessionId: session['sessionId']!,
      ),
    );
    return true;
  }

  /// Whether two stored records describe the same account.
  ///
  /// Compared as strings because these records are read back from JSON,
  /// where a user id may have been written as either a number or a string.
  @visibleForTesting
  static bool isSameAccount(Map<String, dynamic> a, Map<String, dynamic> b) {
    String field(Map<String, dynamic> row, String primary, String fallback) =>
        (row[primary] ?? row[fallback] ?? '').toString();

    return field(a, 'userId', 'id') == field(b, 'userId', 'id') &&
        field(a, 'serverUrl', 'url') == field(b, 'serverUrl', 'url') &&
        field(a, 'database', 'database') == field(b, 'database', 'database');
  }

  /// Direct update of both memory state and global Odoo session manager.
  Future<bool> updateSessionDirectly(AppSessionData newSession) async {
    try {
      _currentSession = newSession;

      await OdooSessionManager.updateSession(newSession);

      notifyListeners();

      return true;
    } catch (e) {
      return false;
    }
  }

  /// Convenience method to switch the active session to a different account.
  Future<bool> switchToAccount(AppSessionData newSession) async {
    return await updateSessionDirectly(newSession);
  }

  // Legacy method for compatibility with login provider
  /// Compatibility method for updating credentials of the current active session.
  Future<void> updateAccountCredentials(
    String username,
    String password,
  ) async {
    if (_currentSession != null) {
      await _storePasswordWithMultiplePatterns(_currentSession!, password);
    }
  }

  /// Permanently removes account list metadata from storage.
  Future<void> _clearStoredAccountsData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('stored_accounts');
      _storedAccounts = [];
    } catch (e) {}
  }

  /// Wipes all stored passwords from the device's secure storage.
  Future<void> _clearPasswordCaches() async {
    try {
      await SecureStorageService.instance.clearAll();
    } catch (e) {}
  }

  /// Migrate passwords from SharedPreferences to secure storage
  Future<void> _migratePasswordsToSecureStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      if (prefs.getBool('passwords_migrated') == true) {
        return;
      }

      final secureStorage = SecureStorageService.instance;
      int migratedCount = 0;

      // Migrate all password keys from SharedPreferences
      final allKeys = prefs.getKeys();
      for (final key in allKeys) {
        if (key.startsWith('password_')) {
          final password = prefs.getString(key);
          if (password != null && password.isNotEmpty) {
            await secureStorage.storePassword(key, password);
            await prefs.remove(key);
            migratedCount++;
          }
        }
      }

      await prefs.setBool('passwords_migrated', true);
    } catch (e) {}
  }
}
