import 'package:flutter/material.dart';
import 'package:mobo_todo/core/theme/app_surfaces.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:shimmer/shimmer.dart';

/// Placeholder shown while a task card loads.
class TaskCardShimmer extends StatelessWidget {
  final double screenHeight;
  final bool isDarkmode;

  const TaskCardShimmer({
    super.key,
    required this.screenHeight,
    required this.isDarkmode,
  });

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    // §15 — the skeleton carries the *same* radius, padding, border, margin
    // and cardShadow as the real TasksListCard, so the list doesn't visually
    // jump when loading finishes.
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: surfaces.card,
        border: Border.all(color: surfaces.border, width: 0.5),
        boxShadow: const [AppShadows.cardShadow],
      ),
      child: Shimmer.fromColors(
        baseColor: surfaces.shimmerBase,
        highlightColor: surfaces.shimmerHighlight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _shimmerBox(
                    height: 20,
                    width: double.infinity,
                    radius: 6,
                    isDarkmode: isDarkmode,
                  ),
                ),
                const SizedBox(width: 10),
                _shimmerBox(
                  height: 22,
                  width: 22,
                  radius: 8,
                  isDarkmode: isDarkmode,
                ),
              ],
            ),

            const SizedBox(height: 8),

            _shimmerBox(
              height: 18,
              width: 150,
              radius: 4,
              isDarkmode: isDarkmode,
            ),

            SizedBox(height: screenHeight * 0.015),

            Row(
              children: [
                _shimmerBox(
                  height: 20,
                  width: 20,
                  radius: 8,
                  isDarkmode: isDarkmode,
                ),
                const SizedBox(width: 5),
                _shimmerBox(
                  height: 15,
                  width: 60,
                  radius: 4,
                  isDarkmode: isDarkmode,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: _shimmerBox(
                    height: 15,
                    width: double.infinity,
                    radius: 4,
                    isDarkmode: isDarkmode,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            Row(
              children: List.generate(
                3,
                (index) => Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: _shimmerBox(
                    height: 22,
                    width: 22,
                    radius: 8,
                    isDarkmode: isDarkmode,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// [radius] matches the shape the placeholder stands in for (§15): 4 for
  /// a text line, 6 for a title-sized bar, 8 for an icon/badge.
  Widget _shimmerBox({
    required double height,
    required double width,
    required double radius,
    required bool isDarkmode,
  }) {
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
