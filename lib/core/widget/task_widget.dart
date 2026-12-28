import 'package:flutter/material.dart';
import 'package:mobo_todo/core/utils/odoo_version.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_todo/features/activity%20screen/overlay/activity_creation.dart';
import 'package:mobo_todo/features/task%20screen/model/Task_model.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_details_provider.dart';
import 'package:mobo_todo/core/theme/app_surfaces.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_views.dart';
import 'package:mobo_todo/shared/widgets/snackbars/custom_snackbar.dart';
import 'package:provider/provider.dart';

import 'shimmer_widgets/all_task_card_widget.dart';

/// Card for one task in a list.
class TasksListCard extends StatelessWidget {
  final TaskModel task;
  final bool isDarkmode;
  final void Function()? onTap;
  final void Function()? onActivity;

  const TasksListCard({
    super.key,
    required this.task,
    required this.screenHeight,
    //    required this.title,
    // this.description,
    //   required this.assignees,
    //  required this.deadline,
    //  required this.tags,
    this.onTap,

    this.onActivity,
    required this.isDarkmode,
  });
  final double screenHeight;
  @override
  Widget build(BuildContext context) {
    final taskProvider = Provider.of<TaskProvider>(context);
    final taskDetailsProvider = Provider.of<TaskDetailsProvider>(context);
    final surfaces = context.surfaces;
    // §8 — the canonical "flat card": InkWell + Container at radius 12, a
    // hairline border, the shared cardShadow, 14px inner padding and a 12px
    // bottom margin doing the row separation (no dividers between cards).
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        child: taskProvider.isBusy
            ? TaskCardShimmer(
                screenHeight: screenHeight,
                isDarkmode: isDarkmode,
              )
            : Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: surfaces.card,
                  border: Border.all(color: surfaces.border, width: 0.5),
                  boxShadow: const [AppShadows.cardShadow],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            task.name,
                            style: TextStyle(
                              color:  surfaces.accent,
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                              decorationColor: surfaces.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        SizedBox(width: 10),
                        EnhancedActivityIcon(
                          isDarkmode: isDarkmode,

                          resId: task.id,
                          resModel: 'project.task',
                          recordName: task.name,
                        ),
                        SizedBox(width: 4),
                        _DoneToggle(task: task, isDarkmode: isDarkmode),
                      ],
                    ),
                    Text(
                      task.userNames.join(', '),
                      style: TextStyle(
                        color: surfaces.textSecondary,
                        fontSize: 13,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),

                    if (taskProvider.odooMajorVersion >= 19) ...[
                      if (task.dateDeadline != null &&
                          task.dateDeadline!.isNotEmpty)
                        Column(
                          children: [
                            SizedBox(height: 10),
                            Row(
                              children: [
                                task.dateDeadline!.isNotEmpty
                                    ? HugeIcon(
                                        icon: HugeIcons.strokeRoundedCalendar03,
                                        size: 18,
                                        color: surfaces.textSecondary,
                                      )
                                    : SizedBox(),
                                SizedBox(width: 5),

                                Text(
                                  "Deadline",
                                  style: TextStyle(
                                    color: surfaces.textSecondary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    taskDetailsProvider.deadlineAgo(
                                      task.dateDeadline ?? "",
                                    ),
                                    style: TextStyle(
                                      color: isDarkmode
                                          ? surfaces.textSecondary
                                          : taskDetailsProvider.deadline(
                                              task.dateDeadline!,
                                            ),
                                      fontSize: 13,
                                      fontWeight: taskDetailsProvider.isUrgent
                                          ? FontWeight.bold
                                          : FontWeight.w300,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 10),
                          ],
                        ),
                    ],

                    // Star counts differ by server version: 16/18 show a
                    // single star for the low priorities, 19 shows three.
                    _PriorityStars(
                      total: _starCount(
                        taskProvider.odooMajorVersion,
                        task.priority,
                      ),
                      filled: _filledStarCount(task.priority),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

/// The round check that marks a task done, as Odoo's own to-do list shows
/// it: an outline while the task is open, filled green once it is finished.
///
/// Stateful only to hold the in-flight flag — the tap writes to the server,
/// and a second tap arriving before the first has answered would send a
/// contradicting write.
class _DoneToggle extends StatefulWidget {
  final TaskModel task;
  final bool isDarkmode;

  const _DoneToggle({required this.task, required this.isDarkmode});

  @override
  State<_DoneToggle> createState() => _DoneToggleState();
}

class _DoneToggleState extends State<_DoneToggle> {
  bool _busy = false;

  Future<void> _toggle() async {
    if (_busy) return;
    setState(() => _busy = true);

    final done = !widget.task.isDone;
    final ok = await context.read<TaskProvider>().setTaskDone(
      widget.task.id,
      done,
    );

    if (!mounted) return;
    setState(() => _busy = false);

    if (!ok) {
      CustomSnackbar.showError(
        context,
        done ? 'Could not mark the task done' : 'Could not reopen the task',
      );
      return;
    }

    // The list row and the dashboard's Completed/Pending counts both move
    // with this, so both are re-read. Silently: the card already shows its
    // new state, so the list must not flash to shimmer for the re-read.
    await refreshTaskViews(context, silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final done = widget.task.isDone;
    final colours = StatusColors.of(context);

    return IconButton(
      onPressed: _busy ? null : _toggle,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      tooltip: done ? 'Mark as not done' : 'Mark as done',
      icon: _busy
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colours.successIcon,
              ),
            )
          : Icon(
              done ? Icons.check_circle : Icons.check_circle_outline,
              size: 22,
              color: done
                  ? colours.successIcon
                  : context.surfaces.textSecondary,
            ),
    );
  }
}

/// How many stars this priority renders, which differs by server version:
/// Odoo 19 shows a three-star scale for every priority, older servers show a
/// single star for the two lowest.
int _starCount(int odooMajorVersion, String? priority) {
  // One star per value above "Low", taken from the selection Odoo defines
  // for this release. Compared as a string against "19" before, which never
  // matched until the version had been fetched and parsed into exactly
  // that — and never at all on an Odoo Online server, whose version reads
  // `saas~17.4+e`.
  return OdooVersion.priorityStars(odooMajorVersion);
}

/// How many of those stars are filled in.
int _filledStarCount(String? priority) {
  switch (priority) {
    case "1":
      return 1;
    case "2":
      return 2;
    case "3":
      return 3;
    default:
      return 0;
  }
}

/// A priority star row (§1/§16): the filled colour is
/// [AppTheme.priorityStarColor], so priority reads the same on the list card,
/// the detail screen and the task form.
class _PriorityStars extends StatelessWidget {
  final int total;
  final int filled;

  const _PriorityStars({required this.total, required this.filled});

  @override
  Widget build(BuildContext context) {
    const warning = AppTheme.priorityStarColor;
    // An unfilled star is an outline, not text: iconMuted keeps it readable
    // on the dark card without competing with the filled ones.
    final empty = context.surfaces.iconMuted;

    return Row(
      children: List.generate(total, (index) {
        final isFilled = index < filled;
        return Icon(
          isFilled ? Icons.star_rounded : Icons.star_border_rounded,
          color: isFilled ? warning : empty,
          size: 22,
        );
      }),
    );
  }
}
