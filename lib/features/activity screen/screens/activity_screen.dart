import 'package:flutter/material.dart';
import 'package:mobo_todo/core/theme/app_surfaces.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:lottie/lottie.dart';
import 'package:mobo_todo/core/routing/page_transition.dart';
import 'package:mobo_todo/features/profile/pages/profile_screen.dart';
import 'package:mobo_todo/features/profile/providers/profile_provider.dart';
import 'package:mobo_todo/core/widget/activity_widget.dart';
import 'package:mobo_todo/features/activity%20screen/provider/activity_provider.dart';
import 'package:mobo_todo/core/utils/color_constants.dart';
import 'package:mobo_todo/shared/widgets/errors/offline_gate.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';

/// Activities tab: every activity of the user's to-dos.
class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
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
    context.read<ActivityProvider>().markBusy();

    WidgetsBinding.instance.addPostFrameCallback((timeStamp) async {
      if (!mounted) return;
      context.read<ActivityProvider>().fetchActivities();
      context.read<ActivityProvider>().fecthActivityType();
      context.read<ActivityProvider>().fethcActivityUsers();
    });
  }

  /// The three loads the screen makes, shared by pull-to-refresh and the
  /// reload that follows the connection coming back.
  Future<void> _reload() {
    final provider = context.read<ActivityProvider>();
    return Future.wait([
      provider.fetchActivities(),
      provider.fecthActivityType(),
      provider.fethcActivityUsers(),
    ]);
  }

  List<Widget> _buildProfileActions(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return [
      Container(
        margin: const EdgeInsets.only(right: 8),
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
    final mediaQuery = MediaQuery.of(context);
    final screenHeight = mediaQuery.size.height;
    final screenWidth = mediaQuery.size.width;
    return Scaffold(
      backgroundColor: isDarkTheme
          ? ColorConstants.grey900
          : ColorConstants.backgroundWhite,
      appBar: AppBar(
        backgroundColor: isDarkTheme
            ? ColorConstants.grey900
            : ColorConstants.backgroundWhite,
        actions: _buildProfileActions(context),
        title: Text(
          "Activities",
          style: AppTheme.pageTitleStyle(context),
        ),
      ),
      body: OfflineGate(
        onReconnect: _reload,
        child: RefreshIndicator(
          backgroundColor: isDarkTheme
              ? ColorConstants.Grey800
              : ColorConstants.mainWhite,
          color: ColorConstants.primaryRed,
          onRefresh: _reload,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: SingleChildScrollView(
              // A SingleChildScrollView with no scrollable overflow (an empty
              // state, or just a few activities) otherwise reports nothing to
              // drag, so RefreshIndicator's pull gesture never engages — this
              // tab previously had no pull-to-refresh at all, and a plain
              // SingleChildScrollView would have the same short-list problem
              // the task list had.
              physics: const AlwaysScrollableScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: screenHeight * 0.010),
                  Consumer<ActivityProvider>(
                    builder: (context, provider, child) {
                      if (provider.isloding) {
                        return Column(
                          children: [
                            ...List.generate(
                              10,
                              (index) => ActivityCardShimmer(
                                screenWidth: screenWidth,
                                screenHeight: screenHeight,
                              ),
                            ),
                          ],
                        );
                      }
                      if (provider.activity.isEmpty) {
                        final surfaces = context.surfaces;
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              // Lands the animation at the same spot on screen
                              // as All Tasks' empty state: that screen's body
                              // starts 116 lower (its search bar lives in the
                              // app bar) and 0.10 of the height in, while this
                              // column already has 0.010 above it.
                              SizedBox(height: screenHeight * 0.09 + 116),
                              // Same size as the empty state on All Tasks.
                              SizedBox(
                                width: 220,
                                height: 220,
                                child: Lottie.asset(
                                  'assets/lotties/empty ghost.json',
                                  fit: BoxFit.contain,
                                  repeat: true,
                                  animate: true,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                "No Activities",
                                style: TextStyle(
                                  color: surfaces.textPrimary,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 32,
                                ),
                                child: Text(
                                  "Activities scheduled on your tasks, will show up here once they are created",
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: surfaces.textSecondary,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 24),
                              OutlinedButton(
                                onPressed: _reload,
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(120, 48),
                                  foregroundColor: surfaces.accent,
                                  side: BorderSide(
                                    color: surfaces.accent
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: const Text(
                                  'Retry',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              SizedBox(height: screenHeight * 0.030),
                            ],
                          ),
                        );
                      }
                      return ListView.builder(
                        shrinkWrap: true,
                        physics: NeverScrollableScrollPhysics(),
                        itemCount: provider.activity.length,
                        itemBuilder: (context, index) {
                          final activity = provider.activity[index];
                          return Activity_Widget(
                            isDarkmode: isDarkTheme,
                            activityId: activity.id,
                            activityTypeName: activity.activityTypeId[1],
                            assignees: activity.userId[1],
                            resmodel: activity.resName,
                            state: activity.state,
                            summary: activity.summary,
                            screenWidth: screenWidth,
                            screenHeight: screenHeight,
                            deadline: activity.dateDeadline.toString(),
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
