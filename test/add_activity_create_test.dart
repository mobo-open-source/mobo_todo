import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/features/activity%20screen/model/activity_type_model.dart';
import 'package:mobo_todo/features/activity%20screen/provider/activity_provider.dart';
import 'package:mobo_todo/features/activity%20screen/provider/old_acitivity_provider.dart';
import 'package:mobo_todo/features/activity%20screen/service/add_activitiy.dart';
import 'package:mobo_todo/features/addTask%20screen/model/user_model.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_dialog_actions.dart';
import 'package:provider/provider.dart';

/// Serves a fixed type and assignee, already picked, instead of reaching a
/// server.
class _FakeActivityProvider extends ActivityProvider {
  _FakeActivityProvider() {
    final type = ActivityTypeModel(id: 1, name: 'Call');
    final user = UserModel(id: 2, name: 'Mitchell Admin');
    activityType = [type];
    activityUser = [user];
    selecteActivity = type;
    selectUser = user;
  }

  @override
  Future<void> fecthActivityType() async {}

  @override
  Future<void> fethcActivityUsers() async {}
}

/// Holds the create in flight until [gate] completes, so a test can look at
/// the screen while it is pending.
class _FakeOldProvider extends OldAcitivityProvider {
  final gate = Completer<void>();
  bool succeed = true;
  int creates = 0;

  @override
  Future<bool> createActivity({
    required int resId,
    required String resModel,
    required int activityTypeId,
    required String summary,
    required String note,
    required int userId,
    required String dateDeadline,
    required BuildContext context,
  }) async {
    creates++;
    await gate.future;
    return succeed;
  }

  @override
  Future<void> fetchActivities({
    required int resId,
    required String resModel,
  }) async {}
}

class _FakeTaskProvider extends TaskProvider {
  @override
  Future<void> fetchTasks({bool silent = false}) async {}
}

void main() {
  late _FakeActivityProvider activities;
  late _FakeOldProvider old;

  Future<void> openForm(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    activities = _FakeActivityProvider();
    old = _FakeOldProvider();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<ActivityProvider>.value(value: activities),
          ChangeNotifierProvider<OldAcitivityProvider>.value(value: old),
          ChangeNotifierProvider<TaskProvider>.value(
            value: _FakeTaskProvider(),
          ),
        ],
        child: MaterialApp(
          // InkSparkle needs a compiled shader the test binding cannot load;
          // the first tap on any button throws without this.
          theme: AppTheme.darkTheme.copyWith(
            splashFactory: InkRipple.splashFactory,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog(
                  context: context,
                  builder: (_) =>
                      const AddActivityDialog(resId: 7, model: 'project.task'),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // The date is the one required field with no default.
    await tester.tap(find.text('Select date'), warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('OK'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  /// Not pumpAndSettle: the loading dialog animates for as long as it is up.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  final today = DateFormat('yyyy-MM-dd').format(DateTime.now());

  Finder createButton() => find.widgetWithText(ElevatedButton, 'Create');

  group('Add Activity — creating', () {
    testWidgets('a loading dialog covers the form and nothing in it changes', (
      tester,
    ) async {
      await openForm(tester);
      expect(find.text(today), findsOneWidget);

      await tester.tap(createButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(old.creates, 1);
      expect(find.text('Creating activity...'), findsOneWidget);

      // The form is exactly as it was: still open, values still in place,
      // and the confirm button has not turned into a "Creating" state.
      expect(find.byType(AddActivityDialog), findsOneWidget);
      expect(find.text(today), findsOneWidget);
      expect(find.text('Call'), findsOneWidget);
      expect(find.text('Mitchell Admin'), findsOneWidget);
      expect(createButton(), findsOneWidget);
      expect(find.text('Creating'), findsNothing);
      expect(
        tester
            .widget<MoboDialogActions>(find.byType(MoboDialogActions))
            .isSubmitting,
        isFalse,
      );
      // The picked type and assignee are not reset behind the dialog either.
      expect(activities.selecteActivity, isNotNull);
      expect(activities.selectUser, isNotNull);

      old.gate.complete();
      await settle(tester);
    });

    testWidgets('on success the loading dialog and the form close together', (
      tester,
    ) async {
      await openForm(tester);
      await tester.tap(createButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      old.gate.complete();
      await settle(tester);

      expect(find.text('Creating activity...'), findsNothing);
      expect(find.byType(AddActivityDialog), findsNothing);
      expect(find.text('Activity created successfully'), findsOneWidget);
      // Cleared for the next time the form opens.
      expect(activities.selecteActivity, isNull);
      expect(activities.selectUser, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('on failure only the loading dialog closes, input is kept', (
      tester,
    ) async {
      await openForm(tester);
      old.succeed = false;
      await tester.tap(createButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      old.gate.complete();
      await settle(tester);

      expect(find.text('Creating activity...'), findsNothing);
      expect(find.byType(AddActivityDialog), findsOneWidget);
      expect(find.text(today), findsOneWidget);
      expect(find.text('Call'), findsOneWidget);
      expect(
        find.text('Could not create the activity. Please try again.'),
        findsOneWidget,
      );
      expect(activities.selecteActivity, isNotNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a second tap while creating does not send a second create', (
      tester,
    ) async {
      await openForm(tester);
      await tester.tap(createButton());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // The loading dialog's barrier swallows it; the guard is the backstop.
      await tester.tap(createButton(), warnIfMissed: false);
      await tester.pump();

      expect(old.creates, 1);

      old.gate.complete();
      await settle(tester);
    });
  });
}
