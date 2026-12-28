import 'package:flutter/material.dart';
import 'package:mobo_todo/core/utils/odoo_version.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_todo/core/routing/page_transition.dart';
import 'package:mobo_todo/features/company/providers/company_provider.dart';
import 'package:mobo_todo/features/company/widgets/company_selector_widget.dart';
import 'package:mobo_todo/features/profile/pages/profile_screen.dart';
import 'package:mobo_todo/features/profile/providers/profile_provider.dart';
import 'package:mobo_todo/shared/widgets/snackbars/custom_snackbar.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/core/widget/shimmer_widgets/greeting_shimmer.dart';
import 'package:mobo_todo/features/activity%20screen/provider/activity_provider.dart';
import 'package:mobo_todo/features/activity%20screen/provider/old_acitivity_provider.dart';
import 'package:mobo_todo/features/activity%20screen/service/activity_service.dart';
import 'package:mobo_todo/features/addTask%20screen/provider/tag_provider.dart';
import 'package:mobo_todo/features/dashboard%20screen/provider/dash_board_provider.dart';
import 'package:mobo_todo/features/addTask%20screen/provider/add_task_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:mobo_todo/features/addTask%20screen/screens/add_task_screen.dart';
import 'package:mobo_todo/core/utils/color_constants.dart';
import 'package:mobo_todo/core/widget/task_count_widget.dart';
import 'package:mobo_todo/core/widget/task_overview_widget.dart';
import 'package:mobo_todo/shared/services/review_service.dart';
import 'package:mobo_todo/shared/widgets/errors/offline_gate.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';

/// Home tab: the task counts, overview and recent tasks.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  /// Bumped when the avatar swaps between loading, photo and placeholder,
  /// so a quick photo → loading → photo swap (a session ending resets the
  /// profile) never gives the fading-out and incoming avatar the same key
  /// ("Duplicate keys found" in the AnimatedSwitcher).
  int _avatarSwaps = 0;
  String? _avatarShape;

  @override
  void initState() {
    super.initState();
    // Marked busy before the first build, so the very first frame of this
    // tab is its loading state rather than whatever the previous fetch left
    // in the shared provider.
    context.read<DashBoardProvider>().markBusy();
    context.read<TaskProvider>().markBusy();

    WidgetsBinding.instance.addPostFrameCallback((timeStamp) async {
      if (!mounted) return;

      // One orchestrated load rather than ten loose calls, so the screen
      // reports a single loading state that ends when it is actually ready.
      // Awaited so the rating prompt below can't land mid-shimmer.
      await context.read<DashBoardProvider>().loadDashboard(context);

      if (!mounted) return;
      context.read<TaskProvider>().fetchTasks();
      context.read<ActivityProvider>().fetchActivities();
      context.read<ProfileProvider>().fetchUserProfile();
      context.read<AddTaskProvider>().fethcUsers();
      Provider.of<OldAcitivityProvider>(
        context,
        listen: false,
      ).initActivityData(ActivityService());

      await ReviewService().trackAppOpen();
      if (mounted) {
        ReviewService().checkAndShowRating(context);
      }
    });
  }

  /// Reloads everything the screen shows, for when the connection comes back
  /// after the offline view replaced it.
  Future<void> _reload() async {
    await Future.wait([
      context.read<DashBoardProvider>().loadDashboard(context),
      context.read<TaskProvider>().fetchTasks(),
      context.read<ActivityProvider>().fetchActivities(),
      context.read<AddTaskProvider>().fethcUsers(),
    ]);
  }

  List<Widget> _buildProfileActions(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return [
      Container(
        margin: const EdgeInsets.only(right: 7),
        child: Consumer<ProfileProvider>(
          builder: (context, profileProvider, child) {
            final userAvatar = profileProvider.userAvatar;
            final isLoading = profileProvider.isLoading && userAvatar == null;
            final avatarShape = '$isLoading/${userAvatar != null}';
            if (_avatarShape != null && _avatarShape != avatarShape) {
              _avatarSwaps++;
            }
            _avatarShape = avatarShape;
            return IconButton(
              icon: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: isLoading
                    ? SizedBox(
                        key: ValueKey('avatar_loading_$_avatarSwaps'),
                        width: 32,
                        height: 32,
                        child: Shimmer.fromColors(
                          baseColor: isDark
                              ? Colors.grey[700]!
                              : Colors.grey[300]!,
                          highlightColor: isDark
                              ? Colors.grey[600]!
                              : Colors.grey[200]!,
                          child: Container(
                            decoration: BoxDecoration(
                              color: isDark ? Colors.grey[800] : Colors.white,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      )
                    : (userAvatar != null
                          ? CircleAvatar(
                              key: ValueKey('avatar_with_image_$_avatarSwaps'),
                              radius: 16,
                              backgroundColor: isDark
                                  ? Colors.grey[800]
                                  : Colors.grey[300],
                              backgroundImage: MemoryImage(userAvatar),
                            )
                          : CircleAvatar(
                              key: ValueKey('avatar_placeholder_$_avatarSwaps'),
                              radius: 16,
                              backgroundColor: isDark
                                  ? Colors.grey[800]
                                  : Colors.grey[300],
                              child: HugeIcon(
                                icon: HugeIcons.strokeRoundedUserCircle,
                                color: isDark ? Colors.white70 : Colors.black54,
                                size: 18,
                              ),
                            )),
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  dynamicRoute(context, const ProfileScreen()),
                ).then((_) {
                  // Refresh profile data after returning from profile screen
                  if (mounted) {
                    context.read<ProfileProvider>().fetchUserProfile(
                      forceRefresh: true,
                    );
                  }
                });
              },
            );
          },
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    final homeProvider = Provider.of<DashBoardProvider>(context);
    final taskProvider = Provider.of<TaskProvider>(context);
    final addTaskProvider = Provider.of<AddTaskProvider>(context);
    final mediaQuery = MediaQuery.of(context);
    final screenHeight = mediaQuery.size.height;
    final screenWidth = mediaQuery.size.width;
    return Scaffold(
      // Explicit hero tag. The bottom navigation keeps every visited tab
      // mounted at once (see BottomNavig), so the Dashboard and Task FABs
      // are alive in the same subtree — and two FloatingActionButtons both
      // carrying Flutter's `<default FloatingActionButton tag>` throw
      // "multiple heroes that share the same tag" on the next route
      // transition.
      floatingActionButton: FloatingActionButton(
        heroTag: 'dashboard_add_task_fab',
        child: HugeIcon(
          icon: HugeIcons.strokeRoundedPlusSign,
          color: AppTheme.secondaryColor,
        ),
        backgroundColor: ColorConstants.primaryRed,
        onPressed: () {
          context.read<TagProvider>().selectedTagItems.clear();
          context.read<TaskProvider>().selectedIndex == -1;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => AddTaskScreen(isEdit: false),
            ),
          );
        },
      ),
      backgroundColor: isDarkTheme
          ? ColorConstants.grey900
          : ColorConstants.backgroundWhite,
      appBar: AppBar(
        backgroundColor: isDarkTheme
            ? ColorConstants.grey900
            : ColorConstants.backgroundWhite,
        // 15 on both sides, the same inset the body uses, so the title and
        // avatar sit on the same edges as the cards below.
        titleSpacing: 15,
        actions: _buildProfileActions(context),
        title: Text(
          "Dashboard",
          style: AppTheme.pageTitleStyle(context),
        ),
      ),
      body: OfflineGate(
        onReconnect: _reload,
        child: RefreshIndicator(
          backgroundColor: isDarkTheme
              ? ColorConstants.mainBlack
              : ColorConstants.mainWhite,
          color: ColorConstants.primaryRed,
          // The same single call the screen loads with, rather than a second
          // hand-written list of the individual fetches — that copy had
          // already drifted, and none of its calls were awaited, so the
          // spinner ended while every one of them was still in flight.
          onRefresh: () async {
            await Future.wait([
              context.read<DashBoardProvider>().loadDashboard(context),
              context.read<AddTaskProvider>().fethcUsers(),
            ]);
          },
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Consumer<DashBoardProvider>(
                builder: (context, provider, child) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    homeProvider.isBusy
                        ? GreetingHeaderShimmer()
                        // Greeting card matches the Field Service dashboard: radius 10
                        // on the brand colour, 15x28 inner padding, 16/w600 greeting
                        // over a 14/w400 subtitle that swaps to an offline
                        // notice, and a 56x56 avatar inside a 2px white ring.
                        : Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 15,
                              vertical: 28,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context).primaryColor,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        // Joined rather than interpolated with
                                        // a literal double space: while the
                                        // name is still loading that left a
                                        // trailing gap after the greeting.
                                        [
                                          provider.greetings,
                                          // The profile is what an edit updates,
                                          // and the dashboard only re-reads its
                                          // own copy on a full reload, so prefer
                                          // the profile once it is loaded.
                                          context.select<
                                                ProfileProvider,
                                                String?
                                              >((p) => p.userDisplayName) ??
                                              provider.username,
                                        ].where((p) => p.isNotEmpty).join(' '),
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 0),
                                      // §17 describes an offline notice here,
                                      // but this app has no offline store —
                                      // there is no "last synced data" to fall
                                      // back to, so claiming any would be
                                      // untrue. The banner was also driven by
                                      // ConnectivityService's own reachability
                                      // probe, which reports unreachable even
                                      // while the app's RPCs are succeeding,
                                      // and was read once at build time so it
                                      // never updated either way. Restoring it
                                      // needs a signal that is both accurate
                                      // and reactive.
                                      Text(
                                        "Manage Your Task Operation Efficiently",
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w400,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Container(
                                  width: 56,
                                  height: 56,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.3),
                                      width: 2,
                                    ),
                                  ),
                                  child: Consumer<ProfileProvider>(
                                    builder: (context, profile, _) {
                                      // Once the profile is loaded it is the
                                      // truth — including "no photo", which
                                      // the dashboard's own copy would keep
                                      // showing after the photo is removed.
                                      final image = profile.hasLoadedProfile
                                          ? profile.userAvatar
                                          : provider.userImage;
                                      return CircleAvatar(
                                        radius: 26,
                                        backgroundColor: Colors.transparent,
                                        backgroundImage: image != null
                                            ? MemoryImage(image)
                                            : null,
                                        child: image == null
                                            ? const HugeIcon(
                                                icon:
                                                    HugeIcons.strokeRoundedUser,
                                                size: 28,
                                                color: Colors.white,
                                              )
                                            : null,
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),
                    SizedBox(height: 18),
                    Text(
                      "Task Count",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: isDarkTheme
                            ? ColorConstants.mainWhite
                            : ColorConstants.mainBlack,
                      ),
                    ),
                    SizedBox(height: 16),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Padding(
                        // Asymmetric: the card shadow is thrown downwards
                        // (offset 0,6), so it needs more room under the tiles
                        // than over them or this scroll view's own clip shaves
                        // the bottom of it off.
                        padding: EdgeInsets.only(top: 6, bottom: 16),
                        child: Row(
                          children: [
                            TaskCountWidget(
                              screenWidth: screenWidth,
                              title: "All Tasks",
                              Count: provider.totalTaskCount,
                              subtittle: "Total Task",
                              dividerColor: StatusColors.statusGreen,
                            ),
                            SizedBox(width: 15),
                            TaskCountWidget(
                              screenWidth: screenWidth,
                              title: "Pending Task",
                              Count: provider.pendingTaskCount,
                              subtittle: "Total Pending Task",
                              dividerColor: StatusColors.statusBlue,
                            ),
                            SizedBox(width: 15),
                            TaskCountWidget(
                              screenWidth: screenWidth,
                              title: "Completed Task",
                              Count: provider.CompletedTaskCount,
                              subtittle: "Total completed Task",
                              dividerColor: Colors.green,
                            ),
                            SizedBox(width: 15),
                            // One tile per priority level this server
                            // defines, and none at all while the version is
                            // still unknown. Gated on `== "19"` / `== "18"`
                            // before, which left a 17 server — whose
                            // `project.task.priority` is the same two-value
                            // selection as 18's — with no priority tile at
                            // all, and never showed 19's fourth level.
                            ..._priorityTiles(
                              screenWidth: screenWidth,
                              provider: provider,
                              levels: OdooVersion.priorityValues(
                                taskProvider.odooMajorVersion,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    SizedBox(height: 2),
                    Text(
                      "Task Overview",
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: isDarkTheme
                            ? ColorConstants.mainWhite
                            : ColorConstants.mainBlack,
                      ),
                    ),
                    SizedBox(height: 16),
                    // Clip.none because a GridView clips to its viewport, and
                    // the viewport here is exactly as tall as the cards
                    // (shrinkWrap) — the card shadow hangs 6px below each card,
                    // so the default hard edge sliced it off and left the row
                    // looking like it was cut out rather than raised.
                    GridView(
                      physics: NeverScrollableScrollPhysics(),
                      shrinkWrap: true,
                      clipBehavior: Clip.none,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        crossAxisCount: 2,
                        mainAxisExtent: 140,
                      ),
                      children: [
                        TaskOverviewWidget(
                          title: "Today",
                          count: provider.todayTaskCount.toString(),
                          icon: HugeIcons.strokeRoundedTaskDaily01,
                          iconColor: Colors.blue,
                          iconbackgroundColor: Colors.blue.shade50,
                          subtitle: "Manage Task This day",
                        ),
                        TaskOverviewWidget(
                          title: "This Week",
                          count: provider.weekTaskCount.toString(),
                          icon: HugeIcons.strokeRoundedCalendar03,
                          iconColor: Colors.orange,
                          iconbackgroundColor: Colors.orange.shade50,
                          subtitle: "Monitor This Week Task",
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TaskOverviewWidget(
                      title: "This Month",
                      count: provider.monthTaskCount.toString(),
                      icon: HugeIcons.strokeRoundedBook01,
                      iconColor: Colors.green,
                      iconbackgroundColor: Colors.green.shade50,
                      subtitle: "Track This Month Task",
                    ),
                    // Clear of the floating add button.
                    const SizedBox(height: 72),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// A count tile for each priority level [levels] contains, in the order
  /// Odoo lists them, most urgent first.
  ///
  /// The labels are Odoo's own, which differ by release: a two-value server
  /// calls '1' "High", a four-value one calls it "Medium" and keeps "High"
  /// for '2'. Reading '1' as "High" on 19 — or as "Medium" on 17/18 —
  /// would name the same tasks differently from the server they came from.
  List<Widget> _priorityTiles({
    required double screenWidth,
    required DashBoardProvider provider,
    required List<String> levels,
  }) {
    if (levels.isEmpty) return const [];

    final isFourLevel = levels.length > 2;
    final counts = <String, int>{
      '0': provider.lowPriorityTaskCount,
      '1': provider.mediumPriorityTaskCount,
      '2': provider.highPriorityTaskCount,
      '3': provider.urgentPriorityTaskcount,
    };
    final labels = isFourLevel
        ? const {'3': 'Urgent', '2': 'High', '1': 'Medium', '0': 'Low'}
        : const {'1': 'High', '0': 'Low'};
    final colours = <String, Color>{
      '3': StatusColors.statusRed,
      '2': Colors.red.shade300,
      '1': isFourLevel ? StatusColors.statusOrange : StatusColors.statusRed,
      '0': Colors.lightGreen,
    };

    // Most urgent first, and "Low" left out: it is every task that has not
    // been prioritised, which the "All Tasks" tile already covers.
    final shown = levels.reversed.where((value) => value != '0');

    final tiles = <Widget>[];
    for (final value in shown) {
      tiles.add(
        TaskCountWidget(
          screenWidth: screenWidth,
          title: '${labels[value]} Priority Task',
          Count: counts[value] ?? 0,
          subtittle: 'Total ${labels[value]} Priority Task',
          dividerColor: colours[value]!,
        ),
      );
      tiles.add(const SizedBox(width: 15));
    }
    if (tiles.isNotEmpty) tiles.removeLast();
    return tiles;
  }
}
