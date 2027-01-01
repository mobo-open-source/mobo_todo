import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mobo_todo/core/services/odoo_session_manager.dart';
import 'package:mobo_todo/features/activity%20screen/model/activity_model.dart';
import 'package:mobo_todo/features/activity%20screen/provider/activity_views.dart';
import 'package:mobo_todo/features/activity%20screen/service/activity_service.dart';

/// Loads, creates and updates the activities of a single record.
class OldAcitivityProvider extends ChangeNotifier {
  bool _isLoading = false;
  bool _isCreating = false;
  bool _isUpdating = false;
  String? _error;

  ActivityService? _activityService;
  List<ActivityModel> _activities = [];
  List<ActivityModel> _allActivities = [];
  Map<String, int> _activitySummary = {};

  /// Cached activity counts, keyed by `<resModel>_<resId>`.
  final Map<String, Map<String, int>> _activityCountCache = {};
  bool get isLoading => _isLoading;
  bool get isCreating => _isCreating;
  bool get isUpdating => _isUpdating;
  String? get error => _error;
  List<ActivityModel> get activities => _activities;
  List<ActivityModel> get allActivities => _allActivities;
  Map<String, int> get activitySummary => _activitySummary;

  void clearProvider() {
    activities.clear();
    allActivities.clear();
  }

  /// Clears the last error.
  void clearError() {
    _error = null;
    notifyListeners();
  }

  void initActivityData(ActivityService service) {
    _activityService = service;
  }

  /// The cached activity count for a record, if any.
  Map<String, int>? getCachedActivityCount({
    required int resId,
    required String resModel,
  }) {
    final key = '${resModel}_$resId';
    return _activityCountCache[key];
  }

  /// Fetches the activities of a specific record.
  Future<void> fetchActivities({
    required int resId,
    required String resModel,
  }) async {
    try {
      _isLoading = true;
      _error = null;
      notifyListeners();
      _activities = await _activityService!.fetchActivities(
        resId: resId,
        resModel: resModel,
      );
      await _updateActivitySummary(resId: resId, resModel: resModel);

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = 'Failed to load activities: ${e.toString()}';
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> fetchAllActivities() async {
    notifyListeners();
    try {
      final session = await OdooSessionManager.getCurrentSession();
      final userId = session!.userId;

      final data = await Future.any([
        OdooSessionManager.safeCallRPC(
          '/web/session/get_session_info',
          'call',
          {},
        ),
        Future.delayed(const Duration(seconds: 15)).then(
          (_) => throw TimeoutException(
            'Request timed out',
            const Duration(seconds: 15),
          ),
        ),
      ]);

      final isAdmin = data['is_admin'];
      final activities = await OdooSessionManager.callKwWithCompany({
        'model': 'mail.activity',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['res_model', '=', 'project.task'],
            if (!isAdmin) ['user_id', '=', userId],
          ],
          'fields': [
            'summary',
            'note',
            'res_id',
            'res_name',
            'date_deadline',
            'user_id',
            'activity_type_id',
            'state',
          ],
        },
      });
      _allActivities.clear();

      final activityList = activities as List;
      final todoIds = await ActivityService.todoTaskIds(
        activityList.map<int>((e) => e['res_id'] as int),
      );
      _allActivities.addAll(
        activityList
            .where((e) => todoIds.contains(e['res_id']))
            .map((e) => ActivityModel.fromJson(e)),
      );

      notifyListeners();

      notifyListeners();
    } catch (e) {
      notifyListeners();
    }
  }

  /// Creates a new activity.
  Future<bool> createActivity({
    required int resId,
    required String resModel,
    required int activityTypeId,
    required String summary,
    required String note,
    required int userId,
    required String dateDeadline,
    required BuildContext context,
  }) async {
    try {
      _isCreating = true;
      _error = null;
      notifyListeners();
      await _activityService!.scheduleActivity(
        assignedUserId: userId,
        noteHtml: note,
        resId: resId,
        resModel: resModel,
        activityTypeId: activityTypeId,
        summary: summary,
        dateDeadline: dateDeadline,
      );

      await fetchActivities(resId: resId, resModel: resModel);
      _clearCacheForRecord(resId: resId, resModel: resModel);
      // ...and every other view of the same activity, or one scheduled
      // here never shows up in the Activity tab.
      await refreshActivityViews(context);

      // No Navigator.pop or snackbar here: the Add Activity form owns both.
      // This used to pop the top route itself, which stopped being the form
      // once a loading dialog sat above it, and the snackbars were hosted
      // by the Scaffold underneath the form, so they rendered out of sight.
      _isCreating = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = 'Failed to create activity: ${e.toString()}';
      _isCreating = false;
      notifyListeners();

      return false;
    }
  }

  /// Marks an activity as done.
  Future<bool> markActivityDone({
    required int activityId,
    required int resId,
    required String resModel,
    BuildContext? context,
  }) async {
    try {
      _isUpdating = true;
      _error = null;
      notifyListeners();
      await _activityService!.markActivityDone(activityId);
      notifyListeners();
      // Clear cache for this record before refreshing
      _clearCacheForRecord(resId: resId, resModel: resModel);

      await fetchActivities(resId: resId, resModel: resModel);
      // ...and every other view of the same activity, or the Activity tab
      // and the task list keep showing it as it was.
      await refreshActivityViews(context);

      _isUpdating = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = 'Failed to mark activity as done: ${e.toString()}';
      _isUpdating = false;
      notifyListeners();

      return false;
    }
  }
  /// Deletes an activity.
  Future<bool> deleteActivity({
    required int activityId,
    required int resId,
    required String resModel,
    BuildContext? context,
  }) async {
    try {
      _isUpdating = true;
      _error = null;
      notifyListeners();

      await _activityService!.deleteActivity(activityId);

      // Clear cache for this record before refreshing
      _clearCacheForRecord(resId: resId, resModel: resModel);

      // Not re-fetched: the dialog is about to close, and a re-fetch put its
      // "Loading activities..." spinner on screen for the last moments it was
      // visible. The dialog calls [forgetActivity] once it is gone.
      // ...and every other view of the same activity, or the Activity tab
      // and the task list keep showing it as it was. Not awaited, so the
      // dialog closes as soon as the delete itself is done; the call reads
      // its providers from [context] before its first await, while the dialog
      // is still mounted.
      unawaited(refreshActivityViews(context));

      _isUpdating = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = 'Failed to delete activity: ${e.toString()}';
      _isUpdating = false;
      notifyListeners();

      return false;
    }
  }

  /// Drops one activity from the loaded list without a request. Called after
  /// a delete, once the dialog showing the list has closed — doing it sooner
  /// would flash the empty state while the dialog fades out.
  void forgetActivity(int activityId) {
    _activities = _activities.where((a) => a.id != activityId).toList();
    notifyListeners();
  }

  /// The activity count for a record, served from cache when available.
  Future<Map<String, int>> getActivityCount({
    required int resId,
    required String resModel,
    bool forceRefresh = false,
  }) async {
    final key = '${resModel}_$resId';

    // Return cached data if available and not forcing refresh
    if (!forceRefresh && _activityCountCache.containsKey(key)) {
      return _activityCountCache[key]!;
    }

    try {
      final summary = await _activityService!.getActivitySummary(
        resId: resId,
        resModel: resModel,
      );

      _activityCountCache[key] = summary;

      return summary;
    } catch (e) {
      return {'total': 0, 'overdue': 0, 'today': 0, 'planned': 0};
    }
  }

  /// Refreshes the activity summary of the current activities.
  Future<void> _updateActivitySummary({
    required int resId,
    required String resModel,
  }) async {
    try {
      _activitySummary = await _activityService!.getActivitySummary(
        resId: resId,
        resModel: resModel,
      );

      final key = '${resModel}_$resId';
      _activityCountCache[key] = _activitySummary;
    } catch (e) {}
  }

  /// Bumped every time a cached activity count is dropped.
  ///
  /// The badge on each task card reads its count once, when it is first
  /// built, and otherwise only reloads when the user changes something
  /// through that badge's own overlay. An activity completed or cancelled
  /// from the Activity tab is invisible to it, so it keeps showing a count
  /// that is no longer true. Watching this counter gives it the signal it
  /// was missing — see `EnhancedActivityIcon`.
  int _countRevision = 0;
  int get countRevision => _countRevision;

  /// Drops the cached data of a specific record.
  void _clearCacheForRecord({required int resId, required String resModel}) {
    final key = '${resModel}_$resId';
    _activityCountCache.remove(key);
    _countRevision++;
    notifyListeners();
  }

  /// Drops every cached count, e.g. after an activity was changed somewhere
  /// that does not know which record it belonged to.
  ///
  /// The revision is bumped even when the cache is already empty. A badge
  /// holds its last count in its own state, not here, so "nothing cached"
  /// does not mean "nothing stale" — and a missed reload is the bug this
  /// exists to prevent, where an unnecessary one costs a cheap refetch.
  void clearAllCounts() {
    _activityCountCache.clear();
    _countRevision++;
    notifyListeners();
  }

  /// Drops all cached data.
  void clearCache() {
    _activityCountCache.clear();
    _countRevision++;
    notifyListeners();
  }

  /// Activity types, cached after the first fetch.
  List<Map<String, dynamic>>? _activityTypes;

  Future<List<Map<String, dynamic>>> getActivityTypes() async {
    if (_activityTypes != null) {
      return _activityTypes!;
    }

    try {
      _activityTypes = await _activityService!.getActivityTypes();
      return _activityTypes!;
    } catch (e) {
      return [];
    }
  }

  /// Users, cached after the first fetch.
  List<Map<String, dynamic>>? _users;

  Future<List<Map<String, dynamic>>> getUsers() async {
    if (_users != null) {
      return _users!;
    }

    try {
      _users = await _activityService!.getUsers();
      return _users!;
    } catch (e) {
      return [];
    }
  }

  /// Resets the provider to its initial state.
  void reset() {
    _activities = [];
    _activitySummary = {};
    _activityCountCache.clear();
    _activityTypes = null;
    _users = null;
    _isLoading = false;
    _isCreating = false;
    _isUpdating = false;
    _error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _activities.clear();
    _activitySummary.clear();
    _activityCountCache.clear();
    super.dispose();
  }
}
