import 'package:flutter/material.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:mobo_todo/core/utils/color_constants.dart';
import 'package:mobo_todo/features/activity%20screen/provider/activity_provider.dart';
import 'package:mobo_todo/shared/widgets/dialogs/common_dialog.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';

/// Card for one activity, with its done and cancel actions.
class Activity_Widget extends StatelessWidget {
  final bool isDarkmode;
  final int? activityId;
  final String? deadline;
  final String? summary;
  final String? note;
  final String? resmodel;
  final String activityTypeName;
  final String assignees;
  final String state;
  const Activity_Widget({
    super.key,
    required this.screenWidth,
    required this.screenHeight,
    this.summary,
    this.note,
    required this.resmodel,
    required this.activityTypeName,
    required this.assignees,
    required this.state,
    this.deadline,
    this.activityId,
    required this.isDarkmode,
  });
  final double screenWidth;
  final double screenHeight;
  @override
  Widget build(BuildContext context) {
    final parsedDate = DateTime.parse(deadline!);
    final homeProvider = Provider.of<ActivityProvider>(context);
    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          boxShadow: [
            if (!isDarkmode)
              BoxShadow(
                blurRadius: 10,
                color: Colors.grey.shade300,
                offset: Offset(0, 1),
              ),
          ],
          color: isDarkmode ? ColorConstants.Grey800 : ColorConstants.mainWhite,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                        summary ?? "",
                        style: TextStyle(
                          color: isDarkmode
                              ? ColorConstants.mainWhite
                              : ColorConstants.primaryRed,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    // §10 — the canonical status badge, so an activity
                    // state reads the same as every other state in the
                    // app. Was an ad-hoc pill built from
                    // `Colors.green.shade50`/`orange.shade50`/`red.shade50`
                    // with a flat grey stand-in for dark mode.
                    StatusColors.buildStatusBadge(
                      context,
                      StatusColors.labelForActivityState(state),
                      color: StatusColors.forActivityState(state),
                    ),
                    SizedBox(width: 7),

                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: ColorConstants.mainWhite,
                        boxShadow: [
                          if (!isDarkmode)
                            BoxShadow(
                              blurRadius: 20,
                              color: Colors.grey.shade300,
                              offset: Offset(0, 2),
                            ),
                        ],
                      ),
                      // §16 — tinted icon circle: a 10%-alpha wash of
                      // the state's own semantic colour in both modes,
                      // replacing the raw `Colors.green.shade400`/
                      // `Colors.red` set and the flat grey it fell back
                      // to in dark mode.
                      // §16 tinted icon circle: a wash of the state's own
                      // semantic colour behind an icon drawn in that same
                      // colour. The icon used to be white, which was legible
                      // only while the circle was a solid saturated fill —
                      // against the tint it disappeared completely.
                      child: CircleAvatar(
                        radius: 13,
                        // Same source as the badge above. These two branches
                        // had already drifted: the badge tested for "today"
                        // while the icon tested for "overdue", so an
                        // unrecognised state drew an orange circle under a
                        // red badge.
                        backgroundColor: StatusColors.forActivityState(
                          state,
                        ).withValues(alpha: isDarkmode ? 0.28 : 0.16),
                        child: HugeIcon(
                          icon: _iconForActivityType(activityTypeName),
                          size: 14,
                          color: StatusColors.forActivityState(state),
                        ),
                      ),
                    ),
                    PopupMenuButton<String>(
                      color: isDarkmode
                          ? ColorConstants.Grey800
                          : ColorConstants.mainWhite,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      icon: HugeIcon(
                        icon: HugeIcons.strokeRoundedMoreVertical,
                        color: isDarkmode
                            ? ColorConstants.mainWhite
                            : Colors.black,
                        size: 20,
                      ),
                      onSelected: (value) {
                        switch (value) {
                          case 'done':
                            break;

                          case 'cancel':
                            break;
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          onTap: () {
                            context.read<ActivityProvider>().doneActivities(
                              activityId!,
                              context,
                            );
                          },
                          value: 'done',
                          child: Row(
                            children: [
                              HugeIcon(
                                icon: HugeIcons.strokeRoundedCheckmarkCircle02,
                                size: 18,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'Mark as Done',
                                style: TextStyle(
                                  color: isDarkmode
                                      ? ColorConstants.mainWhite
                                      : ColorConstants.mainBlack,
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          onTap: () async {
                            // Cancelling removes the activity on the server,
                            // so ask first, through the same shared dialog
                            // as Delete Activity.
                            final confirmed = await CommonDialog.confirm(
                              context,
                              title: 'Cancel Activity',
                              message:
                                  'Are you sure you want to cancel this activity? This action cannot be undone.',
                              confirmText: 'Cancel',
                              cancelText: 'Keep',
                              icon: HugeIcons.strokeRoundedAlert02,
                              topIconCentered: true,
                              iconColor: AppTheme.primaryColor,
                            );
                            if (confirmed != true || !context.mounted) return;
                            context.read<ActivityProvider>().cancelActivities(
                              activityId!,
                              context,
                            );
                          },
                          value: 'cancel',
                          child: Row(
                            children: [
                              HugeIcon(
                                icon: HugeIcons.strokeRoundedCancelCircle,
                                size: 18,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'Cancel',
                                style: TextStyle(
                                  color: isDarkmode
                                      ? ColorConstants.mainWhite
                                      : ColorConstants.mainBlack,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Text(
                  overflow: TextOverflow.ellipsis,
                  "Releated to : ${resmodel}",
                  style: TextStyle(
                    color: isDarkmode
                        ? ColorConstants.mainWhite
                        : ColorConstants.Grey800,
                  ),
                ),
              ],
            ),

            SizedBox(height: 5),
            Row(
              children: [
                HugeIcon(
                  icon: HugeIcons.strokeRoundedClock01,
                  size: 14,
                  color: isDarkmode
                      ? ColorConstants.mainWhite
                      : ColorConstants.mainGrey,
                ),
                SizedBox(width: screenWidth * 0.010),

                Text(
                  DateFormat('dd MMM yyyy').format(parsedDate),
                  style: TextStyle(
                    color: isDarkmode
                        ? ColorConstants.mainWhite
                        : ColorConstants.Grey800,
                  ),
                ),
              ],
            ),
            SizedBox(height: 5),

            Row(
              children: [
                HugeIcon(
                  icon: HugeIcons.strokeRoundedUser,
                  size: 18,
                  color: isDarkmode
                      ? ColorConstants.mainWhite
                      : ColorConstants.mainGrey,
                ),

                SizedBox(width: screenWidth * 0.010),
                Text(
                  "Assigned to :  ${assignees}",
                  style: TextStyle(
                    color: isDarkmode
                        ? ColorConstants.mainWhite
                        : ColorConstants.Grey800,
                  ),
                ),
              ],
            ),
            SizedBox(height: screenHeight * 0.010),
          ],
        ),
      ),
    );
  }
}

/// Placeholder shown while an activity card loads.
class ActivityCardShimmer extends StatelessWidget {
  final double screenWidth;
  final double screenHeight;

  const ActivityCardShimmer({
    super.key,
    required this.screenWidth,
    required this.screenHeight,
  });

  @override
  Widget build(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          color: isDarkTheme ? AppTheme.darkSurface : Colors.white,
          boxShadow: isDarkTheme
              ? []
              : [
                  BoxShadow(
                    blurRadius: 10,
                    color: Colors.grey.shade300,
                    offset: const Offset(0, 1),
                  ),
                ],
        ),
        child: Shimmer.fromColors(
          baseColor: isDarkTheme
              ? const Color(0xFF2A2A2A)
              : Colors.grey.shade300,
          highlightColor: isDarkTheme
              ? const Color(0xFF3A3A3A)
              : Colors.grey.shade100,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _box(
                      height: 20,
                      width: double.infinity,
                      isDarkTheme: isDarkTheme,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _box(
                    height: 18,
                    width: 60,
                    radius: 20,
                    isDarkTheme: isDarkTheme,
                  ),
                  SizedBox(width: screenWidth * 0.020),
                  _circle(size: 36, isDarkTheme: isDarkTheme),
                  const SizedBox(width: 10),
                  _box(height: 22, width: 22, isDarkTheme: isDarkTheme),
                ],
              ),

              const SizedBox(height: 6),

              _box(height: 14, width: 180, isDarkTheme: isDarkTheme),

              SizedBox(height: screenHeight * 0.010),

              Row(
                children: [
                  _box(height: 14, width: 14, isDarkTheme: isDarkTheme),
                  SizedBox(width: screenWidth * 0.010),
                  _box(height: 14, width: 100, isDarkTheme: isDarkTheme),
                ],
              ),

              SizedBox(height: screenHeight * 0.010),

              Row(
                children: [
                  _box(height: 25, width: 18, isDarkTheme: isDarkTheme),
                  SizedBox(width: screenWidth * 0.010),
                  Expanded(
                    child: _box(
                      height: 14,
                      width: double.infinity,
                      isDarkTheme: isDarkTheme,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }

  /// Rectangular shimmer box
  Widget _box({
    required double height,
    required double width,
    double radius = 6,
    required bool isDarkTheme,
  }) {
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: isDarkTheme ? const Color(0xFF2F2F2F) : Colors.white,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }

  /// Circular shimmer (avatar)
  Widget _circle({required double size, required bool isDarkTheme}) {
    return Container(
      height: size,
      width: size,
      decoration: BoxDecoration(
        color: isDarkTheme ? const Color(0xFF2F2F2F) : Colors.white,
        shape: BoxShape.circle,
      ),
    );
  }
}

/// The glyph for an activity type.
///
/// Was a five-branch inline ternary that repeated the icon colour in every
/// arm — which is how the colour came to be wrong in all five at once.
List<List<dynamic>> _iconForActivityType(String? activityTypeName) {
  switch (activityTypeName) {
    case 'Call':
      return HugeIcons.strokeRoundedCall;
    case 'Email':
      return HugeIcons.strokeRoundedMail01;
    case 'To-Do':
      return HugeIcons.strokeRoundedTick02;
    case 'Meeting':
      return HugeIcons.strokeRoundedUserGroup;
    default:
      return HugeIcons.strokeRoundedShare03;
  }
}
