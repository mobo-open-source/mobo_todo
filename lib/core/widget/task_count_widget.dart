import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/features/dashboard%20screen/provider/dash_board_provider.dart';
import 'package:provider/provider.dart';
import 'package:shimmer/shimmer.dart';

/// Dashboard tile with a task count.
class TaskCountWidget extends StatelessWidget {
  final String title;
  final int Count;
  final String subtittle;
  final Color dividerColor;
  const TaskCountWidget({
    super.key,
    required this.screenWidth,
    required this.title,
    required this.Count,
    required this.subtittle,
    required this.dividerColor,
  });
  final double screenWidth;
  @override
  Widget build(BuildContext context) {
    final bool isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    final dashbordProvider = Provider.of<DashBoardProvider>(context);
    return Padding(
      padding: EdgeInsets.zero,
      child: dashbordProvider.isBusy
          ? CountCardShimmer(screenWidth: screenWidth, isDarkTheme: isDarkTheme)
          // §17 — stat tile on the canonical card recipe (radius 12, with the
          // softer statTileShadow), with the §16 tinted icon circle rather
          // than a bare icon, a bold >=20 value and a grey 13/w500 caption
          // beneath.
          : Container(
              width: screenWidth * 0.60,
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: isDarkTheme?Colors.white60:
                        Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: dividerColor.withOpacity(0.1),
                        ),
                        child: HugeIcon(
                          icon: HugeIcons.strokeRoundedPencilEdit02,
                          size: 22,
                          color: dividerColor,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        Count.toString(),
                        style: TextStyle(
                          fontSize: 30,
                          height: 1.1,
                          color: AppTheme.textPrimaryOn(isDarkTheme),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtittle,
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
    );
  }
}

/// Placeholder shown while a count tile loads.
class CountCardShimmer extends StatelessWidget {
  final double screenWidth;
  final bool isDarkTheme;

  const CountCardShimmer({
    super.key,
    required this.screenWidth,
    required this.isDarkTheme,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 150,
      width: screenWidth * 0.60,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(isDarkTheme),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDarkTheme ? Colors.grey[850]! : Colors.grey[200]!,
          width: 0.5,
        ),
        boxShadow: AppShadows.statTileShadow,
      ),
      child: Shimmer.fromColors(
        baseColor: isDarkTheme ? const Color(0xFF2A2A2A) : Colors.grey.shade300,
        highlightColor: isDarkTheme
            ? const Color(0xFF3A3A3A)
            : Colors.grey.shade100,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _box(height: 14, width: 100, isDarkTheme: isDarkTheme),

            const SizedBox(height: 15),

            Row(
              children: [
                _box(
                  height: 22,
                  width: 22,
                  radius: 6,
                  isDarkTheme: isDarkTheme,
                ),
                const SizedBox(width: 10),
                _box(height: 24, width: 50, isDarkTheme: isDarkTheme),
              ],
            ),

            const SizedBox(height: 10),

            _box(height: 12, width: 140, isDarkTheme: isDarkTheme),

            const SizedBox(height: 10),

            Container(
              height: 3,
              width: screenWidth * 0.20,
              decoration: BoxDecoration(
                color: isDarkTheme
                    ? const Color(0xFF2F2F2F)
                    : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _box({
    required double height,
    required double width,
    double radius = 4,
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
