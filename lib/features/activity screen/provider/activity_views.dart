import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'package:mobo_todo/features/activity%20screen/provider/activity_provider.dart';
import 'package:mobo_todo/features/activity%20screen/provider/old_acitivity_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';

/// Pulls every view that shows activity data back in line with the server.
///
/// The same activity is shown in three places, each backed by its own copy
/// of the data:
///
/// - the Activity tab, from [ActivityProvider];
/// - the activity overlay on a task, from [OldAcitivityProvider];
/// - the badge on each task card, from [OldAcitivityProvider]'s cached
///   per-record counts.
///
/// Each mutation used to refresh only the one its own provider owned, so an
/// activity scheduled from a task never appeared in the Activity tab, and
/// one completed from the Activity tab left the task list still showing it
/// as pending. Neither corrected itself on a tab switch either: the tabs are
/// kept alive in an IndexedStack, so their `initState` fetch does not run
/// again.
///
/// Every activity mutation calls this instead, whichever provider performed
/// it. Mirrors `AddTaskProvider._refreshTaskViews`, which does the same for
/// the task list and the dashboard.
Future<void> refreshActivityViews(BuildContext? context) async {
  if (context == null || !context.mounted) return;

  // Cached counts first, and synchronously: dropping them is what makes the
  // task-card badges reload, and it must not be skipped if a fetch throws.
  context.read<OldAcitivityProvider>().clearAllCounts();

  final activityProvider = context.read<ActivityProvider>();
  final taskProvider = context.read<TaskProvider>();

  await Future.wait([
    // Silent: one activity changed, so the lists keep showing what they have
    // and update in place rather than flashing to shimmer.
    activityProvider.fetchActivities(silent: true),
    taskProvider.fetchTasks(silent: true),
  ]);
}
