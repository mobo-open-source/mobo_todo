import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/core/utils/color_constants.dart';
import 'package:mobo_todo/features/dashboard%20screen/provider/dash_board_provider.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';

/// Dashboard card with an icon, a count and a short description.
class TaskOverviewWidget extends StatelessWidget {
  final String count;
  final String title;
  final String subtitle;
  final List<List<dynamic>> icon;
  final Color iconColor;
  final Color iconbackgroundColor;
  const TaskOverviewWidget({
    super.key,
    required this.count,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.iconbackgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    final dashbordProvider = Provider.of<DashBoardProvider>(context);
    final mediaquery = MediaQuery.of(context);
    final screewidth = mediaquery.size.width;
    final screenheight = mediaquery.size.height;
    return dashbordProvider.isBusy
        ? AnalysisCardShimmer(
            screenWidth: screewidth,
            screenHeight: screenheight,
          )
        // Same card recipe as the stat tiles above it: §3's cardShadow
        // over a hairline border. What this carried before was an opaque
        // grey.shade300 blurred only 5px — a solid band of grey hugging
        // the card's edge, which reads as a smudge rather than as depth,
        // and its dark-mode twin was fully opaque black.
        : Container(
            height: 140,
            width: double.infinity,
            alignment: Alignment.center,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.cardColor(isDarkTheme),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: isDarkTheme ? 0.2 : 0.04,
                  ),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "${count.toString().isEmpty ? 0 : count.toString()}",
                        style: TextStyle(
                          color: isDarkTheme
                              ? ColorConstants.mainWhite
                              : ColorConstants.mainBlack,
                          fontSize: 30,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        title,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: isDarkTheme
                              ? Colors.white54
                              : Colors.grey.shade600
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          height: 1.35,
                          color: isDarkTheme
                              ? Colors.white54
                              : Colors.grey.shade500,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 10),
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    // The callers pass a pale pastel (shade50), which glares
                    // on the dark card; in dark mode the icon's own colour
                    // washes the box instead.
                    color: isDarkTheme
                        ? iconColor.withValues(alpha: 0.18)
                        : iconbackgroundColor,
                  ),
                  padding: const EdgeInsets.all(10),
                  child: HugeIcon(icon: icon, size: 24, color: iconColor),
                ),
              ],
            ),
          );
  }
}

/// Placeholder shown while an overview card loads.
class AnalysisCardShimmer extends StatelessWidget {
  final double screenWidth;
  final double screenHeight;
  const AnalysisCardShimmer({
    super.key,
    required this.screenWidth,
    required this.screenHeight,
  });
  @override
  Widget build(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    // Same 140px box and 14px padding as the real card, with bars sized to
    // the text they stand in for, so the placeholder can never be taller
    // than the grid cell it sits in.
    return Container(
      height: 140,
      width: double.infinity,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(isDarkTheme),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDarkTheme ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Shimmer.fromColors(
        baseColor: isDarkTheme ? const Color(0xFF2A2A2A) : Colors.grey.shade300,
        highlightColor: isDarkTheme
            ? const Color(0xFF3A3A3A)
            : Colors.grey.shade100,
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _box(height: 28, width: 44, isDarkTheme: isDarkTheme),
                  const SizedBox(height: 8),
                  _box(height: 12, width: 80, isDarkTheme: isDarkTheme),
                  const SizedBox(height: 6),
                  _box(height: 10, width: 100, isDarkTheme: isDarkTheme),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _box(height: 44, width: 44, radius: 12, isDarkTheme: isDarkTheme),
          ],
        ),
      ),
    );
  }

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
}
