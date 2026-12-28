import 'package:flutter/material.dart';
import 'package:mobo_todo/core/utils/odoo_datetime.dart';
import 'package:mobo_todo/core/utils/odoo_version.dart';
import 'package:http/http.dart';
import 'package:mobo_todo/core/services/odoo_session_manager.dart';
import 'package:mobo_todo/features/dashboard%20screen/provider/dash_board_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_views.dart';
import 'package:mobo_todo/features/addTask%20screen/model/user_model.dart';
import 'package:provider/provider.dart';

/// State of the task form: assignees, dates and saving.
class AddTaskProvider with ChangeNotifier {
  int userPage = 0;
  List<UserModel> userList = [];
  List<UserModel> selectedUserItems = [];
  bool isLoggedUserAutomaticallyAdded = false;
  bool isEmpty = false;
  bool isLoading = false;
  String userQuery = "";

  dynamic updateResponse;

  void clearProvider() {
    selectedUserItems.clear();
    userQuery = "";
    bool isLoggedUserAutomaticallyAdded = false;

    notifyListeners();
  }

  void emptytask() {
    isEmpty = true;
    notifyListeners();
  }

  void clearValidation(String value) {
    isEmpty = false;

    notifyListeners();
  }

  List<UserModel> getUsername(String query) {
    return userList
        .where((user) => user.name.toLowerCase().contains(query.toLowerCase()))
        .toList();
  }

  Future<void> searchUser(String query) async {
    userQuery = query;
    notifyListeners();
    fethcUsers();
  }

  void removeSelection(String username) {
    selectedUserItems.removeWhere((item) => item.name == username);
    notifyListeners();
  }

  /// The date a picker should open on for an existing [value], or today
  /// when there is none.
  ///
  /// Parsed through [OdooDateTime] rather than `DateTime.parse`: the wire
  /// value is UTC, and reading it as local opened the picker on the wrong
  /// day whenever the deadline sat near midnight. A bare date is taken at
  /// face value, since a Date field has no timezone to convert from.
  DateTime getInitialdate(String value) {
    return OdooDateTime.parse(value) ?? DateTime.now();
  }

  /// Replaces the assignee selection with [ids], preserving the order the
  /// picker returned them in.
  ///
  /// The multi-select field hands back the whole selection at once rather
  /// than one toggle at a time, so it needs a set-all entry point next to
  /// the existing per-item [checkUserItem]/[removeSelection] pair.
  void setSelectedUserIds(List<int> ids) {
    selectedUserItems = [
      for (final id in ids) ...userList.where((u) => u.id == id).take(1),
    ];
    notifyListeners();
  }

  void checkUserItem(UserModel user) {
    final exists = selectedUserItems.any((u) => u.id == user.id);
    if (exists) {
      selectedUserItems.removeWhere((u) => u.id == user.id);
    } else {
      selectedUserItems.add(user);
    }
    notifyListeners();
  }

  Future<void> setInitialUser() async {
    final session = await OdooSessionManager.getCurrentSession();

    final loggedUsername = session!.odooSession.userName ?? "";
    final match = userList.firstWhere(
      (e) => e.name == loggedUsername,
      orElse: () => UserModel(id: 0, name: ""),
    );
    if (match.id != 0 && !selectedUserItems.any((u) => u.id == match.id)) {
      selectedUserItems.add(match);
      isLoggedUserAutomaticallyAdded = true;
      notifyListeners();
    }
  }

  Future<void> fethcUsers() async {
    final session = await OdooSessionManager.getCurrentSession();
    final userId = session!.userId;
    final userResult = await OdooSessionManager.callKwWithCompany({
      'model': 'res.users',
      'method': 'search_read',
      'args': [],
      'kwargs': {
        'domain': userQuery.isNotEmpty
            ? [
                ['name', 'ilike', userQuery],
                ['share', '=', false],
                ['active', '=', true],
              ]
            : [
                ['share', '=', false],
                ['active', '=', true],
              ],
        'fields': ['id', 'name', "image_1920"],
      },
    });
    final List<dynamic> users = userResult;
    userList.clear();
    notifyListeners();
    userList = users.map((user) => UserModel.fromJson(user)).toList();
    if (!isLoggedUserAutomaticallyAdded) await setInitialUser();
  }

  String? mapPriority({
    required int selectedIndex,
    required String serverVersion,
  }) {
    // Compared against the major version, not the raw server string: the
    // old `serverVersion == "17"` / `== "18"` checks never matched, so
    // every server fell through to the 19+ branch and 18 servers were sent
    // priority values they reject.
    return OdooVersion.priorityValue(
      major: OdooVersion.majorOf(serverVersion),
      selectedIndex: selectedIndex,
    );
  }

  Future<bool> addTask(
    BuildContext context, {
    int? id,
    required String name,
    List<int>? userId,
    List<int>? tagId,
    String? description,
    int? priority,
    String? deadline,
  }) async {
    // Popping the route doesn't tell the platform to hide the keyboard on
    // its own, so a task created/updated with the title field still focused
    // left the keyboard hanging open over whatever screen came back into
    // view.
    FocusManager.instance.primaryFocus?.unfocus();

    isLoading = true;
    notifyListeners();

    try {
      final client = await OdooSessionManager.getClient();
      final serverVersion = client!.sessionId!.serverVersion;
      final odooVersion = OdooVersion.majorOf(serverVersion);

      final Map<String, dynamic> data = {
        'name': name,
        'user_ids': [
          [6, 0, userId ?? []],
        ],
        'tag_ids': [
          [6, 0, tagId ?? []],
        ],
        // The form's description field is a rich-text editor that
        // already produces real HTML (MoboHtmlEditor), so it is sent
        // through unchanged rather than re-wrapped.
        'description': description ?? "",
      };

      final priorityValue = mapPriority(
        selectedIndex: priority ?? 0,
        serverVersion: serverVersion,
      );

      if (priorityValue != null) {
        data['priority'] = priorityValue;
      }

      // Sent on every version. It used to be gated on `odooVersion == 19`,
      // so a deadline entered on the create form was silently dropped on 17
      // and 18 — while updateTask sent it unconditionally, meaning the same
      // task could not be given a deadline when created but could when
      // edited. The value arrives already formatted for Odoo (UTC,
      // `yyyy-MM-dd HH:mm:ss`) by OdooDateTime.
      if (deadline != null && deadline.isNotEmpty) {
        data['date_deadline'] = deadline;
      }

      await OdooSessionManager.callKwWithCompany({
        'model': 'project.task',
        'method': 'create',
        'args': [data],
        'kwargs': {},
      });

      // Pull the list and the dashboard counts back in line with the server
      // before leaving this screen. Without it the new task simply did not
      // appear until something else happened to trigger a refetch.
      await _refreshTaskViews(context);

      // No Navigator.pop, snackbar or selection reset here: the form owns
      // all three. This used to pop the form on failure too — taking what
      // the user had typed with it — and cleared the picked tags while the
      // form was still on screen, so it visibly emptied as it closed.
      isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      isLoading = false;
      notifyListeners();

      return false;
    }
  }

  Future<bool> updateTask(
    BuildContext context, {
    required int id,
    required String name,
    List<int>? userId,
    List<int>? tagId,
    String? description,
    String? priority,
    String? deadline,
  }) async {
    // Popping the route doesn't tell the platform to hide the keyboard on
    // its own, so a task created/updated with the title field still focused
    // left the keyboard hanging open over whatever screen came back into
    // view.
    FocusManager.instance.primaryFocus?.unfocus();

    isLoading = true;
    notifyListeners();
    // Removed a hard-coded one-second delay before the write even started.
    try {
      final data = {
        'name': name,
        'user_ids': [
          [6, 0, userId ?? []],
        ],
        'tag_ids': [
          [6, 0, tagId ?? []],
        ],
        // The form's description field is a rich-text editor that
        // already produces real HTML (MoboHtmlEditor), so it is sent
        // through unchanged rather than re-wrapped.
        'description': description ?? "",
        'date_deadline': deadline ?? false,
        'priority': priority ?? "0",
      };
      final updateTask = await OdooSessionManager.callKwWithCompany({
        'model': 'project.task',
        'method': 'write',
        'args': [
          [id],
          data,
        ],
        'kwargs': {},
      });
      updateResponse = updateTask;

      // Awaited, and paired with the counts. The refetch used to be
      // fire-and-forget, so this screen popped while it was still in flight
      // and the list behind it often rebuilt with the pre-edit row.
      await _refreshTaskViews(context);

      // The form pops itself and reports the outcome; see [addTask].
      isLoading = false;
      notifyListeners();

      return true;
    } catch (e) {
      isLoading = false;
      notifyListeners();

      return false;
    }
  }

  /// Re-reads everything a task mutation can change.
  ///
  /// A create, edit or delete moves rows between pages, changes the totals
  /// and shifts every dashboard count, so both views are refreshed together
  /// rather than each call site remembering to do it — which is how the
  /// list and the counts drifted apart in the first place.
  /// Now the shared [refreshTaskViews], so the mark-as-done toggle on the
  /// list card refreshes exactly what saving the form does.
  Future<void> _refreshTaskViews(BuildContext context) =>
      refreshTaskViews(context);

  Future<void> deleteTask(int taskId, BuildContext context) async {
    isLoading = true;
    notifyListeners();
    try {
      await OdooSessionManager.callKwWithCompany({
        'model': 'project.task',
        'method': 'unlink',
        'args': [
          [taskId],
        ],
        'kwargs': {},
      });

      // Was `selectedScreen = 1` assigned straight onto the provider, which
      // changes the field without notifying anyone — the tab bar and body
      // stayed on whatever was showing. Routed through the setter, and
      // followed by the refetch that actually removes the deleted row.
      if (context.mounted) {
        context.read<DashBoardProvider>().screens(1);
      }
      await _refreshTaskViews(context);

      isLoading = false;
      notifyListeners();
    } catch (e) {
      isLoading = false;
      notifyListeners();
    }
  }
}
