import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';

import 'package:mobo_todo/core/services/odoo_session_manager.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/core/theme/description_typography.dart';
import 'package:mobo_todo/core/utils/color_constants.dart';
import 'package:mobo_todo/core/utils/html_text.dart';
import 'package:mobo_todo/core/utils/odoo_datetime.dart';
import 'package:mobo_todo/core/widget/bottom_navigation_bar.dart';
import 'package:mobo_todo/core/widget/loading_widget.dart';
import 'package:mobo_todo/features/addTask%20screen/model/tag_model.dart';
import 'package:mobo_todo/features/addTask%20screen/provider/add_task_provider.dart';
import 'package:mobo_todo/features/addTask%20screen/screens/add_task_screen.dart';
import 'package:mobo_todo/features/task%20screen/model/Task_model.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_details_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:mobo_todo/shared/widgets/badges/status_badge.dart';
import 'package:mobo_todo/shared/widgets/dialogs/common_dialog.dart';
import 'package:mobo_todo/shared/widgets/errors/offline_gate.dart';
import 'package:mobo_todo/shared/widgets/snackbars/custom_snackbar.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_views.dart';

/// Full-screen view of a single task.
///
/// Replaces a bottom sheet that was capped at 800px and pinned 60px from the
/// top: a long description had nowhere to go, and the sheet could not hold an
/// app bar, so editing was a bare icon in a scrolling header. A pushed route
/// also gives the platform back gesture and leaves the list underneath
/// untouched.
class TaskDetailScreen extends StatelessWidget {
  final TaskModel task;

  const TaskDetailScreen({super.key, required this.task});

  @override
  Widget build(BuildContext context) {
    return _TaskDetailBody(initialTask: task);
  }
}

/// Holds whichever [TaskModel] is currently on screen — the one the list
/// passed in, then whatever [TaskProvider.fetchTaskById] returns — so a
/// stale in-memory copy (several page-loads old, or edited by someone else
/// in Odoo since) never lingers once a fresher read comes back.
class _TaskDetailBody extends StatefulWidget {
  final TaskModel initialTask;

  const _TaskDetailBody({required this.initialTask});

  @override
  State<_TaskDetailBody> createState() => _TaskDetailBodyState();
}

class _TaskDetailBodyState extends State<_TaskDetailBody> {
  late TaskModel _task = widget.initialTask;

  /// Resolves the server-relative image/link paths Odoo puts in its notes.
  String? _serverUrl;

  @override
  void initState() {
    super.initState();
    // Refreshed silently underneath the data the list already had — no
    // loading state of its own, since there is already something correct
    // (if possibly stale) to show the moment this screen opens.
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    _loadServerUrl();
  }

  Future<void> _loadServerUrl() async {
    final session = await OdooSessionManager.getCurrentSession();
    if (session != null && mounted) {
      setState(() => _serverUrl = session.serverUrl);
    }
  }

  bool _markingDone = false;

  /// Marks this task finished, or reopens it.
  ///
  /// Writes through [TaskProvider.setTaskDone], which picks the field and
  /// value this server's release expects, then re-reads the task so this
  /// screen shows what the server now holds rather than what was tapped.
  Future<void> _toggleDone() async {
    setState(() => _markingDone = true);

    final done = !_task.isDone;
    final ok = await context.read<TaskProvider>().setTaskDone(_task.id, done);

    if (!mounted) return;
    setState(() => _markingDone = false);

    if (!ok) {
      CustomSnackbar.showError(
        context,
        done ? 'Could not mark the task done' : 'Could not reopen the task',
      );
      return;
    }

    await Future.wait([_refresh(), refreshTaskViews(context)]);

    if (!mounted) return;
    CustomSnackbar.showSuccess(
      context,
      done ? 'Task marked as done' : 'Task reopened',
    );
  }

  Future<void> _refresh() async {
    final fresh = await context.read<TaskProvider>().fetchTaskById(
      widget.initialTask.id,
    );
    if (fresh != null && mounted) setState(() => _task = fresh);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final detailProvider = context.watch<TaskDetailsProvider>();

    final tags = detailProvider.allTags
        .where((tag) => _task.tagIds.contains(tag.id))
        .toList();

    return Scaffold(
      backgroundColor: isDark
          ? AppTheme.darkScaffoldBackground
          : AppTheme.scaffoldBackground,
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: HugeIcon(
            icon: HugeIcons.strokeRoundedArrowLeft01,
            color: isDark ? Colors.white : Colors.black,
          ),
        ),
        backgroundColor: isDark
            ? AppTheme.darkScaffoldBackground
            : AppTheme.scaffoldBackground,
        title: const Text('Task Details'),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedPencilEdit02,
              size: 22,
              color: AppTheme.textPrimaryOn(isDark),
            ),
            onPressed: () => _openEditor(context),
          ),
          if (_markingDone)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            PopupMenuButton<String>(
              icon: HugeIcon(
                icon: HugeIcons.strokeRoundedMoreVertical,
                size: 22,
                color: AppTheme.textPrimaryOn(isDark),
              ),
              color: isDark ? ColorConstants.Grey800 : ColorConstants.mainWhite,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              onSelected: (value) {
                if (value == 'toggle_done') {
                  _toggleDone();
                } else if (value == 'delete') {
                  _confirmDelete(context);
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'toggle_done',
                  child: Row(
                    children: [
                      HugeIcon(
                        icon: HugeIcons.strokeRoundedCheckmarkCircle02,
                        size: 18,
                        color: AppTheme.textPrimaryOn(isDark),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _task.isDone ? 'Mark as not done' : 'Mark as done',
                        style: TextStyle(color: AppTheme.textPrimaryOn(isDark)),
                      ),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      HugeIcon(
                        icon: HugeIcons.strokeRoundedDelete02,
                        size: 18,
                        color: ColorConstants.mainRed,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Delete',
                        style: TextStyle(color: ColorConstants.mainRed),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: OfflineGate(
        onReconnect: _refresh,
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DetailCard(
                  children: [
                    _TitleRow(task: _task),
                    const SizedBox(height: 16),
                    Divider(
                      height: 1,
                      color: isDark ? Colors.grey[800] : Colors.grey[200],
                    ),
                    const SizedBox(height: 16),
                    const _SectionTitle('Details'),
                    const SizedBox(height: 14),
                    // Every attribute of the task reads as one labelled row in
                    // this single card — tags included, rather than in a card
                    // of their own, so the eye runs down one column of icons
                    // instead of jumping between panels.
                    ..._spaced([
                      _DetailRow(
                        icon: HugeIcons.strokeRoundedUserGroup,
                        label: 'Assignees',
                        value: _task.userNames.isEmpty
                            ? null
                            : _task.userNames.join(', '),
                      ),
                      _DetailRow(
                        icon: HugeIcons.strokeRoundedCalendar03,
                        label: 'Deadline',
                        // Rendered through OdooDateTime so it reads the same
                        // as it does in Odoo rather than showing the raw UTC
                        // string.
                        value: OdooDateTime.display(_task.dateDeadline),
                      ),
                      // A priority of 0 means "none set" on every Odoo
                      // version, so the row is left out entirely rather than
                      // shown with an all-empty star row.
                      if (_priorityCount > 0)
                        _PriorityRow(priority: _task.priority),
                      if (tags.isNotEmpty) _TagsRow(tags: tags),
                    ]),
                  ],
                ),

                if (_hasDescription) ...[
                  const SizedBox(height: 12),
                  _DetailCard(
                    children: [
                      const _SectionTitle('Description'),
                      const SizedBox(height: 10),
                      Divider(
                        height: 1,
                        color: isDark ? Colors.grey[800] : Colors.grey[200],
                      ),
                      const SizedBox(height: 10),
                      // Odoo stores `description` as HTML, so it is rendered
                      // as HTML rather than printed with its tags showing.
                      // `sanitizeForDisplay` drops the blank-line paragraphs
                      // and oversized inline font-sizes Odoo's editor leaves
                      // behind (see HtmlText for why); every remaining block
                      // tag then gets an explicit tight margin here so
                      // nothing left unstyled falls back to flutter_html's
                      // browser-like defaults.
                      Html(
                        // The sanitiser leaves checklist boxes as `☐`/`☑`
                        // text, and the checked one is drawn by the emoji font
                        // (blue, ignoring colour). They are swapped for a
                        // custom tag here and drawn by [_checklistBox].
                        data: HtmlText.sanitizeForDisplay(
                          _task.description,
                          baseUrl: _serverUrl,
                        ).replaceAllMapped(
                          RegExp('[☐☑]'),
                          (m) => m[0] == '☑'
                              ? '<mobo-checkbox checked="true"></mobo-checkbox>'
                              : '<mobo-checkbox></mobo-checkbox>',
                        ),
                        extensions: [
                          TagExtension.inline(
                            tagsToExtend: {'mobo-checkbox'},
                            builder: (ctx) => WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: _checklistBox(
                                ctx.attributes['checked'] == 'true',
                                isDark,
                              ),
                            ),
                          ),
                        ],
                        style: _descriptionStyle(isDark),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Built from [DescriptionTypography] so this reads exactly as the
  /// create/edit form's editor does — same sizes, weights and spacing,
  /// described once rather than in two places that drift.
  Map<String, Style> _descriptionStyle(bool isDark) {
    final zero = Margins.zero;
    final tight = Margins.only(bottom: DescriptionTypography.blockSpacing);

    Style heading(int level) => Style(
      margin: tight,
      fontSize: FontSize(DescriptionTypography.headingSizes[level]!),
      fontWeight: DescriptionTypography.headingWeight,
    );

    return {
      'html': Style(margin: zero, padding: HtmlPaddings.zero),
      'body': Style(
        margin: zero,
        padding: HtmlPaddings.zero,
        fontSize: FontSize(DescriptionTypography.bodySize),
        lineHeight: const LineHeight(DescriptionTypography.lineHeight),
        color: DescriptionTypography.textColor(isDark),
      ),
      'div': Style(margin: zero, padding: HtmlPaddings.zero),
      'p': Style(margin: tight),
      'span': Style(margin: zero),
      'h1': heading(1),
      'h2': heading(2),
      'h3': heading(3),
      'h4': heading(4),
      'h5': heading(5),
      'h6': heading(6),
      'ul': Style(
        margin: tight,
        padding: HtmlPaddings.only(left: DescriptionTypography.listIndent),
      ),
      'ol': Style(
        margin: tight,
        padding: HtmlPaddings.only(left: DescriptionTypography.listIndent),
      ),
      'li': Style(
        margin: Margins.only(bottom: DescriptionTypography.listItemSpacing),
      ),
      // flutter_html's default for <hr> is `border: Border.all()` on a box
      // with no children, which lays out as a ~300px tall, fully-outlined
      // rectangle — the big empty gap (and heavy black line) under every
      // heading in an Odoo note, which puts an <hr> after each one. Pinned
      // to a hairline rule instead.
      'hr': Style(
        margin: Margins.symmetric(vertical: 10),
        height: Height(0),
        border: Border(
          bottom: BorderSide(
            color: DescriptionTypography.ruleColor(isDark),
            width: 1,
          ),
        ),
      ),
      // Odoo draws checklist boxes with CSS on `li::before`; the glyph is
      // put into the markup by HtmlText.sanitizeForDisplay instead, so the
      // list's own marker has to go or every row shows both. Dropping the
      // rows out of `display: list-item` removes the marker outright —
      // `listStyleType: none` does not, because flutter_html resolves that
      // through a counter-style registry that has no "none" entry and falls
      // back to decimal, turning the bullets into 1./2./3.
      '.o_checklist': Style(padding: HtmlPaddings.only(left: 4)),
      '.o_checklist li': Style(display: Display.block),
      // A nested `li` is just a wrapper around its sub-list.
      '.oe-nested': Style(display: Display.block),
      // Odoo's accent colour, used for its in-note links and highlights.
      '.text-o-color-2': Style(color: DescriptionTypography.odooAccent),
      // Highlighted runs need a box for their background to be painted at
      // all — see HtmlText.highlightClass.
      '.${HtmlText.highlightClass}': Style(
        display: Display.inlineBlock,
        padding: HtmlPaddings.symmetric(horizontal: 3),
      ),
      'blockquote': Style(
        margin: tight,
        padding: HtmlPaddings.only(left: 12),
        border: Border(
          left: BorderSide(color: AppTheme.primaryColor, width: 3),
        ),
      ),
      'pre': Style(margin: tight),
      'a': Style(color: AppTheme.primaryColor),
    };
  }

  /// A checklist box in grey rather than the brand colour: a grey outline
  /// when empty, a grey fill with a contrasting tick when ticked.
  Widget _checklistBox(bool checked, bool isDark) {
    final color = isDark ? Colors.grey[400]! : Colors.grey[600]!;
    return Container(
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: checked ? color : Colors.transparent,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: color, width: 1.5),
      ),
      child: checked
          ? Icon(
              Icons.check,
              size: 12,
              color: isDark ? Colors.black : Colors.white,
            )
          : null,
    );
  }

  int get _priorityCount => int.tryParse(_task.priority ?? '0') ?? 0;

  bool get _hasDescription => !HtmlText.isBlank(_task.description);

  Future<void> _confirmDelete(BuildContext context) async {
    final screenHeight = MediaQuery.of(context).size.height;
    showDialog(
      context: context,
      builder: (context) => CommonDialog(
        title: 'Delete Task',
        message:
            'Are you sure you want to delete This Task? This action is permanent and cannot be undone',
        primaryLabel: 'Delete',
        secondaryLabel: 'Cancel',
        onSecondary: () => Navigator.pop(context),
        onPrimary: () async {
          Navigator.pop(context);
          late BuildContext loadingDialogContext;
          showDialog(
            context: context,
            barrierDismissible: false,
            builder: (dialogContext) {
              loadingDialogContext = dialogContext;
              return ShowLoading(
                screenHeight: screenHeight,
                title: "Deleting Task",
                action: "task",
                fucntion: "delete",
              );
            },
          );
          await context.read<AddTaskProvider>().deleteTask(_task.id, context);

          Navigator.pushAndRemoveUntil(
            loadingDialogContext,
            MaterialPageRoute(builder: (context) => BottomNavig()),
            (route) => false,
          );
          CustomSnackbar.showSuccess(
            loadingDialogContext,
            "Task deleted successfully",
          );
        },
      ),
    );
  }

  Future<void> _openEditor(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddTaskScreen(
          isEdit: true,
          id: _task.id,
          title: _task.name,
          description: _task.description,
          deadline: _task.dateDeadline,
          assignees: _task.userNames.join(', '),
          tags: _task.tagIds,
          priority: _task.priority,
          personalStageid: _task.personalStageId,
          personalStagename: _task.personalStageName,
        ),
      ),
    );

    // The task just edited is stale now; the list behind this screen was
    // refreshed by the editor, so this screen steps back to it rather than
    // showing the pre-edit values.
    if (context.mounted) Navigator.pop(context);
  }
}

/// The task name, with its stage pinned top-right beside it (§8) rather
/// than stacked underneath — the one identifying line at the top of the
/// merged card.
class _TitleRow extends StatelessWidget {
  final TaskModel task;

  const _TitleRow({required this.task});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasStage =
        task.personalStageName != null && task.personalStageName!.isNotEmpty;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            task.name,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.bold,
              height: 1.3,
              color: AppTheme.textPrimaryOn(isDark),
            ),
          ),
        ),
        if (hasStage) ...[
          const SizedBox(width: 10),
          StatusBadge(status: task.personalStageName!),
        ],
      ],
    );
  }
}

/// §8's flat card, at the panel radius used for section containers.
class _DetailCard extends StatelessWidget {
  final List<Widget> children;

  const _DetailCard({required this.children});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardColor(isDark),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.grey[850]! : Colors.grey[200]!,
          width: 0.5,
        ),
        boxShadow: [AppShadows.panelShadow(isDark)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

/// Heading above a section of the task details.
class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Text(
      text,
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.bold,
        color: AppTheme.textPrimaryOn(isDark),
      ),
    );
  }
}

/// A labelled value with a tinted icon (§16), showing "Not set" rather than
/// vanishing when empty — an absent deadline is information too.
class _DetailRow extends StatelessWidget {
  final List<List<dynamic>> icon;
  final String label;
  final String? value;

  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isEmpty = value == null || value!.trim().isEmpty;

    return _LabelledRow(
      icon: HugeIcon(icon: icon, size: 18, color: AppTheme.primaryColor),
      label: label,
      child: Text(
        isEmpty ? 'Not set' : value!,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          fontStyle: isEmpty ? FontStyle.italic : FontStyle.normal,
          color: isEmpty
              ? AppTheme.textSecondaryOn(isDark)
              : AppTheme.textPrimaryOn(isDark),
        ),
      ),
    );
  }
}

/// Puts 14px between the rows of a card and nothing after the last one, so
/// the card's own padding is all that sits under its final row.
List<Widget> _spaced(List<Widget> rows) => [
  for (var i = 0; i < rows.length; i++) ...[
    if (i > 0) const SizedBox(height: 14),
    rows[i],
  ],
];

/// The shape every row in the details card shares: a tinted circular icon,
/// then the label above whatever the row has to show. Keeping one widget for
/// it is what lets tags sit in the same column as the plain-text rows without
/// their icon or text drifting a few pixels out of line.
class _LabelledRow extends StatelessWidget {
  final Widget icon;
  final String label;
  final Widget child;

  /// Tints the icon disc; defaults to the app's primary. Priority passes the
  /// warning colour so its star keeps the meaning it has on the list card.
  final Color? accent;

  const _LabelledRow({
    required this.icon,
    required this.label,
    required this.child,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tint = accent ?? AppTheme.primaryColor;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: tint.withValues(alpha: 0.1),
          ),
          child: icon,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.textSecondaryOn(isDark),
                ),
              ),
              const SizedBox(height: 4),
              child,
            ],
          ),
        ),
      ],
    );
  }
}

/// Tags as one row of the details card rather than a card of their own: the
/// chips run along a single line beside the other values and only wrap once
/// there are more than the width holds.
class _TagsRow extends StatelessWidget {
  final List<TaskTag> tags;

  const _TagsRow({required this.tags});

  @override
  Widget build(BuildContext context) {
    return _LabelledRow(
      icon: HugeIcon(
        icon: HugeIcons.strokeRoundedTags,
        size: 18,
        color: AppTheme.primaryColor,
      ),
      label: 'Tags',
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [for (final tag in tags) TagChip(tag: tag.name)],
      ),
    );
  }
}

/// Priority as stars, using the same semantic colour and scale as the list
/// card so the two readings of one task agree.
class _PriorityRow extends StatelessWidget {
  final String? priority;

  const _PriorityRow({required this.priority});

  @override
  Widget build(BuildContext context) {
    final taskProvider = context.watch<TaskProvider>();
    final total = taskProvider.getPriorityLength(taskProvider.odooVersion);
    final filled = int.tryParse(priority ?? '0') ?? 0;
    const warning = AppTheme.priorityStarColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return _LabelledRow(
      icon: Icon(Icons.star_rounded, size: 18, color: warning),
      accent: warning,
      label: 'Priority',
      child: Row(
        children: List.generate(total, (index) {
          final isFilled = index < filled;
          return Icon(
            isFilled ? Icons.star_rounded : Icons.star_border_rounded,
            size: 20,
            color: isFilled ? warning : AppTheme.textSecondaryOn(isDark),
          );
        }),
      ),
    );
  }
}
