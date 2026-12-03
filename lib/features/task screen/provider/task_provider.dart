import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobo_todo/core/utils/odoo_version.dart';
import 'package:mobo_todo/core/services/odoo_session_manager.dart';
import 'package:mobo_todo/features/addTask%20screen/model/personal_stages_model.dart';
import 'package:mobo_todo/features/task%20screen/model/Task_model.dart';

/// Provider for managing tasks, handling filtering, pagination, and Odoo interaction.
class TaskProvider with ChangeNotifier {
  /// Major Odoo version of the signed-in account, or 0 while unknown.
  ///
  /// This used to be set only as a side effect of [fetchTasks], which left
  /// two windows where it was wrong: before the first fetch finished (and
  /// forever, if that fetch threw) it was empty, and on an account switch
  /// it kept the *previous* server's number until the new account's first
  /// fetch landed. Both matter because the task shape differs by version —
  /// 17 and 18 offer a single priority star where 19 offers three — so the
  /// wrong number renders the wrong form. [loadOdooVersion] reads it from
  /// the session instead, which is known as soon as the account is.
  int _odooMajorVersion = 0;
  int get odooMajorVersion => _odooMajorVersion;

  /// The same value as the string the older call sites compare against.
  String get odooVersion => _odooMajorVersion == 0 ? '' : '$_odooMajorVersion';

  /// Reads the server version off the current session.
  Future<void> loadOdooVersion() async {
    final session = await OdooSessionManager.getCurrentSession();
    _setOdooVersion(OdooVersion.majorOf(session?.odooSession.serverVersion));
  }

  /// Sets the version without a session, so a test can reproduce the state
  /// an account switch has to clear.
  @visibleForTesting
  void debugSetOdooVersion(int major) => _setOdooVersion(major);

  void _setOdooVersion(int major) {
    if (major == _odooMajorVersion) return;
    _odooMajorVersion = major;
    notifyListeners();
  }

  List<TaskModel> todoList = [];

  /// Whether a fetch has ever completed for the current account.
  ///
  /// Same reason as on the dashboard: [isLoading] starts false, so the list
  /// rendered its empty state for a frame before the first fetch began.
  bool _hasCompletedLoad = false;

  /// True while there is nothing trustworthy to show yet.
  bool get isBusy => isLoading || !_hasCompletedLoad;

  /// Marks this provider busy **synchronously**, without notifying.
  ///
  /// A tab screen starts its fetch from a post-frame callback, so frame 1
  /// paints before the fetch has set any loading flag. When the data was
  /// already loaded (the Dashboard fetches tasks and activities too), that
  /// first frame showed the *old* content, the fetch then flipped the flag,
  /// and the shimmer appeared on top — the "content, then loading, then
  /// content" flicker.
  ///
  /// Called at the top of `initState`, before the first build, so the
  /// screen's very first frame is already the loading state. It deliberately
  /// does not call `notifyListeners()`: doing so during `initState` would
  /// mark ancestors dirty mid-build. The build that immediately follows
  /// reads the new value anyway.
  void markBusy() {
    isLoading = true;
  }

  /// Puts the provider in the "a fetch already finished" state without
  /// going near the network, so a test can reproduce the case the flicker
  /// needed: a tab opening on top of data some earlier screen had loaded.
  @visibleForTesting
  void debugMarkLoadCompleted() {
    _hasCompletedLoad = true;
    isLoading = false;
  }

  List<dynamic> filterdomain = [];
  bool isLoading = false;
  int userPage = 0;
  String taskQuery = "";
  String userQuery = "";
  Set<int> userIds = {};
  bool isSelectedpriority = false;
  int selectedFilter = -1;
  int selectedIndex = -1;
  String username = "";
  List<dynamic> selectedFilterItem = [];
  List<String> appliedFilterItem = [];

  /// "My Tasks" plays the role "All items" used to: selecting it clears the
  /// Open/Closed narrowing rather than adding scope of its own — every task
  /// this provider fetches already belongs to the signed-in user.
  List<dynamic> filter = [ "Open Tasks", "Closed Tasks"];

  /// Selected/applied personal-stage ids for the Stage filter section.
  ///
  /// Stage pills come from [PersonalStageProvider.personalStages] — a
  /// separate provider already fetching this user's `project.task.type`
  /// rows for the Add Task screen's stage picker — rather than duplicating
  /// that RPC here.
  List<int> selectedStageFilterIds = [];
  List<int> appliedStageFilterIds = [];

  /// Selected/applied `priority` values (e.g. `'0'`..`'3'`) for the Priority
  /// filter section.
  List<String> selectedPriorityFilterValues = [];
  List<String> appliedPriorityFilterValues = [];

  /// `null`, `'stage'`, or `'priority'` — single-select, unlike the filter
  /// lists above, since a list can only be grouped one way at a time.
  String? selectedGroupBy;
  String? appliedGroupBy;

  bool alltask = false;
  int get totalCount => _totalCount;
  int _totalCount = 0;
  static const int _pageSize = 40;
  int _currentPage = 0;
  int get pageSize => _pageSize;
  int get currentPage => _currentPage;
  int get startIndex => (_currentPage * _pageSize) + 1;

  bool allItem = false;
  int get endIndex {
    final end = (_currentPage + 1) * _pageSize;
    return end > _totalCount ? _totalCount : end;
  }

  bool get canGoPrevious => _currentPage > 0;
  bool get canGoNext => (_currentPage + 1) * _pageSize < _totalCount;

  int getOdooMajorVersion(String serverVersion) =>
      OdooVersion.majorOf(serverVersion);

  /// How many priority stars this server's `project.task` accepts.
  ///
  /// Took `int.parse`, which throws on the empty string — exactly what it
  /// was handed before the version had loaded, or after an account switch
  /// cleared it. Routed through [OdooVersion.majorOf] instead, which reads
  /// the `saas~17.4+e` form Odoo Online reports and returns 0 rather than
  /// throwing when there is nothing to read.
  int getPriorityLength(String serverVersion) =>
      priorityLengthFor(OdooVersion.majorOf(serverVersion));

  /// Zero for an unknown version: better to show no stars for a moment
  /// than to offer a field the server will reject.
  ///
  /// Derived from the selection Odoo actually defines — see
  /// [OdooVersion.priorityValues]. The table this replaced had 17 at zero
  /// stars, on the belief that 17 has no priority field; it has the same
  /// two-value one as 18.
  int priorityLengthFor(int major) => OdooVersion.priorityStars(major);

  Future<void> nextPage(BuildContext context, {String? searchQuery}) async {
    if (!canGoNext) return;
    _currentPage++;
    await fetchTasks();
  }

  Future<void> previousPage(BuildContext context, {String? searchQuery}) async {
    if (!canGoPrevious) return;
    _currentPage--;
    await fetchTasks();
  }

  /// Resets the task list and all associated filter/pagination states.
  void clearProvider() {
    todoList.clear();
    selectedIndex = -1;
    selectedFilterItem.clear();
    filterdomain.clear();
    appliedFilterItem.clear();
    selectedStageFilterIds.clear();
    appliedStageFilterIds.clear();
    selectedPriorityFilterValues.clear();
    appliedPriorityFilterValues.clear();
    selectedGroupBy = null;
    appliedGroupBy = null;
    _totalCount = 0;
    _currentPage = 0;
    taskQuery = "";
    isLoading = false;
    _hasCompletedLoad = false;
    // Or the next account renders with the previous server's task shape
    // until its own first fetch lands.
    _odooMajorVersion = 0;

    notifyListeners();
  }

  /// Discards whatever is staged in the sheet (tapped but not yet Applied),
  /// reverting to the last state that actually shaped the list.
  ///
  /// Without this, closing the sheet via its X button left `selected*`
  /// diverged from `applied*` — the next unrelated fetch (pagination,
  /// pull-to-refresh, search) silently picked up a filter the user never
  /// confirmed with Apply.
  void discardStagedFilters() {
    selectedFilterItem = List<dynamic>.from(appliedFilterItem);
    selectedStageFilterIds = List<int>.from(appliedStageFilterIds);
    selectedPriorityFilterValues = List<String>.from(
      appliedPriorityFilterValues,
    );
    selectedGroupBy = appliedGroupBy;
    notifyListeners();
  }

  /// Commits every `selected*` list into its `applied*` counterpart and
  /// refetches — the sheet's single "Apply" action, covering Status, Stage,
  /// Priority, and Group By together.
  Future<void> applyFiltersAndGroupBy() async {
    appliedFilterItem = List<String>.from(selectedFilterItem);
    appliedStageFilterIds = List<int>.from(selectedStageFilterIds);
    appliedPriorityFilterValues = List<String>.from(
      selectedPriorityFilterValues,
    );
    appliedGroupBy = selectedGroupBy;
    await fetchTasks();
  }

  /// The sheet's "Clear All" — resets every filter and the group-by choice,
  /// staged and applied alike, then refetches.
  Future<void> clearAllFiltersAndGroupBy() async {
    selectedFilterItem.clear();
    appliedFilterItem.clear();
    selectedStageFilterIds.clear();
    appliedStageFilterIds.clear();
    selectedPriorityFilterValues.clear();
    appliedPriorityFilterValues.clear();
    selectedGroupBy = null;
    appliedGroupBy = null;
    await fetchTasks();
    notifyListeners();
  }

  void removeSelectedFilter(int index) {
    selectedFilterItem.removeAt(index);
    notifyListeners();
  }

  void selectFilter(int index) {
    final value = filter[index];

    if (value == "My Tasks") {
      selectedFilterItem.clear();
      selectedFilterItem.add("My Tasks");
    } else {
      selectedFilterItem.remove("My Tasks");

      if (selectedFilterItem.contains(value)) {
        selectedFilterItem.remove(value);
      } else {
        selectedFilterItem.add(value);
      }

      if (selectedFilterItem.isEmpty) {
        selectedFilterItem.add("My Tasks");
      }
    }

    notifyListeners();
  }

  /// Toggles [stageId] in the Stage filter section (multi-select, additive —
  /// unlike Status, no exclusive "reset" entry).
  void toggleStageFilter(int stageId) {
    if (selectedStageFilterIds.contains(stageId)) {
      selectedStageFilterIds.remove(stageId);
    } else {
      selectedStageFilterIds.add(stageId);
    }
    notifyListeners();
  }

  /// Toggles [value] (a `priority` field value) in the Priority filter
  /// section.
  void togglePriorityFilter(String value) {
    if (selectedPriorityFilterValues.contains(value)) {
      selectedPriorityFilterValues.remove(value);
    } else {
      selectedPriorityFilterValues.add(value);
    }
    notifyListeners();
  }

  /// Sets the Group By tab's single choice: `null`, `'stage'`, or
  /// `'priority'`.
  void setGroupBy(String? value) {
    selectedGroupBy = value;
    notifyListeners();
  }

  /// Triggers a task search with the specified [query].
  Future<void> searchTask(String query) async {
    if (query.isEmpty) {
      await fetchTasks();
    }
    _currentPage = 0;
    taskQuery = query;
    await fetchTasks();
  }

  void priority(int index) {
    if (selectedIndex == index) {
      selectedIndex = index - 1;
    } else {
      selectedIndex = index;
    }

    notifyListeners();
  }

  /// Fetches the paginated and filtered list of tasks from Odoo.
  /// [silent] refreshes in place: the cards already on screen stay put and
  /// are replaced when the result lands, rather than every card turning into
  /// its shimmer. For refreshes that follow a change to a single item.
  Future<void> fetchTasks({bool silent = false}) async {
    if (!silent) {
      isLoading = true;
      notifyListeners();
    }
    // Removed a bare `Future.delayed(Duration(seconds: 2))` that was never
    // awaited: it stalled nothing and returned an ignored future, so all it
    // did was signal an intent to delay a screen that should be as fast as
    // the server allows.
    try {
      final session = await OdooSessionManager.getCurrentSession();
      final userId = session!.userId;
      final client = await OdooSessionManager.getClient();

      final serverversion = client!.sessionId!.serverVersion;
      final odooversion = OdooVersion.majorOf(serverversion);
      _setOdooVersion(odooversion);

      final offset = _currentPage * _pageSize;
      final List<dynamic> domain = [
        [
          'user_ids',
          'in',
          [userId],
        ],
        ['project_id', '=', false],
        ['parent_id', '=', false],
        ['display_in_project', '=', true],
      ];

      if (taskQuery.isNotEmpty) {
        domain.add(['name', 'ilike', taskQuery]);
      }

      // Reads `applied*`, not `selected*`: the sheet stages taps in
      // `selected*` and only `applyFiltersAndGroupBy()` copies them here, so
      // a fetch triggered any other way (pagination, pull-to-refresh,
      // search) reapplies the last thing the user actually confirmed with
      // Apply rather than whatever happens to be mid-tap in an open sheet.
      final bool closedSelected = appliedFilterItem.contains("Closed Tasks");
      final bool openSelected = appliedFilterItem.contains("Open Tasks");

      if (closedSelected && !openSelected) {
        domain.add(OdooVersion.closedTaskLeaf(odooversion));
      } else if (!closedSelected && openSelected) {
        domain.add(OdooVersion.openTaskLeaf(odooversion));
      }

      if (appliedStageFilterIds.isNotEmpty) {
        domain.add(['personal_stage_type_id', 'in', appliedStageFilterIds]);
      }
      if (appliedPriorityFilterValues.isNotEmpty) {
        domain.add(['priority', 'in', appliedPriorityFilterValues]);
      }

      final tasks = await OdooSessionManager.callKwWithCompany({
        'model': 'project.task',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': domain,
          'fields': [
            'id',
            'name',
            'date_deadline',
            'activity_ids',
            'tag_ids',
            'user_ids',
            'personal_stage_type_id',
            'priority',
            'description',
            // Named per version: `state` on 17+, `is_closed` before
            // that. Asking for the wrong one raises "Invalid field".
            OdooVersion.closedField(odooversion),
          ],

          'limit': _pageSize,
          'offset': offset,
        },
      });
      final totalTaskCount = await OdooSessionManager.callKwWithCompany({
        'model': 'project.task',
        'method': 'search_count',
        'args': [domain],
        'kwargs': {},
      });
      _totalCount = totalTaskCount;

      notifyListeners();
      final userResult = await OdooSessionManager.callKwWithCompany({
        'model': 'res.users',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'fields': ['id', 'name'],
        },
      });
      final Map<int, String> userMap = {
        for (var user in userResult) user['id']: user['name'],
      };
      final List<Map<String, dynamic>> finalTasks = [];
      for (var task in tasks) {
        final ids = List<int>.from(task['user_ids']);
        task['user_names'] = ids.map((id) => userMap[id] ?? "").toList();
        finalTasks.add(task);
      }
      todoList = finalTasks.map((e) => TaskModel.fromMap(e)).toList();

      isLoading = false;
      _hasCompletedLoad = true;
      notifyListeners();
    } catch (e) {
      isLoading = false;
      // Also set on failure, so an error shows the empty state rather than
      // an endless shimmer.
      _hasCompletedLoad = true;
      notifyListeners();
    }
  }

  /// Partitions [todoList] into named, ordered sections for the Group By
  /// tab. Empty when no grouping is applied.
  ///
  /// [personalStages] is `PersonalStageProvider.personalStages` — passed in
  /// rather than fetched here, since that provider already owns this user's
  /// stage list for the Add Task screen's stage picker. Takes the parameter
  /// only for the `'stage'` case; harmless to pass an empty list otherwise.
  ///
  /// Stage groups follow [personalStages]' own (sequence-ordered) order —
  /// Odoo creates a user's default stages in that same order, ending with
  /// the folded Done/Cancelled ones, so no separate fold-aware sort is
  /// needed. A task whose `personal_stage_type_id` isn't in [personalStages]
  /// (a stage since renamed or removed) falls into a trailing "Other"
  /// bucket rather than being silently dropped.
  Map<String, List<TaskModel>> buildGroupedTasks(
    List<PersonalStage> personalStages,
  ) {
    if (appliedGroupBy == null) return {};

    if (appliedGroupBy == 'stage') {
      final groups = <String, List<TaskModel>>{
        for (final stage in personalStages) stage.name: [],
      };
      final other = <TaskModel>[];
      for (final task in todoList) {
        final name = task.personalStageName;
        if (name != null && groups.containsKey(name)) {
          groups[name]!.add(task);
        } else {
          other.add(task);
        }
      }
      if (other.isNotEmpty) groups['Other'] = other;
      groups.removeWhere((_, tasks) => tasks.isEmpty);
      return groups;
    }

    if (appliedGroupBy == 'assignees') {
      // A multi-assignee task lands in every one of its assignees' groups,
      // the same way Odoo's own "Group By Assignees" fans a many2many out —
      // otherwise a task shared by two people would silently vanish from
      // one of their lists.
      final groups = <String, List<TaskModel>>{};
      for (final task in todoList) {
        final names = task.userNames.isNotEmpty
            ? task.userNames
            : const ['Unassigned'];
        for (final name in names) {
          groups.putIfAbsent(name, () => []).add(task);
        }
      }
      final keys = groups.keys.toList()
        ..sort((a, b) {
          if (a == 'Unassigned') return 1;
          if (b == 'Unassigned') return -1;
          return a.compareTo(b);
        });
      return {for (final key in keys) key: groups[key]!};
    }

    if (appliedGroupBy == 'deadline') {
      // Odoo's own list groups a date field by month, so a task's deadline
      // buckets the same way here rather than by its exact day.
      final groups = <String, List<TaskModel>>{};
      final monthOf = <String, DateTime?>{};
      for (final task in todoList) {
        final date = task.dateDeadline == null
            ? null
            : DateTime.tryParse(task.dateDeadline!);
        final key = date == null
            ? 'No Deadline'
            : DateFormat('MMMM yyyy').format(date);
        groups.putIfAbsent(key, () => []).add(task);
        monthOf.putIfAbsent(key, () => date);
      }
      final keys = groups.keys.toList()
        ..sort((a, b) {
          final dateA = monthOf[a];
          final dateB = monthOf[b];
          if (dateA == null && dateB == null) return 0;
          if (dateA == null) return 1;
          if (dateB == null) return -1;
          return dateA.compareTo(dateB);
        });
      return {for (final key in keys) key: groups[key]!};
    }

    // 'priority' — most urgent first, using this release's own label map so
    // a value never reads as the wrong release's word for it (a 19 server's
    // '1' is "Medium", a 17/18 server's '1' is "High").
    final labels = OdooVersion.priorityLabels(_odooMajorVersion);
    final groups = <String, List<TaskModel>>{};
    for (final value in OdooVersion.priorityValues(
      _odooMajorVersion,
    ).reversed) {
      final tasks = todoList
          .where((t) => (t.priority ?? '0') == value)
          .toList();
      if (tasks.isNotEmpty) groups[labels[value] ?? value] = tasks;
    }
    return groups;
  }

  /// Marks a task finished, or puts it back in progress.
  ///
  /// Writes whichever field this server keeps the answer in — `state` on 17
  /// and later, `is_closed` before that. On 18 and 19 `is_closed` is a
  /// computed field with no setter, so writing *that* would be rejected;
  /// `state` is the one to write on every version from 17 on, and
  /// `CLOSED_STATES` in Odoo's own source makes `1_done` the value for all
  /// three.
  ///
  /// The row is flipped locally first so the tap lands immediately, then
  /// the list and the dashboard are re-read. If the write fails the local
  /// flip is rolled back, so the list never keeps a state the server
  /// rejected.
  Future<bool> setTaskDone(int taskId, bool done) async {
    final index = todoList.indexWhere((task) => task.id == taskId);
    final previous = index == -1 ? null : todoList[index];

    if (previous != null) {
      todoList[index] = previous.copyWith(isDone: done);
      notifyListeners();
    }

    try {
      final major = _odooMajorVersion == 0
          ? OdooVersion.majorOf(
              (await OdooSessionManager.getCurrentSession())
                  ?.odooSession
                  .serverVersion,
            )
          : _odooMajorVersion;

      await OdooSessionManager.callKwWithCompany({
        'model': 'project.task',
        'method': 'write',
        'args': [
          [taskId],
          {
            OdooVersion.closedField(major): done
                ? OdooVersion.doneValue(major)
                : OdooVersion.reopenValue(major),
          },
        ],
        'kwargs': const {},
      });
      return true;
    } catch (_) {
      if (previous != null && index < todoList.length) {
        todoList[index] = previous;
        notifyListeners();
      }
      return false;
    }
  }

  /// Re-reads a single task straight from Odoo.
  ///
  /// The detail screen opens with whatever [TaskModel] was already in
  /// [todoList] — potentially several page-loads old, or edited by someone
  /// else in Odoo since. This fetches that one task fresh by id, using the
  /// same field list as [fetchTasks], so the detail/edit screens show the
  /// server's current data rather than a stale in-memory copy. Returns null
  /// (rather than throwing) if the task is gone or the request fails, so
  /// the caller can just keep showing what it already had.
  Future<TaskModel?> fetchTaskById(int id) async {
    try {
      final result = await OdooSessionManager.callKwWithCompany({
        'model': 'project.task',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['id', '=', id],
          ],
          'fields': [
            'id',
            'name',
            'date_deadline',
            'activity_ids',
            'tag_ids',
            'user_ids',
            'personal_stage_type_id',
            'priority',
            'description',
            OdooVersion.closedField(_odooMajorVersion),
          ],
          'limit': 1,
        },
      });
      final tasks = List<Map<String, dynamic>>.from(result);
      if (tasks.isEmpty) return null;

      final task = Map<String, dynamic>.from(tasks.first);
      final userIds = List<int>.from(task['user_ids'] ?? []);
      if (userIds.isNotEmpty) {
        final users = await OdooSessionManager.callKwWithCompany({
          'model': 'res.users',
          'method': 'search_read',
          'args': [],
          'kwargs': {
            'domain': [
              ['id', 'in', userIds],
            ],
            'fields': ['id', 'name'],
          },
        });
        final userMap = {for (var user in users) user['id']: user['name']};
        task['user_names'] = userIds.map((id) => userMap[id] ?? '').toList();
      } else {
        task['user_names'] = [];
      }

      return TaskModel.fromMap(task);
    } catch (e) {
      return null;
    }
  }
}
