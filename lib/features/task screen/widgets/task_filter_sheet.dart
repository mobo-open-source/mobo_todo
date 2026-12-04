import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';

import 'package:mobo_todo/core/theme/app_surfaces.dart';
import 'package:mobo_todo/core/utils/color_constants.dart';
import 'package:mobo_todo/core/utils/odoo_version.dart';
import 'package:mobo_todo/features/addTask%20screen/model/personal_stages_model.dart';
import 'package:mobo_todo/features/addTask%20screen/provider/personal_stage_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_dialog_actions.dart';

/// The task list's search panel: Status/Stage/Priority filters on one tab,
/// Group By options on the other — structured exactly like the reference
/// app's `ExpenseFilterSheet` (drag handle, pill tab bar, content-sized
/// tabs, and the same Clear All / Apply action row).
class TaskFilterSheet extends StatefulWidget {
  const TaskFilterSheet({super.key});

  @override
  State<TaskFilterSheet> createState() => _TaskFilterSheetState();
}

class _TaskFilterSheetState extends State<TaskFilterSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(
    length: 2,
    vsync: this,
  )..addListener(_onTabChanged);

  @override
  void dispose() {
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    super.dispose();
  }

  /// Rebuilds to show the newly selected tab.
  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _DragHandle(),
          _buildHeader(context),
          _buildTabBar(context),
          const SizedBox(height: 4),
          // The sheet itself is a fixed height (see where it is shown), so
          // the tab body fills what is left and scrolls inside it — neither
          // switching tabs nor content loading in changes the sheet's size.
          Expanded(
            child: _tabController.index == 0
                ? const _FilterTab()
                : const _GroupByTab(),
          ),
          Divider(height: 1, thickness: 1, color: surfaces.divider),
          _buildActions(context),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final surfaces = context.surfaces;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Filter & Group By',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: surfaces.textPrimary,
              ),
            ),
          ),
          IconButton(
            onPressed: () {
              // Closing without Apply discards whatever was tapped in this
              // session — otherwise the next unrelated fetch would silently
              // pick up a filter the user never confirmed.
              context.read<TaskProvider>().discardStagedFilters();
              Navigator.pop(context);
            },
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedCancel01,
              size: 20,
              color: surfaces.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar(BuildContext context) {
    final surfaces = context.surfaces;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: surfaces.cardMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: TabBar(
        controller: _tabController,
        indicator: BoxDecoration(
          color: ColorConstants.primaryRed,
          borderRadius: BorderRadius.circular(10),
        ),
        indicatorPadding: const EdgeInsets.all(4),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
        labelColor: Colors.white,
        unselectedLabelColor: surfaces.textSecondary,
        labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        unselectedLabelStyle: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        tabs: const [
          Tab(height: 44, text: 'Filter'),
          Tab(height: 44, text: 'Group By'),
        ],
      ),
    );
  }

  Widget _buildActions(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: MoboDialogActions(
        cancelLabel: 'Clear All',
        confirmLabel: 'Apply',
        onCancel: () {
          context.read<TaskProvider>().clearAllFiltersAndGroupBy();
          Navigator.pop(context);
        },
        onConfirm: () {
          context.read<TaskProvider>().applyFiltersAndGroupBy();
          Navigator.pop(context);
        },
      ),
    );
  }
}

/// The grab bar a modal sheet is dragged by.
class _DragHandle extends StatelessWidget {
  const _DragHandle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 40,
        height: 4,
        margin: const EdgeInsets.only(top: 12, bottom: 4),
        decoration: BoxDecoration(
          color: context.surfaces.borderStrong,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

/// Status, Stage and Priority — the task list's own filters.
class _FilterTab extends StatelessWidget {
  const _FilterTab();

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;

    return Consumer2<TaskProvider, PersonalStageProvider>(
      builder: (context, provider, stageProvider, child) {
        final major = provider.odooMajorVersion;
        final priorityValues = OdooVersion.priorityValues(major);
        final priorityLabels = OdooVersion.priorityLabels(major);

        // "My Tasks" is the unrestricted default, not a real narrowing, so
        // it doesn't count as an active filter.
        final active = <Widget>[
          for (final item in provider.selectedFilterItem.cast<String>())
            if (item != 'My Tasks')
              _ActiveFilterChip(
                label: item,
                onRemove: () =>
                    provider.selectFilter(provider.filter.indexOf(item)),
              ),
          for (final id in provider.selectedStageFilterIds)
            _ActiveFilterChip(
              label: stageProvider.personalStages
                  .firstWhere(
                    (s) => s.id == id,
                    orElse: () =>
                        PersonalStage(id: id, name: 'Stage', sequence: 0),
                  )
                  .name,
              onRemove: () => provider.toggleStageFilter(id),
            ),
          for (final value in provider.selectedPriorityFilterValues)
            _ActiveFilterChip(
              label: priorityLabels[value] ?? value,
              onRemove: () => provider.togglePriorityFilter(value),
            ),
        ];

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (active.isNotEmpty) ...[
                _SectionLabel('Active Filters', color: surfaces.accent),
                const SizedBox(height: 10),
                Wrap(spacing: 8, runSpacing: 8, children: active),
                const SizedBox(height: 20),
              ],
              _SectionLabel('Status', color: surfaces.textSecondary),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (int index = 0; index < provider.filter.length; index++)
                    _FilterChip(
                      label: provider.filter[index] as String,
                      selected: provider.selectedFilterItem.contains(
                        provider.filter[index],
                      ),
                      onTap: () => provider.selectFilter(index),
                    ),
                ],
              ),
              // Hidden entirely when this user has no personal stages yet —
              // offering an empty section would look broken, and unlike
              // Status there is no safe fallback to show.
              if (stageProvider.personalStages.isNotEmpty) ...[
                const SizedBox(height: 20),
                _SectionLabel('Stage', color: surfaces.textSecondary),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final stage in stageProvider.personalStages)
                      _FilterChip(
                        label: stage.name,
                        selected: provider.selectedStageFilterIds.contains(
                          stage.id,
                        ),
                        onTap: () => provider.toggleStageFilter(stage.id),
                      ),
                  ],
                ),
              ],
              if (priorityValues.isNotEmpty) ...[
                const SizedBox(height: 20),
                _SectionLabel('Priority', color: surfaces.textSecondary),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final value in priorityValues)
                      _FilterChip(
                        label: priorityLabels[value] ?? value,
                        selected: provider.selectedPriorityFilterValues
                            .contains(value),
                        onTap: () => provider.togglePriorityFilter(value),
                      ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// The group-by options, one radio row each, with "None" for a flat list.
class _GroupByTab extends StatelessWidget {
  const _GroupByTab();

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;

    return Consumer2<TaskProvider, PersonalStageProvider>(
      builder: (context, provider, stageProvider, child) {
        final major = provider.odooMajorVersion;
        final priorityValues = OdooVersion.priorityValues(major);

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SectionLabel('Group by', color: surfaces.textSecondary),
              const SizedBox(height: 4),
              _GroupOption(
                title: 'None',
                description: 'Display as a simple list',
                selected: provider.selectedGroupBy == null,
                onTap: () => provider.setGroupBy(null),
              ),
              // A rule under None alone: it is the absence of grouping, not
              // one of the fields to group on.
              Divider(height: 1, color: surfaces.divider),
              _GroupOption(
                title: 'Assignees',
                description: "Group tasks by who they're assigned to",
                selected: provider.selectedGroupBy == 'assignees',
                onTap: () => provider.setGroupBy('assignees'),
              ),
              if (stageProvider.personalStages.isNotEmpty)
                _GroupOption(
                  title: 'Stage',
                  description: 'Group tasks by their current stage',
                  selected: provider.selectedGroupBy == 'stage',
                  onTap: () => provider.setGroupBy('stage'),
                ),
              // Offered on every release, although Odoo's own search view
              // only lists "Group By Priority" from 19 on: the grouping is
              // done here, with each release's own labels.
              if (priorityValues.isNotEmpty)
                _GroupOption(
                  title: 'Priority',
                  description: 'Group tasks by priority level',
                  selected: provider.selectedGroupBy == 'priority',
                  onTap: () => provider.setGroupBy('priority'),
                ),
              _GroupOption(
                title: 'Deadline',
                description: 'Group tasks by deadline date',
                selected: provider.selectedGroupBy == 'deadline',
                onTap: () => provider.setGroupBy('deadline'),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A group-by choice: a radio, a title and a line saying what it does.
class _GroupOption extends StatelessWidget {
  const _GroupOption({
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;

    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          // The whole row is the target, not just the radio — a 20px circle
          // is an unkind thing to ask a thumb to hit.
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Radio(selected: selected),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: surfaces.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 12,
                        color: surfaces.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The radio mark.
///
/// Drawn rather than using Material's [Radio]: that one wants a
/// `groupValue` and an `onChanged`, both deprecated in Flutter 3.32 in
/// favour of a `RadioGroup` ancestor, and it brings its own padding and
/// splash that fight the row's.
class _Radio extends StatelessWidget {
  const _Radio({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;
    // The brand red on the dark sheet is below legible contrast for a thin
    // ring, so the foreground uses the lightened accent there.
    final accent = surfaces.accent;

    // A fixed 20x20 with the same whole-pixel ring in both states. The ring
    // used to be 1.5px unticked and 2px ticked: a fractional width renders
    // unevenly on some screen densities, and the ring changed width under
    // the dot as it was ticked.
    return SizedBox(
      width: 20,
      height: 20,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? accent : surfaces.iconMuted,
            width: 2,
          ),
        ),
        child: selected
            ? Center(
                child: SizedBox(
                  width: 10,
                  height: 10,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent,
                    ),
                  ),
                ),
              )
            : null,
      ),
    );
  }
}

/// Every filter chip is this tall, so a row of them sits level.
const double _chipHeight = 40;

/// A ticked filter in the Active Filters row, with its own remove target.
class _ActiveFilterChip extends StatelessWidget {
  const _ActiveFilterChip({required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkMode;
    // Tint from the brand colour, text and icon from the lightened accent.
    const brand = ColorConstants.primaryRed;
    final accent = context.surfaces.accent;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onRemove,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          height: _chipHeight,
          padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
          decoration: BoxDecoration(
            color: brand.withValues(alpha: isDark ? 0.18 : 0.08),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: accent.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: accent,
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.close, size: 14, color: accent),
            ],
          ),
        ),
      ),
    );
  }
}

/// One of Status/Stage/Priority's own values, as a toggle.
class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkMode;
    const accent = ColorConstants.primaryRed;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          // A fixed height rather than padding alone: the check that
          // appears on selection changes the row's intrinsic height, which
          // left a selected chip sitting a hair taller than the ones
          // beside it.
          height: _chipHeight,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            // Pale brand tint when off, solid brand when on. The two read
            // apart by fill weight and text colour rather than by outline,
            // which is why the off state carries no border.
            color: selected
                ? accent
                : accent.withValues(alpha: isDark ? 0.18 : 0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? accent : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(Icons.check, size: 16, color: Colors.white),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w400,
                  color: selected ? Colors.white : context.surfaces.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A heading over one group of controls.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color),
    );
  }
}
