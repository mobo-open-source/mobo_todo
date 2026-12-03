import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/features/activity%20screen/provider/activity_provider.dart';
import 'package:mobo_todo/features/activity%20screen/provider/activity_views.dart';
import 'package:mobo_todo/features/activity%20screen/provider/old_acitivity_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:provider/provider.dart';

/// Records that its fetch was asked for. The fetch itself needs a live Odoo
/// session, which a unit test has no business standing up; what matters
/// here is only that every view gets told to refresh.
class _SpyActivityProvider extends ActivityProvider {
  int fetchCalls = 0;
  bool? lastSilent;

  @override
  Future<void> fetchActivities({bool silent = false}) async {
    fetchCalls++;
    lastSilent = silent;
  }
}

class _SpyTaskProvider extends TaskProvider {
  int fetchCalls = 0;
  bool? lastSilent;

  @override
  Future<void> fetchTasks({bool silent = false}) async {
    fetchCalls++;
    lastSilent = silent;
  }
}

void main() {
  group('refreshActivityViews', () {
    late _SpyActivityProvider activityProvider;
    late _SpyTaskProvider taskProvider;
    late OldAcitivityProvider perTaskProvider;
    late BuildContext capturedContext;

    Future<void> pump(WidgetTester tester) async {
      activityProvider = _SpyActivityProvider();
      taskProvider = _SpyTaskProvider();
      perTaskProvider = OldAcitivityProvider();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<ActivityProvider>.value(
              value: activityProvider,
            ),
            ChangeNotifierProvider<TaskProvider>.value(value: taskProvider),
            ChangeNotifierProvider<OldAcitivityProvider>.value(
              value: perTaskProvider,
            ),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                capturedContext = context;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
    }

    testWidgets('refreshes the Activity tab and the task list together', (
      tester,
    ) async {
      // An activity is shown in three places backed by three separate
      // copies of the data. Refreshing only the one whose provider did the
      // work is what left an activity scheduled from a task missing from
      // the Activity tab, and one completed in the Activity tab still shown
      // as pending on the task list.
      await pump(tester);

      await refreshActivityViews(capturedContext);

      expect(activityProvider.fetchCalls, 1);
      expect(taskProvider.fetchCalls, 1);
    });

    testWidgets('refreshes silently, so neither list turns into shimmer', (
      tester,
    ) async {
      await pump(tester);

      await refreshActivityViews(capturedContext);

      expect(activityProvider.lastSilent, isTrue);
      expect(taskProvider.lastSilent, isTrue);
    });

    testWidgets('drops the cached counts the task-card badges read', (
      tester,
    ) async {
      await pump(tester);
      final before = perTaskProvider.countRevision;

      await refreshActivityViews(capturedContext);

      // The badge on each task card reloads when this changes; without it
      // the badge keeps showing a count that is no longer true.
      expect(perTaskProvider.countRevision, greaterThan(before));
    });

    testWidgets('a null context is a no-op rather than a crash', (
      tester,
    ) async {
      await pump(tester);
      await expectLater(refreshActivityViews(null), completes);
      expect(activityProvider.fetchCalls, 0);
    });
  });
}
