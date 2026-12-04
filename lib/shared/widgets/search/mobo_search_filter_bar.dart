import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:mobo_todo/core/theme/app_surfaces.dart';

/// Search field plus filter button, matching the Mobo Help Desk list header.
///
/// A direct port of that app's `ListKanbanHeaderWidget`, so the two products
/// present the same bar: a 48pt white (or grey-850) rounded field carrying the
/// offset shadow, an SVG search glyph, and a separate 48×48 filter button
/// beside it — rather than a filter icon tucked inside the field.
///
/// The row underneath carries the active-filter summary on the left and
/// whatever pagination controls the caller supplies on the right.
class MoboSearchFilterBar extends StatelessWidget {
  /// Completes the "Search by …" hint shown while the field is unfocused.
  final String title;

  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Opens the filter sheet. The button is rendered regardless so the bar
  /// keeps its shape; pass null only to disable it.
  final VoidCallback? onFilterPressed;

  /// Left of the summary row — the caller's own active-filters badge and any
  /// group-by pill. Supplied rather than built here so each screen keeps the
  /// badge it already uses (§18 of the style guide) instead of this widget
  /// imposing a second, competing chip style.
  final Widget? leading;

  /// Spinner in place of the field's trailing edge while a search runs.
  final bool isSearchLoading;

  /// Placed at the right of the summary row — the caller's own pagination
  /// controls, so this widget stays independent of how a page counts itself.
  final Widget? trailing;

  const MoboSearchFilterBar({
    super.key,
    required this.title,
    this.controller,
    this.onChanged,
    this.onSubmitted,
    this.onFilterPressed,
    this.leading,
    this.isSearchLoading = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaces = context.surfaces;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(
            top: 0.0,
            left: 16.0,
            right: 16.0,
            bottom: 16.0,
          ),
          child: Row(
            children: [
              Expanded(
                child: _SearchField(
                  controller: controller,
                  title: title,
                  isDark: isDark,
                  isSearchLoading: isSearchLoading,
                  onChanged: onChanged,
                  onSubmitted: onSubmitted,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: surfaces.card,
                  borderRadius: BorderRadius.circular(12),
                  border: isDark ? Border.all(color: surfaces.border) : null,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      offset: const Offset(3, 11),
                      blurRadius: 8.5,
                      spreadRadius: -3,
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    splashColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    onTap: onFilterPressed,
                    child: Center(
                      child: SvgPicture.asset(
                        'assets/icons/new_filter.svg',
                        width: 18,
                        height: 18,
                        colorFilter: ColorFilter.mode(
                          surfaces.textPrimary,
                          BlendMode.srcIn,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(left: 16.0, right: 16.0),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: MediaQuery.of(context).size.width - 32,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    leading ?? const SizedBox.shrink(),
                    if (trailing != null) trailing!,
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The search field itself.
///
/// Owns a [FocusNode] so the hint ("Search by …") is hidden as soon as the
/// field is focused (tapped), and restored when focus is lost while empty.
class _SearchField extends StatefulWidget {
  final TextEditingController? controller;
  final String title;
  final bool isDark;
  final bool isSearchLoading;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  const _SearchField({
    required this.controller,
    required this.title,
    required this.isDark,
    required this.isSearchLoading,
    required this.onChanged,
    required this.onSubmitted,
  });

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
    // Redraws so the clear button appears/disappears as the field's text
    // changes, including when something other than typing sets it (e.g. a
    // filter sheet writing into the same controller).
    widget.controller?.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  void _clear() {
    widget.controller?.clear();
    widget.onChanged?.call('');
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    widget.controller?.removeListener(_onFocusChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final surfaces = context.surfaces;

    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: surfaces.card,
        borderRadius: BorderRadius.circular(12),
        // Dark mode has no shadow to lift the field off the page, so a
        // hairline does it instead.
        border: isDark ? Border.all(color: surfaces.border) : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            offset: const Offset(3, 11),
            blurRadius: 8.5,
            spreadRadius: -3,
          ),
        ],
      ),
      child: TextField(
        controller: widget.controller,
        focusNode: _focusNode,
        onTapOutside: (_) => FocusScope.of(context).unfocus(),
        style: TextStyle(
          color: surfaces.textPrimary,
          fontWeight: FontWeight.w400,
          fontSize: 14,
        ),
        onChanged: widget.onChanged,
        onSubmitted: widget.onSubmitted,
        decoration: InputDecoration(
          isCollapsed: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 14,
          ),
          // Hide the hint the moment the field is focused (tapped).
          hintText: _focusNode.hasFocus ? '' : 'Search by ${widget.title}',
          hintStyle: TextStyle(
            color: surfaces.textTertiary,
            fontWeight: FontWeight.w400,
            fontSize: 14,
          ),
          prefixIcon: Padding(
            padding: const EdgeInsets.only(left: 14, right: 8),
            child: SvgPicture.asset(
              'assets/icons/search.svg',
              width: 20,
              height: 20,
              colorFilter: ColorFilter.mode(
                surfaces.iconMuted,
                BlendMode.srcIn,
              ),
            ),
          ),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 0,
            minHeight: 0,
          ),
          suffixIcon: widget.isSearchLoading
              ? Padding(
                  padding: const EdgeInsets.all(14),
                  child: SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation(surfaces.accent),
                    ),
                  ),
                )
              : (widget.controller?.text.isNotEmpty ?? false)
              ? IconButton(
                  padding: const EdgeInsets.only(right: 10),
                  constraints: const BoxConstraints(),
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: surfaces.iconMuted,
                  ),
                  splashRadius: 16,
                  onPressed: _clear,
                )
              : null,
          suffixIconConstraints: const BoxConstraints(
            minWidth: 0,
            minHeight: 0,
          ),
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
      ),
    );
  }
}
