import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/widget/task_widget.dart';
import 'package:mobo_todo/features/activity%20screen/provider/old_acitivity_provider.dart';
import 'package:mobo_todo/features/dashboard%20screen/provider/dash_board_provider.dart';
import 'package:mobo_todo/features/task%20screen/model/Task_model.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_details_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:provider/provider.dart';

/// Records the call instead of reaching a server.
class _SpyTaskProvider extends TaskProvider {
  final List<(int, bool)> calls = [];
  bool succeed = true;

  @override
  Future<bool> setTaskDone(int taskId, bool done) async {
    calls.add((taskId, done));
    return succeed;
  }

  @override
  Future<void> fetchTasks({bool silent = false}) async {}
}

/// The refresh that follows a successful toggle reaches the dashboard too;
/// stubbed so the test is not waiting on real requests.
class _SpyDashboardProvider extends DashBoardProvider {
  @override
  Future<void> loadDashboard(BuildContext context) async {}
}

TaskModel _task({bool isDone = false}) => TaskModel(
  id: 7,
  name: 'Change left screen cable',
  activityIds: const [],
  tagIds: const [],
  userIds: const [],
  userNames: const ['Mitchell Admin'],
  priority: '0',
  isDone: isDone,
);

Future<_SpyTaskProvider> _pumpCard(
  WidgetTester tester, {
  bool isDone = false,
}) async {
  final spy = _SpyTaskProvider()
    // The card shows its shimmer until a fetch has completed.
    ..debugMarkLoadCompleted();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<TaskProvider>.value(value: spy),
        ChangeNotifierProvider(create: (_) => TaskDetailsProvider()),
        ChangeNotifierProvider<DashBoardProvider>(
          create: (_) => _SpyDashboardProvider(),
        ),
        // The card's activity badge reads this one.
        ChangeNotifierProvider(create: (_) => OldAcitivityProvider()),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: TasksListCard(
            task: _task(isDone: isDone),
            screenHeight: 800,
            isDarkmode: false,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return spy;
}

void main() {
  group('mark as done on the task card', () {
    testWidgets('an open task offers an empty check', (tester) async {
      await _pumpCard(tester);

      expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNothing);
    });

    testWidgets('a finished task shows a filled one', (tester) async {
      await _pumpCard(tester, isDone: true);

      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline), findsNothing);
    });

    testWidgets('a finished task reads as finished', (tester) async {
      await _pumpCard(tester, isDone: true);

      // The filled check is the done marker; the title keeps its normal
      // style rather than being struck through.
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline), findsNothing);
    });

    testWidgets('tapping the check asks the server to close the task', (
      tester,
    ) async {
      final spy = await _pumpCard(tester);

      await tester.tap(find.byIcon(Icons.check_circle_outline));
      await tester.pump();

      expect(spy.calls, [(7, true)]);
    });

    testWidgets('tapping a finished task reopens it', (tester) async {
      final spy = await _pumpCard(tester, isDone: true);

      await tester.tap(find.byIcon(Icons.check_circle));
      await tester.pump();

      expect(spy.calls, [(7, false)]);
    });
  });
}
