import 'odoo_session_manager.dart';

/// Why [TodoAccessService.checkUserAccess] refused the currently
/// authenticated user.
enum AccessDenial {
  /// The user is a portal or public user (`res.users.share == true`) — never
  /// an internal employee, regardless of any group it happens to carry.
  portalUser,

  /// An internal user, but one the server will not let read or write
  /// `project.task` — the single model every screen in this app is built on.
  noTodoAccess,
}

extension AccessDenialMessage on AccessDenial {
  /// What to tell the user, in the same words the login screens use.
  String get message => switch (this) {
    AccessDenial.portalUser =>
      'Portal users cannot use this app. Please log in with an internal '
          'user account.',
    AccessDenial.noTodoAccess =>
      'This user account does not have To-do access. Please contact your '
          'administrator.',
  };
}

/// Thrown when the account being switched to cannot use this app, so the
/// caller can tell the user why instead of reporting a generic failure.
class AccountAccessDeniedException implements Exception {
  const AccountAccessDeniedException(this.denial);

  final AccessDenial denial;

  String get message => denial.message;

  @override
  String toString() => message;
}

/// Checks whether the currently authenticated session is allowed to use this
/// app's To-do features: the `project_todo` (or at minimum `project`) module
/// must be installed, and the user must be an internal user who can work
/// with `project.task`.
///
/// Both checks read the *current* session fresh on every call rather than
/// caching: an account switch must never see an answer computed for the
/// previous account.
class TodoAccessService {
  /// The Odoo modules that can back this app's task screens.
  ///
  /// `project_todo` is Odoo's own "To-do" app. `project` is accepted as well
  /// because it is what actually defines `project.task`,
  /// `personal_stage_type_id` and the project-less tasks this app reads — a
  /// server carrying only `project` runs this app correctly.
  static const List<String> requiredModules = ['project_todo', 'project'];

  static String? _pendingSignOutMessage;

  /// Records [message] to be shown once the app lands back on the
  /// server-setup screen after [AppEntry] signs a user out because their
  /// already-active session failed the module/access check on resume.
  static void setPendingSignOutMessage(String message) {
    _pendingSignOutMessage = message;
  }

  /// Returns the message set by [setPendingSignOutMessage], clearing it so
  /// it is only ever shown once.
  static String? consumePendingSignOutMessage() {
    final message = _pendingSignOutMessage;
    _pendingSignOutMessage = null;
    return message;
  }

  /// True if this app's backing module is installed on the connected server.
  /// Every task screen depends on `project.task`, so its absence means the
  /// app cannot function here at all.
  Future<bool> isTodoModuleInstalled() async {
    try {
      final result = await OdooSessionManager.callKwWithCompany({
        'model': 'ir.module.module',
        'method': 'search_count',
        'args': [
          [
            ['name', 'in', requiredModules],
            ['state', '=', 'installed'],
          ],
        ],
        'kwargs': const {},
      });
      return (result is int ? result : 0) > 0;
    } catch (_) {
      // A transient RPC failure must not be mistaken for "module missing" —
      // the caller would lock the user out over a network hiccup rather than
      // an actual server configuration problem.
      return true;
    }
  }

  /// Returns the reason the current user is refused, or null when they may
  /// proceed.
  ///
  /// `res.users.share` is checked first: it is a plain field read (never
  /// subject to `has_group`'s own-user restriction added in Odoo 18) and is
  /// the definitive "this is not an internal employee" signal on every
  /// version. `has_group('base.group_user')` is checked afterwards, scoped to
  /// the caller's own user id — the one case Odoo 18's added `has_group`
  /// restriction always allows, since a user is always permitted to ask
  /// about their own groups.
  Future<AccessDenial?> checkUserAccess() async {
    try {
      final session = await OdooSessionManager.getCurrentSession();
      final userId = session?.userId;
      if (userId == null) return null;

      final read = await OdooSessionManager.callKwWithCompany({
        'model': 'res.users',
        'method': 'read',
        'args': [
          [userId],
          ['share'],
        ],
        'kwargs': const {},
      });
      if (read is List && read.isNotEmpty) {
        final row = read.first;
        if (row is Map && row['share'] == true) {
          return AccessDenial.portalUser;
        }
      }

      final isInternal = await OdooSessionManager.callKwWithCompany({
        'model': 'res.users',
        'method': 'has_group',
        'args': [
          [userId],
          'base.group_user',
        ],
        'kwargs': const {},
      });
      if (isInternal != true) return AccessDenial.noTodoAccess;

      // An internal user can still be denied `project.task` by record rules
      // or a stripped-down group set. Probed with the cheapest possible read;
      // only an explicit access error counts, so a version difference or a
      // dropped request cannot turn into a lockout.
      try {
        await OdooSessionManager.callKwWithCompany({
          'model': 'project.task',
          'method': 'search_count',
          'args': [
            [
              ['id', '=', 0],
            ],
          ],
          'kwargs': const {},
        });
      } catch (e) {
        final message = e.toString().toLowerCase();
        final isAccessError =
            message.contains('accesserror') ||
            message.contains('access error') ||
            message.contains('not allowed to access') ||
            message.contains('do not have access') ||
            message.contains("n'êtes pas autorisé");
        if (isAccessError) return AccessDenial.noTodoAccess;
      }

      return null;
    } catch (_) {
      // Fail open: never lock a user out over a transient RPC failure. A
      // genuine denial is re-checked on every login/switch/resume, so it
      // cannot be permanently bypassed by one flaky request.
      return null;
    }
  }
}
