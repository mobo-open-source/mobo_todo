import 'package:flutter/material.dart';

import '../../../core/theme/app_surfaces.dart';

/// Active filters badge, matching the reference app's
/// `lib/features/home/expense/widget/active_filter_badge.dart` exactly.
///
/// Behaviour:
/// - count == 0 and `hasGroupBy` false: shows "No filters applied"
/// - count == 0 and `hasGroupBy` true: renders nothing
/// - count > 0: a solid black pill reading "<count> Active"
class ActiveFiltersBadge extends StatelessWidget {
  final int count;
  final ThemeData theme;
  final bool hasGroupBy;

  const ActiveFiltersBadge({
    super.key,
    required this.count,
    required this.theme,
    this.hasGroupBy = false,
  });

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;

    if (count == 0) {
      if (hasGroupBy) {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          'No filters applied',
          style: TextStyle(
            fontSize: 12,
            color: surfaces.textSecondary,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: surfaces.inverseSurface,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$count Active',
        style: TextStyle(
          fontSize: 12,
          color: surfaces.onInverseSurface,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

/// The pill shown beside [ActiveFiltersBadge] when a Group By is applied,
/// matching the reference app's `GroupByPill`
/// (`lib/features/home/expense/widget/expense_group_list.dart`) exactly.
class GroupByPill extends StatelessWidget {
  const GroupByPill({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: surfaces.inverseSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.layers_outlined,
            size: 14,
            color: surfaces.onInverseSurface,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: surfaces.onInverseSurface,
            ),
          ),
        ],
      ),
    );
  }
}
