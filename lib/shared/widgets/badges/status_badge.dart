import 'package:flutter/material.dart';

import '../../../core/theme/app_surfaces.dart';
import '../../../core/theme/app_theme.dart';

/// The canonical status badge (§10).
///
/// No border, radius 18, 11px `w600` text, a 12%-alpha tint of the status
/// colour in light mode and a flat white wash in dark. The colour always
/// comes from the [StatusColors] semantic map — never a raw Material colour.
///
/// This replaced a version that carried `transfer`/`order`/`invoice`
/// factories copied from the inventory app: none of those states exist in a
/// To-do app, and each one hard-coded its own `Colors.orange`/`Colors.green`
/// outside the semantic map.
///
/// Pass [color] only to override the colour [status] would otherwise resolve
/// to; pass [label] to show different text from the raw state key.
class StatusBadge extends StatelessWidget {
  /// The state key, e.g. `done` or `01_in_progress`.
  final String status;

  /// Text to show instead of [status] itself.
  final String? label;

  /// Overrides the colour resolved from [status].
  final Color? color;

  const StatusBadge({super.key, required this.status, this.label, this.color});

  @override
  Widget build(BuildContext context) {
    return StatusColors.buildStatusBadge(
      context,
      label ?? status,
      color: color ?? StatusColors.forState(status),
    );
  }
}

/// A tag chip (§10) — categorisation labels, deliberately *not* a status
/// badge: pale primary tint, radius 12, a 35%-alpha primary border, and
/// 12px `w500` primary text.
///
/// Lay several out with `Wrap(spacing: 6, runSpacing: 6)`.
class TagChip extends StatelessWidget {
  final String tag;

  const TagChip({super.key, required this.tag});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // `accent` is the brand colour in light and a lightened tint in dark. The
    // pale tint is solid in light but a translucent wash in dark, where a
    // solid pale pink would glare against the card.
    final primary = context.surfaces.accent;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? primary.withValues(alpha: 0.16) : AppTheme.primaryTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: primary.withValues(alpha: 0.35), width: 1),
      ),
      child: Text(
        tag,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: primary,
        ),
      ),
    );
  }
}
