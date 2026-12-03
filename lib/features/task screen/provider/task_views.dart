import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'package:mobo_todo/features/dashboard%20screen/provider/dash_board_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';

/// Pulls the task list and the dashboard back in line with the server.
///
/// Anything that changes a `project.task` changes both: the list row and the
/// counts on the dashboard, including its Completed and Pending tiles.
/// Described once here rather than per caller — the mirror of
/// `refreshActivityViews` for activities.
///
/// [silent] re-reads the list in place, without the shimmer, for a change the
/// list has already shown (the done toggle updates its card before this runs).
Future<void> refreshTaskViews(
  BuildContext? context, {
  bool silent = false,
}) async {
  if (context == null || !context.mounted) return;

  final taskProvider = context.read<TaskProvider>();
  final dashboardProvider = context.read<DashBoardProvider>();

  await Future.wait([
    taskProvider.fetchTasks(silent: silent),
    dashboardProvider.loadDashboard(context),
  ]);
}
