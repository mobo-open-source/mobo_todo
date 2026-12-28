import 'package:flutter/material.dart';

import '../../../core/theme/app_surfaces.dart';
import '../../../core/theme/app_theme.dart';
import 'mobo_form_field.dart';

/// Where an anchored dropdown panel should sit, and how tall it may be.
///
/// Recomputed on every overlay build rather than captured when the panel
/// opens. [CompositedTransformFollower] keeps the panel glued to its field
/// as the form scrolls, but the direction it opens and the height it was
/// given were decided once, from where the field happened to be at that
/// moment — so a panel opened mid-screen kept its full downward height and
/// hung off the bottom once the field scrolled down behind it.
class _PanelGeometry {
  final double width;
  final bool openUpwards;
  final double maxHeight;

  const _PanelGeometry({
    required this.width,
    required this.openUpwards,
    required this.maxHeight,
  });

  /// Gap between the field and its panel.
  static const double gap = 6;

  /// Below this there is not enough room to be worth opening downward.
  static const double _minPanelHeight = 180;

  /// Measures [context]'s render box against the space around it.
  static _PanelGeometry of(BuildContext context) {
    final box = context.findRenderObject() as RenderBox?;
    final media = MediaQuery.of(context);

    final width = box?.size.width ?? media.size.width;
    final fieldHeight = box?.size.height ?? 0;
    final fieldTop = box?.hasSize == true
        ? box!.localToGlobal(Offset.zero).dy
        : 0.0;

    final spaceBelow =
        media.size.height - media.padding.bottom - (fieldTop + fieldHeight);
    final spaceAbove = fieldTop - media.padding.top;

    // A field low on a scrolling form has nothing below it, and a panel
    // that always dropped downward would hang off the bottom.
    final openUpwards =
        spaceBelow < _minPanelHeight + gap && spaceAbove > spaceBelow;

    // Never taller than the room actually available on the chosen side, so
    // the panel scrolls internally instead of overflowing.
    final available = (openUpwards ? spaceAbove : spaceBelow) - gap - 8;

    return _PanelGeometry(
      width: width,
      openUpwards: openUpwards,
      maxHeight: available.clamp(120.0, 320.0),
    );
  }
}

/// Keeps an open dropdown's geometry in step with its field.
///
/// The field can move under the panel for two reasons — the form scrolls,
/// or the viewport changes — and in both cases the panel has to be measured
/// again. Mixed into the field states so there is one description of that.
mixin _RepositionsOnScroll<W extends StatefulWidget> on State<W> {
  ScrollPosition? _watchedPosition;

  OverlayEntry? get panelOverlay;

  void startWatchingScroll() {
    _watchedPosition = Scrollable.maybeOf(context)?.position;
    _watchedPosition?.addListener(_remeasure);
  }

  void stopWatchingScroll() {
    _watchedPosition?.removeListener(_remeasure);
    _watchedPosition = null;
  }

  void _remeasure() => panelOverlay?.markNeedsBuild();
}

/// One selectable option in a [MoboMultiSelectField].
class MoboSelectOption<T> {
  final T value;
  final String label;

  /// Optional leading visual — an avatar for a person, say.
  final Widget? leading;

  const MoboSelectOption({
    required this.value,
    required this.label,
    this.leading,
  });
}

/// A multi-select field (§7).
///
/// The closed field shows the selected values as pill chips — pale primary
/// tint, radius 20, a 35%-alpha primary border, each with a close icon — plus
/// a trailing chevron. Past [maxVisibleChips] the remainder collapses into a
/// `+N more` chip so the field can't grow without bound.
///
/// Tapping opens a panel anchored directly beneath the field: a title, an
/// optional search box, a right-aligned "Done" above a divider, then the
/// options with a **square** checkbox on the trailing edge (§7 specifies a
/// square checkbox rather than Material's round one).
class MoboMultiSelectField<T> extends StatefulWidget {
  final String? label;
  final bool isRequired;
  final String hintText;
  final List<MoboSelectOption<T>> options;
  final List<T> selected;
  final ValueChanged<List<T>> onChanged;
  final String? errorText;

  /// Title of the picker panel. Defaults to the field's own label.
  final String? panelTitle;

  /// Hard cap on visible chips, on top of what actually fits on one line.
  ///
  /// The row collapses whichever limit bites first, so a handful of short
  /// tags still collapses at this count rather than filling the field.
  final int maxVisibleChips;

  /// Adds a search box to the panel, for long option lists.
  final bool searchable;

  const MoboMultiSelectField({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.label,
    this.isRequired = false,
    this.hintText = 'Select',
    this.errorText,
    this.panelTitle,
    this.maxVisibleChips = 3,
    this.searchable = true,
  });

  @override
  State<MoboMultiSelectField<T>> createState() =>
      _MoboMultiSelectFieldState<T>();
}

class _MoboMultiSelectFieldState<T> extends State<MoboMultiSelectField<T>>
    with _RepositionsOnScroll<MoboMultiSelectField<T>> {
  final LayerLink _link = LayerLink();
  OverlayEntry? _overlay;

  @override
  OverlayEntry? get panelOverlay => _overlay;

  bool get _isOpen => _overlay != null;

  @override
  void dispose() {
    stopWatchingScroll();
    // Removed directly rather than through _close(), which calls setState.
    _overlay?.remove();
    _overlay = null;
    super.dispose();
  }

  void _toggle() {
    if (_isOpen) {
      _close();
      return;
    }

    // A keyboard left open would push the anchored panel off screen.
    FocusScope.of(context).unfocus();

    _overlay = OverlayEntry(
      builder: (_) {
        // Measured on every build, so scrolling the field re-decides which
        // way the panel opens and how tall it may be.
        final geometry = _PanelGeometry.of(context);

        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _close,
              ),
            ),
            Positioned(
              width: geometry.width,
              child: CompositedTransformFollower(
                link: _link,
                showWhenUnlinked: false,
                // Anchoring the panel's bottom edge to the field's top edge
                // is what makes it grow upward rather than down.
                targetAnchor: geometry.openUpwards
                    ? Alignment.topLeft
                    : Alignment.bottomLeft,
                followerAnchor: geometry.openUpwards
                    ? Alignment.bottomLeft
                    : Alignment.topLeft,
                offset: Offset(
                  0,
                  geometry.openUpwards
                      ? -_PanelGeometry.gap
                      : _PanelGeometry.gap,
                ),
                child: _MoboMultiSelectPanel<T>(
                  title: widget.panelTitle ?? widget.label ?? 'Select',
                  options: widget.options,
                  initiallySelected: widget.selected,
                  searchable: widget.searchable,
                  maxHeight: geometry.maxHeight,
                  onDone: (values) {
                    widget.onChanged(values);
                    _close();
                  },
                ),
              ),
            ),
          ],
        );
      },
    );

    Overlay.of(context).insert(_overlay!);
    startWatchingScroll();
    setState(() {});
  }

  void _close() {
    stopWatchingScroll();
    _overlay?.remove();
    _overlay = null;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final chosen = widget.options
        .where((o) => widget.selected.contains(o.value))
        .toList();

    return CompositedTransformTarget(
      link: _link,
      child: MoboFieldShell(
        label: widget.label,
        isRequired: widget.isRequired,
        errorText: widget.errorText,
        isFocused: _isOpen,
        onTap: _toggle,
        child: Row(
          children: [
            Expanded(
              child: chosen.isEmpty
                  ? Text(
                      widget.hintText,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    )
                  : _ChipRow(
                      options: chosen,
                      maxVisibleChips: widget.maxVisibleChips,
                      onRemove: (value) => widget.onChanged(
                        widget.selected.where((v) => v != value).toList(),
                      ),
                    ),
            ),
            const SizedBox(width: 8),
            Icon(
              _isOpen ? Icons.arrow_drop_up : Icons.arrow_drop_down,
              color: isDark ? Colors.grey[500] : Colors.grey[600],
            ),
          ],
        ),
      ),
    );
  }
}

/// Lays the selected chips out on a **single line**, collapsing whatever
/// does not fit into a `+N more` capsule.
///
/// A plain [Wrap] let the chips run onto a second and third row, growing the
/// field down the form — four tags was enough to do it. Measuring means the
/// collapse point follows the actual labels, so a few long tag names
/// collapse as readily as many short ones.
class _ChipRow extends StatelessWidget {
  final List<MoboSelectOption<dynamic>> options;
  final int maxVisibleChips;
  final void Function(dynamic value) onRemove;

  const _ChipRow({
    required this.options,
    required this.maxVisibleChips,
    required this.onRemove,
  });

  /// Rendered width of a selected chip carrying [label].
  ///
  /// Mirrors _SelectedChip's own padding (10 each side), the 4px gap and the
  /// 14px close icon.
  static double _chipWidth(String label, TextScaler scaler) {
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      ),
      maxLines: 1,
      textScaler: scaler,
      textDirection: TextDirection.ltr,
    )..layout();
    return painter.width + 10 + 4 + 14 + 10;
  }

  /// Rendered width of the `+N more` capsule (10px padding and a 1px border
  /// each side).
  static double _overflowWidth(int count, TextScaler scaler) {
    final painter = TextPainter(
      text: TextSpan(
        text: '+$count more',
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      ),
      maxLines: 1,
      textScaler: scaler,
      textDirection: TextDirection.ltr,
    )..layout();
    return painter.width + 22;
  }

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    const spacing = 6.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;

        var fitCount = 0;
        var used = 0.0;

        for (var i = 0; i < options.length && i < maxVisibleChips; i++) {
          final width = _chipWidth(options[i].label, scaler);
          final needed = used + (i == 0 ? 0 : spacing) + width;

          // Room must be left for the capsule whenever anything would be
          // hidden, or it would be the thing that overflows.
          final hiddenAfterThis = options.length - (i + 1);
          final reserve = hiddenAfterThis > 0
              ? spacing + _overflowWidth(hiddenAfterThis, scaler)
              : 0.0;

          if (needed + reserve > available) break;
          used = needed;
          fitCount = i + 1;
        }

        // Always show at least one chip: an empty field reading only
        // "+5 more" says less than a name plus a count.
        if (fitCount == 0) fitCount = 1;

        final visible = options.take(fitCount).toList();
        final hidden = options.length - visible.length;

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < visible.length; i++) ...[
              if (i > 0) const SizedBox(width: spacing),
              Flexible(
                child: _SelectedChip(
                  label: visible[i].label,
                  leading: visible[i].leading,
                  onRemove: () => onRemove(visible[i].value),
                ),
              ),
            ],
            if (hidden > 0) ...[
              const SizedBox(width: spacing),
              _OverflowChip(count: hidden),
            ],
          ],
        );
      },
    );
  }
}

/// A selected value (§7): pale primary tint, radius 20, 35%-alpha primary
/// border, 13px w500 primary text and a close affordance.
class _SelectedChip extends StatelessWidget {
  final String label;
  final Widget? leading;
  final VoidCallback onRemove;

  const _SelectedChip({
    required this.label,
    required this.onRemove,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Brand colour in light, lightened in dark; the fill is a translucent
    // wash in dark so it matches TagChip instead of glaring on the card.
    final primary = context.surfaces.accent;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? primary.withValues(alpha: 0.16) : AppTheme.primaryTint,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: primary.withValues(alpha: 0.35), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 6)],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: primary,
              ),
            ),
          ),
          const SizedBox(width: 4),
          InkWell(
            onTap: onRemove,
            borderRadius: BorderRadius.circular(20),
            child: Icon(Icons.close, size: 14, color: primary),
          ),
        ],
      ),
    );
  }
}

/// The `+N more` chip: styled like [_SelectedChip] (pale primary tint,
/// 35%-alpha primary border, primary text) minus the close affordance.
class _OverflowChip extends StatelessWidget {
  final int count;

  const _OverflowChip({required this.count});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Brand colour in light, lightened in dark; the fill is a translucent
    // wash in dark so it matches TagChip instead of glaring on the card.
    final primary = context.surfaces.accent;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? primary.withValues(alpha: 0.16) : AppTheme.primaryTint,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: primary.withValues(alpha: 0.35), width: 1),
      ),
      child: Text(
        '+$count more',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: primary,
        ),
      ),
    );
  }
}

/// The panel anchored under the field.
class _MoboMultiSelectPanel<T> extends StatefulWidget {
  final String title;
  final List<MoboSelectOption<T>> options;
  final List<T> initiallySelected;
  final bool searchable;
  final ValueChanged<List<T>> onDone;

  /// How tall the panel may grow, decided by the space available on
  /// whichever side of the field it opened.
  final double maxHeight;

  const _MoboMultiSelectPanel({
    required this.title,
    required this.options,
    required this.initiallySelected,
    required this.searchable,
    required this.maxHeight,
    required this.onDone,
  });

  @override
  State<_MoboMultiSelectPanel<T>> createState() =>
      _MoboMultiSelectPanelState<T>();
}

class _MoboMultiSelectPanelState<T> extends State<_MoboMultiSelectPanel<T>> {
  late final Set<T> _selected = {...widget.initiallySelected};
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<MoboSelectOption<T>> get _visibleOptions {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.options;
    return widget.options
        .where((o) => o.label.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;
    final divider = isDark ? Colors.grey[800]! : AppTheme.divider;
    final options = _visibleOptions;

    return Material(
      elevation: 4,
      color: isDark ? AppTheme.darkPopupSurface : AppTheme.white,
      surfaceTintColor: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: BoxConstraints(maxHeight: widget.maxHeight),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: divider),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  widget.title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textPrimaryOn(isDark),
                  ),
                ),
              ),
            ),

            if (widget.searchable)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: MoboTextField(
                  controller: _searchController,
                  hintText: 'Search...',
                  prefixIcon: Icon(
                    Icons.search,
                    size: 20,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),

            // Clear All on the left, Done on the right, above a divider.
            //
            // Clear All matters most exactly when the field is crowded: once
            // the chips have collapsed into "+N more" there is no way to see
            // — let alone remove — the hidden ones, so unpicking them one at
            // a time is not an option the closed field offers.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    // Disabled rather than hidden when nothing is selected,
                    // so the Done button doesn't shift position as the
                    // selection changes.
                    onPressed: _selected.isEmpty
                        ? null
                        : () => setState(_selected.clear),
                    style: TextButton.styleFrom(
                      minimumSize: Size.zero,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      'Clear All',
                      style: TextStyle(
                        // Neutral, not the brand colour: Done is the action
                        // being invited here, and two primary-coloured
                        // buttons side by side would compete.
                        color: _selected.isEmpty
                            ? AppTheme.textSecondaryOn(
                                isDark,
                              ).withValues(alpha: 0.5)
                            : AppTheme.textPrimaryOn(isDark),
                        fontWeight: FontWeight.w500,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => widget.onDone(_selected.toList()),
                    style: TextButton.styleFrom(
                      minimumSize: Size.zero,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      'Done',
                      style: TextStyle(
                        color: primary,
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: divider),

            Flexible(
              child: options.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No matches',
                        style: TextStyle(
                          fontSize: 14,
                          color: AppTheme.textSecondaryOn(isDark),
                        ),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: options.length,
                      itemBuilder: (context, index) {
                        final option = options[index];
                        final checked = _selected.contains(option.value);

                        return InkWell(
                          onTap: () => setState(() {
                            if (checked) {
                              _selected.remove(option.value);
                            } else {
                              _selected.add(option.value);
                            }
                          }),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                if (option.leading != null) ...[
                                  option.leading!,
                                  const SizedBox(width: 10),
                                ],
                                Expanded(
                                  child: Text(
                                    option.label,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w400,
                                      color: AppTheme.textPrimaryOn(isDark),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                // Trailing, as in the reference — not leading.
                                _SquareCheckbox(checked: checked),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// §7's square checkbox: radius 4, primary fill when checked, a 1.5px primary
/// outline when not — deliberately not Material's round one.
class _SquareCheckbox extends StatelessWidget {
  final bool checked;

  const _SquareCheckbox({required this.checked});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOut,
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: checked ? primary : Colors.transparent,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: primary, width: 1.5),
      ),
      child: checked
          ? const Icon(Icons.check, size: 16, color: Colors.white)
          : null,
    );
  }
}

/// A single-select field sharing the multi-select's shell and panel.
///
/// Odoo many2one fields — an activity's type or assignee — take exactly one
/// value, so this closes on pick rather than waiting for a Done tap, and
/// shows the chosen value as text rather than a removable chip.
class MoboSingleSelectField<T> extends StatefulWidget {
  final String? label;
  final bool isRequired;
  final String hintText;
  final List<MoboSelectOption<T>> options;
  final T? selected;
  final ValueChanged<T?> onChanged;
  final String? errorText;
  final String? panelTitle;
  final bool searchable;

  /// Shown at the leading edge of the closed field.
  final Widget? prefixIcon;

  /// Whether a chosen value can be cleared from the closed field. Turn off
  /// for a field the record cannot be saved without.
  final bool allowClear;

  const MoboSingleSelectField({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.label,
    this.isRequired = false,
    this.hintText = 'Select',
    this.errorText,
    this.panelTitle,
    this.searchable = false,
    this.prefixIcon,
    this.allowClear = true,
  });

  @override
  State<MoboSingleSelectField<T>> createState() =>
      _MoboSingleSelectFieldState<T>();
}

class _MoboSingleSelectFieldState<T> extends State<MoboSingleSelectField<T>>
    with _RepositionsOnScroll<MoboSingleSelectField<T>> {
  final LayerLink _link = LayerLink();
  OverlayEntry? _overlay;

  @override
  OverlayEntry? get panelOverlay => _overlay;

  bool get _isOpen => _overlay != null;

  @override
  void dispose() {
    stopWatchingScroll();
    _overlay?.remove();
    _overlay = null;
    super.dispose();
  }

  void _toggle() {
    if (_isOpen) {
      _close();
      return;
    }

    FocusScope.of(context).unfocus();

    _overlay = OverlayEntry(
      builder: (_) {
        // Measured on every build — see [_PanelGeometry].
        final geometry = _PanelGeometry.of(context);

        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _close,
              ),
            ),
            Positioned(
              width: geometry.width,
              child: CompositedTransformFollower(
                link: _link,
                showWhenUnlinked: false,
                targetAnchor: geometry.openUpwards
                    ? Alignment.topLeft
                    : Alignment.bottomLeft,
                followerAnchor: geometry.openUpwards
                    ? Alignment.bottomLeft
                    : Alignment.topLeft,
                offset: Offset(
                  0,
                  geometry.openUpwards
                      ? -_PanelGeometry.gap
                      : _PanelGeometry.gap,
                ),
                child: _MoboSingleSelectPanel<T>(
                  title: widget.panelTitle ?? widget.label ?? 'Select',
                  options: widget.options,
                  selected: widget.selected,
                  searchable: widget.searchable,
                  maxHeight: geometry.maxHeight,
                  onPicked: (value) {
                    widget.onChanged(value);
                    _close();
                  },
                ),
              ),
            ),
          ],
        );
      },
    );

    Overlay.of(context).insert(_overlay!);
    startWatchingScroll();
    setState(() {});
  }

  void _close() {
    stopWatchingScroll();
    _overlay?.remove();
    _overlay = null;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    MoboSelectOption<T>? chosen;
    for (final option in widget.options) {
      if (option.value == widget.selected) {
        chosen = option;
        break;
      }
    }

    return CompositedTransformTarget(
      link: _link,
      child: MoboFieldShell(
        label: widget.label,
        isRequired: widget.isRequired,
        errorText: widget.errorText,
        isFocused: _isOpen,
        onTap: _toggle,
        child: Row(
          children: [
            if (widget.prefixIcon != null) ...[
              widget.prefixIcon!,
              const SizedBox(width: 10),
            ],
            if (chosen?.leading != null) ...[
              chosen!.leading!,
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                chosen?.label ?? widget.hintText,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: chosen == null
                      ? FontWeight.w400
                      : FontWeight.w500,
                  color: chosen == null
                      ? (isDark ? Colors.grey[400] : Colors.grey[600])
                      : (isDark ? Colors.white : Colors.black87),
                ),
              ),
            ),
            const SizedBox(width: 8),
            // A clear affordance once something is chosen, a chevron while
            // the field is still empty: with a value present, clearing is the
            // action worth one tap — reopening the list is what tapping the
            // field already does.
            if (chosen != null && widget.allowClear)
              InkWell(
                onTap: () {
                  widget.onChanged(null);
                  if (_isOpen) _close();
                },
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(
                    Icons.close,
                    size: 20,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
              )
            else
              Icon(
                _isOpen ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                color: isDark ? Colors.grey[500] : Colors.grey[600],
              ),
          ],
        ),
      ),
    );
  }
}

/// List of options of which one can be picked.
class _MoboSingleSelectPanel<T> extends StatefulWidget {
  final String title;
  final List<MoboSelectOption<T>> options;
  final T? selected;
  final bool searchable;
  final double maxHeight;
  final ValueChanged<T?> onPicked;

  const _MoboSingleSelectPanel({
    required this.title,
    required this.options,
    required this.selected,
    required this.searchable,
    required this.maxHeight,
    required this.onPicked,
  });

  @override
  State<_MoboSingleSelectPanel<T>> createState() =>
      _MoboSingleSelectPanelState<T>();
}

class _MoboSingleSelectPanelState<T> extends State<_MoboSingleSelectPanel<T>> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<MoboSelectOption<T>> get _visibleOptions {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.options;
    return widget.options
        .where((o) => o.label.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = Theme.of(context).primaryColor;
    final divider = isDark ? Colors.grey[800]! : AppTheme.divider;
    final options = _visibleOptions;

    return Material(
      elevation: 4,
      color: isDark ? AppTheme.darkPopupSurface : AppTheme.white,
      surfaceTintColor: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: BoxConstraints(maxHeight: widget.maxHeight),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: divider),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Title and search only appear when the list is long enough to
            // need them. A short list — three assignees, say — reads better
            // as just the options, which is what the reference shows.
            if (widget.searchable) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    widget.title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textPrimaryOn(isDark),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: MoboTextField(
                  controller: _searchController,
                  hintText: 'Search...',
                  prefixIcon: Icon(
                    Icons.search,
                    size: 20,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              Divider(height: 1, color: divider),
            ],
            Flexible(
              child: options.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No matches',
                        style: TextStyle(
                          fontSize: 14,
                          color: AppTheme.textSecondaryOn(isDark),
                        ),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      itemCount: options.length,
                      itemBuilder: (context, index) {
                        final option = options[index];
                        final isSelected = option.value == widget.selected;

                        return InkWell(
                          // Single-select commits immediately; there is no
                          // Done step to confirm one choice.
                          onTap: () => widget.onPicked(option.value),
                          child: Container(
                            // The selected row is tinted and its label takes
                            // the brand colour, so the current value is
                            // obvious without scanning the trailing edge.
                            color: isSelected
                                ? (isDark
                                      ? primary.withValues(alpha: 0.18)
                                      : AppTheme.primaryTint)
                                : Colors.transparent,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                if (option.leading != null) ...[
                                  option.leading!,
                                  const SizedBox(width: 10),
                                ],
                                Expanded(
                                  child: Text(
                                    option.label,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: isSelected
                                          ? primary
                                          : AppTheme.textPrimaryOn(isDark),
                                    ),
                                  ),
                                ),
                                // Only the selected row carries a trailing
                                // mark: a filled primary disc with a white
                                // check.
                                if (isSelected)
                                  Container(
                                    width: 22,
                                    height: 22,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: primary,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.check,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
