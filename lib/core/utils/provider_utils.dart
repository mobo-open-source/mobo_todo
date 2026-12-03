import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../features/activity screen/provider/activity_provider.dart';
import '../../features/activity screen/provider/old_acitivity_provider.dart';
import '../../features/addTask screen/provider/add_task_provider.dart';
import '../../features/addTask screen/provider/tag_provider.dart';
import '../../features/dashboard screen/provider/dash_board_provider.dart';
import '../../features/profile/providers/profile_provider.dart';
import '../../features/task screen/provider/task_provider.dart';

/// Resets every provider that holds account-specific state.
///
/// Call this whenever the active account changes — signing in, adding an
/// account, or switching between them — so one account's tasks, counts,
/// profile and activities can't be shown under another's session.
///
/// Two things this deliberately does differently from the version it
/// replaced:
///
/// * **It no longer touches `HomeTabProvider`.** That provider was never
///   registered in `main()`, so reading it threw `ProviderNotFoundException`
///   on every call. The exception was swallowed by a blanket `catch`, which
///   hid the fact that the line did nothing — and would have silently
///   skipped every reset after it if anyone had reordered the list. The tab
///   index lives on [DashBoardProvider.selectedScreen], which is reset
///   below.
/// * **Each reset is isolated.** One provider failing no longer prevents the
///   rest from being cleared, which is the difference between a clean switch
///   and a half-cleared one showing a mix of two accounts.
void resetAllAppProviders(BuildContext context) {
  void safely(String what, void Function() reset) {
    try {
      reset();
    } catch (_) {
      // Swallowed so the remaining providers are still reset.
    }
  }

  safely('ProfileProvider', () => context.read<ProfileProvider>().resetState());
  // Also returns the bottom navigation to the Dashboard tab.
  safely(
    'DashBoardProvider',
    () => context.read<DashBoardProvider>().clearProvider(),
  );
  safely('TaskProvider', () {
    final taskProvider = context.read<TaskProvider>();
    taskProvider.clearProvider();
    // Re-read straight away rather than waiting for the new account's first
    // task fetch: until it is known, the task form and cards cannot tell
    // which shape of `project.task` this server has.
    taskProvider.loadOdooVersion();
  });
  safely(
    'AddTaskProvider',
    () => context.read<AddTaskProvider>().clearProvider(),
  );
  safely('TagProvider', () => context.read<TagProvider>().clearProvider());
  safely(
    'ActivityProvider',
    () => context.read<ActivityProvider>().clearProvider(),
  );
  safely(
    'OldAcitivityProvider',
    () => context.read<OldAcitivityProvider>().clearProvider(),
  );
}
