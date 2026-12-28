import 'package:flutter/material.dart';

import '../../../core/theme/app_surfaces.dart';

/// Pagination controls for a paged list/table view (§14).
///
/// A bordered counter pill (`height: 36`, `radius: 20`, 13px text) followed
/// by `32×36` circular-ripple arrow buttons. Disabled arrows dim to
/// the tertiary text tone rather than disappearing, so the control doesn't
/// change width as the user pages.
///
/// The pill deliberately carries **no** `BoxShadow`: §3 reserves shadows for
/// cards and panels, and the pill reads as a chip, not a surface.
///
/// Renders nothing at all when there is only one page: with both arrows
/// disabled, the pill was just noise — a "1-14/14" counter next to two
/// buttons that could never do anything, on every list short enough to fit
/// on a single page.
class PaginationControls extends StatelessWidget {
  final bool canGoToPreviousPage;
  final bool canGoToNextPage;
  final VoidCallback onPreviousPage;
  final VoidCallback onNextPage;
  final String paginationText;
  final bool isDark;
  final ThemeData theme;

  const PaginationControls({
    super.key,
    required this.canGoToPreviousPage,
    required this.canGoToNextPage,
    required this.onPreviousPage,
    required this.onNextPage,
    required this.paginationText,
    required this.isDark,
    required this.theme,
  });

  /// Whether there is more than one page to move between.
  bool get _hasMultiplePages => canGoToPreviousPage || canGoToNextPage;

  @override
  Widget build(BuildContext context) {
    if (!_hasMultiplePages) return const SizedBox.shrink();

    final surfaces = context.surfaces;
    final Color activeIcon = surfaces.textPrimary;
    final Color disabledIcon = surfaces.textTertiary.withValues(alpha: 0.6);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: surfaces.cardMuted,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: surfaces.border, width: 1),
          ),
          child: Text(
            paginationText,
            style: TextStyle(color: surfaces.textPrimary, fontSize: 13),
          ),
        ),

        _ArrowButton(
          icon: Icons.chevron_left,
          enabled: canGoToPreviousPage,
          onTap: onPreviousPage,
          activeColor: activeIcon,
          disabledColor: disabledIcon,
        ),
        _ArrowButton(
          icon: Icons.chevron_right,
          enabled: canGoToNextPage,
          onTap: onNextPage,
          activeColor: activeIcon,
          disabledColor: disabledIcon,
        ),
      ],
    );
  }
}

/// Previous or next button of the page controls.
class _ArrowButton extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;
  final Color activeColor;
  final Color disabledColor;

  const _ArrowButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
    required this.activeColor,
    required this.disabledColor,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 36,
      child: InkWell(
        onTap: enabled ? onTap : null,
        customBorder: const CircleBorder(),
        child: Icon(
          icon,
          size: 20,
          color: enabled ? activeColor : disabledColor,
        ),
      ),
    );
  }
}
