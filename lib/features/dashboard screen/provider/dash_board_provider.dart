import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:mobo_todo/core/utils/odoo_binary.dart';
import 'package:mobo_todo/core/utils/odoo_version.dart';
import 'package:mobo_todo/core/services/odoo_session_manager.dart';
import 'package:mobo_todo/features/login/pages/server_setup_screen.dart';
import 'package:mobo_todo/features/dashboard%20screen/model/recent_task_model.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:provider/provider.dart';

/// Loads the task counts and the recent tasks of the dashboard.
class DashBoardProvider with ChangeNotifier {
  bool isLoading = false;

  /// Number of fetches currently in flight.
  ///
  /// The dashboard fires ten independent count queries at once, and each one
  /// used to drive [isLoading] on its own — so the flag flipped back to
  /// false the moment the *first* query returned, hiding the shimmer while
  /// nine others were still loading and leaving the tiles to pop in one by
  /// one. Reference-counting keeps [isLoading] true until the last one
  /// finishes.
  int _activeLoads = 0;

  /// Whether a load has ever run to completion for the current account.
  ///
  /// [isLoading] starts false, so on the very first frame the screen used to
  /// render the *data* branch — zeroed counts — before the post-frame
  /// callback had a chance to start the fetch. That is the flicker where a
  /// tab shows a value, then a shimmer, then the real value. Gate on
  /// [isBusy] instead: it reads busy from the first frame until real data
  /// has actually arrived.
  bool _hasCompletedLoad = false;

  /// True while there is nothing trustworthy to show yet — either a fetch is
  /// running, or none has finished since the last account change.
  ///
  /// Every widget that used to branch on [isLoading] should use this.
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

  /// Bumped every time the active account changes.
  ///
  /// The bottom navigation keeps each tab alive across switches so they
  /// don't refetch on every tap — which also means a tab would happily keep
  /// showing the previous account's rows. Keying the tab stack on this makes
  /// an account change the one event that does tear them all down and
  /// reload.
  int accountEpoch = 0;

  void _beginLoad() {
    _activeLoads++;
    if (_activeLoads == 1) {
      isLoading = true;
      notifyListeners();
    }
  }

  void _endLoad() {
    if (_activeLoads > 0) _activeLoads--;
    if (_activeLoads == 0) {
      isLoading = false;
      // Set even when the fetch failed: the screen must stop shimmering and
      // show whatever state it has, rather than spin forever on an error.
      _hasCompletedLoad = true;
      notifyListeners();
    }
  }

  /// Loads everything the dashboard shows, as one unit.
  ///
  /// Runs the queries concurrently but reports a single loading state, so a
  /// tab switch shows one shimmer that ends when the screen is actually
  /// ready — instead of ten overlapping ones.
  Future<void> loadDashboard(BuildContext context) async {
    _beginLoad();
    try {
      await Future.wait([
        fetchAllTaskCount(context),
        Future(() => fetchAllPendingTaskCount()),
        Future(() => fetchCompletedTaskCount()),
        Future(() => fetchPriorityCounts()),
        Future(() => fetchThisMonthTaskCount()),
        Future(() => fetchThisWeekTaskCount()),
        Future(() => fetchTodayTaskCount()),
        Future(() => getUser()),
      ]);
    } catch (_) {
      // Individual fetches already swallow their own failures; this only
      // guards against Future.wait surfacing one of them.
    } finally {
      _endLoad();
    }
  }

  int totalTaskCount = 0;
  int selectedScreen = 0;
  int pendingTaskCount = 0;
  int CompletedTaskCount = 0;
  int lowPriorityTaskCount = 0;
  int mediumPriorityTaskCount = 0;
  int highPriorityTaskCount = 0;
  int urgentPriorityTaskcount = 0;
  int monthTaskCount = 0;
  int weekTaskCount = 0;
  int todayTaskCount = 0;
  String greetings = "";

  String username = "";
  Uint8List? userImage;

  List<RecentTaskModel> recentTasks = [];

  /// Resets all dashboard metrics and cached user profile data.
  void clearProvider() {
    userImage = null;
    username = "";
    mediumPriorityTaskCount = 0;
    CompletedTaskCount = 0;
    pendingTaskCount = 0;
    totalTaskCount = 0;
    highPriorityTaskCount = 0;
    lowPriorityTaskCount = 0;
    urgentPriorityTaskcount = 0;
    monthTaskCount = 0;
    weekTaskCount = 0;
    todayTaskCount = 0;
    recentTasks = [];
    greetings = "";
    // Back to the Dashboard tab: the tab the user was on belonged to the
    // previous account, and its screen would otherwise render that
    // account's leftovers until its own fetch returned.
    selectedScreen = 0;
    // Any fetch still in flight belongs to the old account; dropping the
    // count stops a late _endLoad() from clearing a loading state that the
    // new account's load has since set.
    _activeLoads = 0;
    isLoading = false;
    // Back to "never loaded" so the next account shows a shimmer rather
    // than the zeros this reset just wrote.
    _hasCompletedLoad = false;
    accountEpoch++;
    notifyListeners();
  }

  Future<void> getUser() async {
    _beginLoad();
    try {
      final session = await OdooSessionManager.getCurrentSession();
      if (session == null) return;

      final hour = DateTime.now().hour;
      if (hour >= 0 && hour < 12) {
        greetings = "Good Morning";
      } else if (hour >= 12 && hour < 16) {
        greetings = "Good Afternoon";
      } else {
        greetings = "Good Evening";
      }

      // The session's own userName is only a fallback. It is empty whenever
      // the session was rebuilt from a stored session id — Odoo's
      // `session_info` response has no `name` on some releases — which left
      // the greeting reading "Good Evening" with nothing after it.
      username = _firstNonEmpty([
        session.odooSession.userName,
        session.odooSession.userLogin,
      ]);

      final response = await OdooSessionManager.callKwWithCompany({
        'model': 'res.users',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['id', '=', session.userId],
          ],
          'fields': ['name', 'image_1920'],
          'limit': 1,
        },
      });

      if (response != null && response.isNotEmpty) {
        final userData = response[0];

        // `name` was already being requested here and then ignored; it is
        // the authoritative display name, so it wins over the session's.
        final fetchedName = userData['name'];
        if (fetchedName is String && fetchedName.trim().isNotEmpty) {
          username = fetchedName.trim();
        }

        // Odoo 20 returns a {filename, content, size} map here rather than a
        // base64 string — see [odooImageToBytes].
        userImage = odooImageToBytes(userData['image_1920']);
      }
    } catch (_) {
      // Leaves whatever was resolved before the failure — a greeting with a
      // name from the session beats one with no name at all.
    } finally {
      // In a finally block because the `session == null` path returns early;
      // without it that path would leak the load count and pin the shimmer.
      _endLoad();
    }
  }

  /// The first entry that is a non-blank string, or an empty string.
  String _firstNonEmpty(List<String?> candidates) {
    for (final candidate in candidates) {
      if (candidate != null && candidate.trim().isNotEmpty) {
        return candidate.trim();
      }
    }
    return '';
  }

  void screens(int newIndex) {
    selectedScreen = newIndex;
    notifyListeners();
  }

  /// Fetches counts for various task categories (e.g., My Tasks, High Priority) from Odoo.
  Future<void> fetchAllTaskCount(BuildContext context) async {
    _beginLoad();
    // Removed a hard-coded `await Future.delayed(Duration(seconds: 2))`:
    // it held the dashboard on its shimmer for two seconds on every single
    // load, on top of however long the query actually took.
    try {
      final session = await OdooSessionManager.getCurrentSession();
      if (session == null) return;

      final response = await OdooSessionManager.callKwWithCompany({
        'model': 'project.task',
        'method': 'search_count',
        'args': [
          [
            [
              'user_ids',
              'in',
              [session.userId],
            ],
            ['project_id', '=', false],
            ['parent_id', '=', false],
            ['display_in_project', '=', true],
          ],
        ],
        'kwargs': {},
      });
      totalTaskCount = response;
    } on OdooException catch (_) {
      // Left as-is: the module/access gate in TodoAccessService is what
      // reports an unusable server, so a failure here only means this one
      // count is unavailable.
    } finally {
      // In a finally block because the `session == null` path above returns
      // early — without this it skipped _endLoad(), leaving the reference
      // count permanently above zero and the dashboard stuck on its shimmer.
      _endLoad();
    }
  }

  fetchAllPendingTaskCount() async {
    _beginLoad();
    notifyListeners();

    try {
      final session = await OdooSessionManager.getCurrentSession();
      final client = await OdooSessionManager.getClient();

      final userId = session!.userId;
      final serverVersion = client!.sessionId!.serverVersion;

      final List domain = [
        [
          'user_ids',
          'in',
          [userId],
        ],
        ['project_id', '=', false],
        ['parent_id', '=', false],
        ['display_in_project', '=', true],
      ];

      domain.add(OdooVersion.openTaskLeaf(OdooVersion.majorOf(serverVersion)));

      final pendingCount = await OdooSessionManager.callKwWithCompany({
        'model': 'project.task',
        'method': 'search_count',
        'args': [domain],
        'kwargs': {},
      });

      pendingTaskCount = pendingCount;
      _endLoad();
      notifyListeners();
    } catch (e) {
      _endLoad();
      notifyListeners();
    }
  }

  fetchCompletedTaskCount() async {
    _beginLoad();
    notifyListeners();

    try {
      final session = await OdooSessionManager.getCurrentSession();
      final client = await OdooSessionManager.getClient();

      final userId = session!.userId;
      final serverVersion = client!.sessionId!.serverVersion;

      final List domain = [
        [
          'user_ids',
          'in',
          [userId],
        ],
        ['project_id', '=', false],
        ['parent_id', '=', false],
        ['display_in_project', '=', true],
      ];

      domain.add(
        OdooVersion.closedTaskLeaf(OdooVersion.majorOf(serverVersion)),
      );
      final completedCount = await OdooSessionManager.callKwWithCompany({
        'model': 'project.task',
        'method': 'search_count',
        'args': [domain],
        'kwargs': {},
      });
      CompletedTaskCount = completedCount;
      _endLoad();
      notifyListeners();
    } catch (e) {
      _endLoad();
      notifyListeners();
    }
  }

  /// Counts the tasks sitting at one `project.task.priority` value.
  ///
  /// The three copies this replaces differed only in the value they
  /// filtered on and the field they assigned, and none of them covered
  /// Odoo 19's fourth level ("Urgent") — its counter was declared and never
  /// filled.
  Future<int> _fetchPriorityCount(String priority) async {
    try {
      final session = await OdooSessionManager.getCurrentSession();
      final userId = session!.userId;

      final count = await OdooSessionManager.callKwWithCompany({
        'model': 'project.task',
        'method': 'search_count',
        'args': [
          [
            [
              'user_ids',
              'in',
              [userId],
            ],
            ['project_id', '=', false],
            ['parent_id', '=', false],
            ['display_in_project', '=', true],
            ['priority', '=', priority],
          ],
        ],
        'kwargs': {},
      });
      return count is int ? count : 0;
    } catch (_) {
      return 0;
    }
  }

  /// Reads every priority level this server actually defines.
  ///
  /// Levels it does not define are left at zero rather than queried: a
  /// two-value server has no '2' or '3' to count, and asking is a request
  /// that can only ever come back empty.
  Future<void> fetchPriorityCounts() async {
    _beginLoad();
    notifyListeners();
    try {
      final values = OdooVersion.priorityValues(
        OdooVersion.majorOf(
          (await OdooSessionManager.getCurrentSession())
              ?.odooSession
              .serverVersion,
        ),
      );

      Future<int> countOf(String value) async =>
          values.contains(value) ? await _fetchPriorityCount(value) : 0;

      final counts = await Future.wait([
        countOf('0'),
        countOf('1'),
        countOf('2'),
        countOf('3'),
      ]);

      lowPriorityTaskCount = counts[0];
      mediumPriorityTaskCount = counts[1];
      highPriorityTaskCount = counts[2];
      urgentPriorityTaskcount = counts[3];
    } finally {
      _endLoad();
      notifyListeners();
    }
  }

  fetchThisMonthTaskCount() async {
    _beginLoad();
    notifyListeners();
    try {
      final session = await OdooSessionManager.getCurrentSession();
      final userId = session!.userId;

      final (startOfMonth, endOfMonth) = monthRange(DateTime.now());

      final monthCount = await OdooSessionManager.callKwWithCompany({
        'model': 'project.task',
        'method': 'search_count',
        'args': [
          [
            [
              'user_ids',
              'in',
              [userId],
            ],
            ['project_id', '=', false],
            ['parent_id', '=', false],
            ['display_in_project', '=', true],
            ['create_date', '>=', odooDateTime(startOfMonth)],
            // Half-open, like the week range: the previous `<=` against
            // midnight-on-the-last-day dropped that whole day's tasks.
            ['create_date', '<', odooDateTime(endOfMonth)],
          ],
        ],
        'kwargs': {},
      });

      monthTaskCount = monthCount;

      _endLoad();
      notifyListeners();
    } catch (e) {}
  }

  /// Formats [dt] the way Odoo expects a datetime in a domain: converted to
  /// UTC, `yyyy-MM-dd HH:mm:ss`, space-separated.
  ///
  /// Odoo stores `create_date` in UTC. Passing a local time compares against
  /// the wrong instant — by however many hours the device is offset — so
  /// records near a day or month boundary fall on the wrong side of it.
  /// `toIso8601String()` is wrong twice over: it keeps local time *and*
  /// emits a `T` separator with an offset suffix that Odoo does not parse.
  String odooDateTime(DateTime dt) {
    final utc = dt.toUtc();
    return "${utc.year.toString().padLeft(4, '0')}-"
        "${utc.month.toString().padLeft(2, '0')}-"
        "${utc.day.toString().padLeft(2, '0')} "
        "${utc.hour.toString().padLeft(2, '0')}:"
        "${utc.minute.toString().padLeft(2, '0')}:"
        "${utc.second.toString().padLeft(2, '0')}";
  }

  /// Half-open `[start, end)` local bounds of the day containing [now].
  static (DateTime, DateTime) dayRange(DateTime now) {
    final start = DateTime(now.year, now.month, now.day);
    return (start, start.add(const Duration(days: 1)));
  }

  /// Half-open `[start, end)` local bounds of the Monday-start week
  /// containing [now].
  static (DateTime, DateTime) weekRange(DateTime now) {
    final start = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
    return (start, start.add(const Duration(days: 7)));
  }

  /// Half-open `[start, end)` local bounds of the month containing [now].
  ///
  /// The end is midnight on the *first of the next month*. It used to be
  /// `DateTime(year, month + 1, 0)` — midnight on the last day of this month
  /// — paired with `<=`, which silently excluded every task created during
  /// that final day.
  static (DateTime, DateTime) monthRange(DateTime now) {
    return (DateTime(now.year, now.month), DateTime(now.year, now.month + 1));
  }

  fetchThisWeekTaskCount() async {
    _beginLoad();
    notifyListeners();
    try {
      final session = await OdooSessionManager.getCurrentSession();
      final userId = session!.userId;
      final (startOfWeek, endOfWeek) = weekRange(DateTime.now());
      final weekCount = await OdooSessionManager.callKwWithCompany({
        'model': 'project.task',
        'method': 'search_count',
        'args': [
          [
            [
              'user_ids',
              'in',
              [userId],
            ],
            ['project_id', '=', false],
            ['parent_id', '=', false],
            ['display_in_project', '=', true],
            ['create_date', '>=', odooDateTime(startOfWeek)],
            ['create_date', '<', odooDateTime(endOfWeek)],
          ],
        ],
        'kwargs': {},
      });
      weekTaskCount = weekCount;

      _endLoad();
      notifyListeners();
    } catch (e) {}
  }

  fetchTodayTaskCount() async {
    _beginLoad();
    notifyListeners();

    try {
      final session = await OdooSessionManager.getCurrentSession();
      final userId = session!.userId;
      final (startOfDay, endOfDay) = dayRange(DateTime.now());
      final todayCount = await OdooSessionManager.callKwWithCompany({
        'model': 'project.task',
        'method': 'search_count',
        'args': [
          [
            [
              'user_ids',
              'in',
              [userId],
            ],
            ['project_id', '=', false],
            ['parent_id', '=', false],
            ['display_in_project', '=', true],
            ['create_date', '>=', odooDateTime(startOfDay)],
            ['create_date', '<', odooDateTime(endOfDay)],
          ],
        ],
        'kwargs': {},
      });

      todayTaskCount = todayCount;

      _endLoad();
      notifyListeners();
    } catch (e) {}
  }
}
