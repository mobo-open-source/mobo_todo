import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/services/connectivity_status.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/features/addTask%20screen/provider/add_task_provider.dart';
import 'package:mobo_todo/features/addTask%20screen/provider/personal_stage_provider.dart';
import 'package:mobo_todo/features/addTask%20screen/provider/tag_provider.dart';
import 'package:mobo_todo/features/addTask%20screen/screens/add_task_screen.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_details_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_dialog_actions.dart';
import 'package:mobo_todo/shared/widgets/errors/offline_state_view.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_form_field.dart';
import 'package:provider/provider.dart';

/// Holds the save in flight until [gate] completes, so a test can look at the
/// form while it is pending. Counts the calls it receives.
class _FakeAddTaskProvider extends AddTaskProvider {
  final gate = Completer<void>();
  bool succeed = true;
  int adds = 0;
  int updates = 0;

  @override
  Future<void> fethcUsers() async {}

  @override
  Future<bool> addTask(
    BuildContext context, {
    int? id,
    required String name,
    List<int>? userId,
    List<int>? tagId,
    String? description,
    int? priority,
    String? deadline,
  }) async {
    adds++;
    await gate.future;
    return succeed;
  }

  @override
  Future<bool> updateTask(
    BuildContext context, {
    required int id,
    required String name,
    List<int>? userId,
    List<int>? tagId,
    String? description,
    String? priority,
    String? deadline,
  }) async {
    updates++;
    await gate.future;
    return succeed;
  }
}

class _FakeTaskProvider extends TaskProvider {
  @override
  Future<void> loadOdooVersion() async {}

  @override
  Future<void> fetchTasks({bool silent = false}) async {}
}

class _FakeTagProvider extends TagProvider {
  @override
  Future<void> fetchTags() async {}
}

class _FakeStageProvider extends PersonalStageProvider {
  @override
  Future<void> PersonalStages() async {}
}

void main() {
  late _FakeAddTaskProvider tasks;
  late _FakeTaskProvider taskProvider;
  late _FakeTagProvider tags;

  Future<void> openForm(WidgetTester tester, {required bool edit}) async {
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    tasks = _FakeAddTaskProvider();
    taskProvider = _FakeTaskProvider();
    tags = _FakeTagProvider();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AddTaskProvider>.value(value: tasks),
          ChangeNotifierProvider<TaskProvider>.value(value: taskProvider),
          ChangeNotifierProvider<TagProvider>.value(value: tags),
          ChangeNotifierProvider<PersonalStageProvider>.value(
            value: _FakeStageProvider(),
          ),
          ChangeNotifierProvider(create: (_) => TaskDetailsProvider()),
        ],
        child: MaterialApp(
          // The description field is a Quill editor, which looks its strings
          // up through its own delegate.
          localizationsDelegates: const [
            FlutterQuillLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          // InkSparkle needs a compiled shader the test binding cannot load.
          theme: AppTheme.darkTheme.copyWith(
            splashFactory: InkRipple.splashFactory,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => edit
                        ? AddTaskScreen(
                            isEdit: true,
                            id: 7,
                            title: 'Old title',
                            tags: const [],
                            assignees: '',
                            priority: '1',
                          )
                        : const AddTaskScreen(isEdit: false),
                  ),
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
    // The form's own fetches finish and its shimmer gives way to the fields.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  /// Not pumpAndSettle: the loading dialog animates for as long as it is up.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Finder titleField() => find.byWidgetPredicate(
    (w) => w is MoboTextField && w.label == 'Task Title',
  );

  Finder confirmButton(String label) =>
      find.widgetWithText(ElevatedButton, label);

  Future<void> changeTitle(WidgetTester tester, String text) async {
    await tester.enterText(
      find.descendant(
        of: find.byWidgetPredicate(
          (w) => w is MoboTextField && w.label == 'Task Title',
        ),
        matching: find.byType(EditableText),
      ),
      text,
    );
    await tester.pump();
  }

  Future<void> tapConfirm(WidgetTester tester, String label) async {
    await tester.ensureVisible(confirmButton(label));
    await tester.tap(confirmButton(label));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  group('Add Task — saving', () {
    testWidgets('a loading dialog covers the form and nothing in it changes', (
      tester,
    ) async {
      await openForm(tester, edit: false);
      await changeTitle(tester, 'Write report');
      taskProvider.selectedIndex = 2; // a priority the user picked

      await tapConfirm(tester, 'Add Task');

      expect(tasks.adds, 1);
      // The picked priority is not reset behind the dialog either.
      expect(taskProvider.selectedIndex, 2);
      expect(find.text('Adding task...'), findsOneWidget);

      // The form is as the user left it: same title, same button label, no
      // "Adding Task" progress state on the footer.
      expect(find.text('Write report'), findsOneWidget);
      expect(confirmButton('Add Task'), findsOneWidget);
      expect(find.text('Adding Task'), findsNothing);
      expect(
        tester
            .widget<MoboDialogActions>(find.byType(MoboDialogActions))
            .isSubmitting,
        isFalse,
      );

      tasks.gate.complete();
      await settle(tester);
    });

    testWidgets('on success the loading dialog and the form close together', (
      tester,
    ) async {
      await openForm(tester, edit: false);
      await changeTitle(tester, 'Write report');
      taskProvider.selectedIndex = 2;
      await tapConfirm(tester, 'Add Task');

      tasks.gate.complete();
      await settle(tester);

      expect(find.text('Adding task...'), findsNothing);
      expect(find.byType(AddTaskScreen), findsNothing);
      expect(find.text('New task added successfully'), findsOneWidget);
      // Forgotten for the next Add Task once the form has gone.
      expect(taskProvider.selectedIndex, -1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('on failure only the loading dialog closes, input is kept', (
      tester,
    ) async {
      await openForm(tester, edit: false);
      await changeTitle(tester, 'Write report');
      tasks.succeed = false;
      await tapConfirm(tester, 'Add Task');

      tasks.gate.complete();
      await settle(tester);

      expect(find.text('Adding task...'), findsNothing);
      // Still on the form, with what was typed, and told why.
      expect(find.byType(AddTaskScreen), findsOneWidget);
      expect(find.text('Write report'), findsOneWidget);
      expect(find.text('Task could not be added'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a second tap while saving does not send a second add', (
      tester,
    ) async {
      await openForm(tester, edit: false);
      await changeTitle(tester, 'Write report');
      await tapConfirm(tester, 'Add Task');

      await tester.tap(confirmButton('Add Task'), warnIfMissed: false);
      await tester.pump();

      expect(tasks.adds, 1);

      tasks.gate.complete();
      await settle(tester);
    });
  });

  group('Edit Task — saving', () {
    testWidgets('the same loading dialog, and the form is left alone', (
      tester,
    ) async {
      await openForm(tester, edit: true);
      await changeTitle(tester, 'New title');

      await tapConfirm(tester, 'Update Task');

      expect(tasks.updates, 1);
      expect(find.text('Updating task...'), findsOneWidget);
      expect(find.text('New title'), findsOneWidget);
      expect(find.text('Updating Task'), findsNothing);

      tasks.gate.complete();
      await settle(tester);

      expect(find.byType(AddTaskScreen), findsNothing);
      expect(find.text('Task updated successfully'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a failed update keeps the edit open', (tester) async {
      await openForm(tester, edit: true);
      await changeTitle(tester, 'New title');
      tasks.succeed = false;
      await tapConfirm(tester, 'Update Task');

      tasks.gate.complete();
      await settle(tester);

      expect(find.byType(AddTaskScreen), findsOneWidget);
      expect(find.text('New title'), findsOneWidget);
      expect(find.text('Task update failed'), findsOneWidget);
    });
  });

  group('Add Task — offline', () {
    setUp(() => addTearDown(ConnectivityStatus.instance.reset));

    testWidgets('the form gives way to the offline view, and comes back '
        'with what was typed', (tester) async {
      await openForm(tester, edit: false);
      await changeTitle(tester, 'Write report');
      expect(titleField(), findsOneWidget);

      ConnectivityStatus.instance.reportNetworkFailure();
      await settle(tester);

      // Nothing of the form is shown, and there is nothing to save to.
      expect(find.byType(OfflineStateView), findsOneWidget);
      expect(titleField(), findsNothing);
      expect(find.text('Write report'), findsNothing);
      expect(confirmButton('Add Task'), findsNothing);

      ConnectivityStatus.instance.reportReachable();
      await settle(tester);

      expect(find.byType(OfflineStateView), findsNothing);
      expect(titleField(), findsOneWidget);
      // The controller lives in the screen's State, so the input survived.
      expect(find.text('Write report'), findsOneWidget);
      expect(confirmButton('Add Task'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an edit form is hidden the same way', (tester) async {
      await openForm(tester, edit: true);

      ConnectivityStatus.instance.reportNetworkFailure();
      await settle(tester);

      expect(find.byType(OfflineStateView), findsOneWidget);
      expect(find.text('Old title'), findsNothing);
      expect(find.widgetWithText(ElevatedButton, 'Update Task'), findsNothing);
    });
  });
}
