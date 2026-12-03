import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/utils/provider_utils.dart';
import 'package:mobo_todo/features/activity%20screen/provider/activity_provider.dart';
import 'package:mobo_todo/features/activity%20screen/provider/old_acitivity_provider.dart';
import 'package:mobo_todo/features/addTask%20screen/provider/add_task_provider.dart';
import 'package:mobo_todo/features/addTask%20screen/provider/tag_provider.dart';
import 'package:mobo_todo/features/dashboard%20screen/provider/dash_board_provider.dart';
import 'package:mobo_todo/features/profile/providers/profile_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('dashboard tab state', () {
    test('screens() moves the tab and notifies listeners', () {
      final provider = DashBoardProvider();
      var notified = 0;
      provider.addListener(() => notified++);

      provider.screens(2);

      expect(provider.selectedScreen, 2);
      expect(notified, 1, reason: 'the bottom bar must be told to rebuild');
    });

    test('clearProvider returns the tab bar to Dashboard', () {
      final provider = DashBoardProvider()
        ..screens(2)
        ..totalTaskCount = 17
        ..username = 'previous user';

      provider.clearProvider();

      expect(
        provider.selectedScreen,
        0,
        reason:
            'after an account change the tab must return to Dashboard, not '
            'stay on a tab showing the previous account',
      );
      expect(provider.totalTaskCount, 0);
      expect(provider.username, '');
    });

    test('clearProvider drops a loading state left by the old account', () {
      final provider = DashBoardProvider();
      provider.clearProvider();

      expect(
        provider.isLoading,
        isFalse,
        reason: 'a stuck shimmer would outlive the account that started it',
      );
    });
  });

  group('first-frame loading state', () {
    test('a fresh dashboard provider reports busy before any fetch', () {
      final provider = DashBoardProvider();

      // isLoading alone starts false, so a widget gating on it rendered the
      // data branch — zeroed counts — for a frame before the post-frame
      // fetch began. That is the "value, then shimmer, then value" flicker.
      expect(provider.isLoading, isFalse);
      expect(
        provider.isBusy,
        isTrue,
        reason: 'nothing has loaded yet, so there is no data to show',
      );
    });

    test('a fresh task provider reports busy before any fetch', () {
      final provider = TaskProvider();

      expect(provider.isLoading, isFalse);
      expect(provider.isBusy, isTrue);
    });

    test('clearProvider puts the dashboard back to busy', () {
      final provider = DashBoardProvider()
        ..totalTaskCount = 12
        ..clearProvider();

      expect(
        provider.isBusy,
        isTrue,
        reason:
            'after an account switch the tiles must shimmer, not show the '
            'zeros the reset just wrote',
      );
    });

    test('clearProvider puts the task list back to busy', () {
      final provider = TaskProvider()..clearProvider();

      expect(provider.isBusy, isTrue);
    });

    test('an account change bumps the epoch so tabs rebuild', () {
      final provider = DashBoardProvider();
      final before = provider.accountEpoch;

      provider.clearProvider();

      expect(provider.accountEpoch, greaterThan(before));
    });
  });

  group('resetAllAppProviders', () {
    testWidgets('clears every account-scoped provider without throwing', (
      tester,
    ) async {
      final dashboard = DashBoardProvider()..screens(2);
      final tasks = TaskProvider()..appliedFilterItem.add('Completed');

      late BuildContext captured;

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: dashboard),
            ChangeNotifierProvider.value(value: tasks),
            ChangeNotifierProvider(create: (_) => ProfileProvider()),
            ChangeNotifierProvider(create: (_) => AddTaskProvider()),
            ChangeNotifierProvider(create: (_) => TagProvider()),
            ChangeNotifierProvider(create: (_) => ActivityProvider()),
            ChangeNotifierProvider(create: (_) => OldAcitivityProvider()),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                captured = context;
                return const SizedBox();
              },
            ),
          ),
        ),
      );

      // The previous implementation read an unregistered HomeTabProvider and
      // relied on a blanket catch to hide the resulting exception.
      resetAllAppProviders(captured);
      await tester.pump();

      expect(dashboard.selectedScreen, 0);
      expect(tasks.appliedFilterItem, isEmpty);
      expect(tasks.todoList, isEmpty);
      expect(tester.takeException(), isNull);
    });
  });
}
