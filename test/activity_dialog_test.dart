import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:mobo_todo/features/activity%20screen/model/activity_model.dart';
import 'package:mobo_todo/features/activity%20screen/overlay/compact_activity_overlay.dart';
import 'package:mobo_todo/features/activity%20screen/provider/old_acitivity_provider.dart';
import 'package:mobo_todo/shared/widgets/dialogs/common_dialog.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_dialog_actions.dart';
import 'package:provider/provider.dart';

/// Serves a fixed list and records the calls instead of reaching a server.
/// [gate], when set, holds an action in flight so a test can tap again while
/// it is pending.
class _FakeProvider extends OldAcitivityProvider {
  _FakeProvider(this.items);

  final List<ActivityModel> items;
  final List<int> done = [];
  final List<int> deleted = [];
  Completer<void>? gate;
  bool succeed = true;

  @override
  List<ActivityModel> get activities => items;

  @override
  Future<void> fetchActivities({
    required int resId,
    required String resModel,
  }) async {}

  @override
  Future<bool> markActivityDone({
    required int activityId,
    required int resId,
    required String resModel,
    BuildContext? context,
  }) async {
    done.add(activityId);
    await gate?.future;
    return succeed;
  }

  @override
  Future<bool> deleteActivity({
    required int activityId,
    required int resId,
    required String resModel,
    BuildContext? context,
  }) async {
    deleted.add(activityId);
    await gate?.future;
    return succeed;
  }
}

ActivityModel _activity({
  int id = 5,
  List<dynamic>? type,
  String summary = '',
  String note = '',
  String deadline = '2030-10-03',
  String state = 'planned',
  List<dynamic>? user,
}) => ActivityModel(
  id: id,
  activityTypeId: type ?? [1, 'Call'],
  summary: summary,
  resName: 'Change left screen cable',
  note: note,
  dateDeadline: deadline,
  userId: user ?? [2, 'Mitchell Admin'],
  state: state,
  createDate: '2026-01-01',
  writeDate: '2026-01-01',
);

String _day(int offsetFromToday) => DateFormat(
  'yyyy-MM-dd',
).format(DateTime.now().add(Duration(days: offsetFromToday)));

int _changed = 0;

/// Opens the dialog the way the app does, from a button on a page.
Future<_FakeProvider> _openDialog(
  WidgetTester tester,
  List<ActivityModel> activities, {
  Completer<void>? gate,
  bool succeed = true,
  bool isDark = false,
}) async {
  tester.view.physicalSize = const Size(460, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  _changed = 0;
  final provider = _FakeProvider(activities)
    ..gate = gate
    ..succeed = succeed;
  await tester.pumpWidget(
    ChangeNotifierProvider<OldAcitivityProvider>.value(
      value: provider,
      child: MaterialApp(
        theme: isDark ? ThemeData.dark() : ThemeData.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () =>
                    CompactActivityOverlayHelper.showActivityOverlay(
                      context: context,
                      resId: 7,
                      resModel: 'project.task',
                      recordName: 'Change left screen cable',
                      onActivityChanged: () => _changed++,
                    ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return provider;
}

Finder _inDialog(Finder f) =>
    find.descendant(of: find.byType(CompactActivityOverlay), matching: f);

void main() {
  group('header', () {
    testWidgets('names the dialog and the record, with + and close', (
      tester,
    ) async {
      await _openDialog(tester, [_activity()]);

      expect(find.text('Activities'), findsOneWidget);
      expect(find.text('Change left screen cable'), findsOneWidget);
      expect(_inDialog(find.byType(IconButton)), findsNWidgets(2));
    });

    testWidgets('the + button sits on a visible disc, not white on white', (
      tester,
    ) async {
      await _openDialog(tester, [_activity()]);

      final add = tester.widget<IconButton>(
        _inDialog(find.byType(IconButton)).first,
      );
      final background = add.style?.backgroundColor?.resolve({});
      expect(background, isNotNull);
      expect(background, isNot(Colors.white));
    });
  });

  group('the card', () {
    testWidgets('leads with the type, then assignee, then due date', (
      tester,
    ) async {
      await _openDialog(tester, [_activity()]);

      expect(find.text('Call'), findsOneWidget);
      expect(find.text('Mitchell Admin'), findsOneWidget);
      expect(find.text('03 Oct 2030'), findsOneWidget);

      final typeY = tester.getTopLeft(find.text('Call')).dy;
      final assigneeY = tester.getTopLeft(find.text('Mitchell Admin')).dy;
      final dateY = tester.getTopLeft(find.text('03 Oct 2030')).dy;
      expect(typeY, lessThan(assigneeY));
      expect(assigneeY, lessThan(dateY));
    });

    testWidgets('shows the state as a pill on the type row', (tester) async {
      await _openDialog(tester, [_activity()]);

      expect(find.text('Planned'), findsOneWidget);
      expect(
        tester.getCenter(find.text('Planned')).dy,
        closeTo(tester.getCenter(find.text('Call')).dy, 8),
      );
      expect(
        tester.getCenter(find.text('Planned')).dx,
        greaterThan(tester.getCenter(find.text('Call')).dx),
      );
    });

    testWidgets('the pill is worded from the state the server sent', (
      tester,
    ) async {
      // A deadline far in the future but a server state of "overdue": the
      // server's word wins, as it does on the Activity tab.
      await _openDialog(tester, [
        _activity(state: 'overdue', deadline: '2030-10-03'),
      ]);

      expect(find.text('Overdue'), findsOneWidget);
      expect(find.text('Planned'), findsNothing);
    });

    testWidgets('without a server state, an activity due today is Today', (
      tester,
    ) async {
      // Used to read "Overdue": the date parses to midnight, which is
      // always before the current time.
      await _openDialog(tester, [_activity(state: '', deadline: _day(0))]);

      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Overdue'), findsNothing);
    });

    testWidgets('without a server state, tomorrow and yesterday are right', (
      tester,
    ) async {
      await _openDialog(tester, [
        _activity(id: 1, state: '', deadline: _day(1)),
        _activity(id: 2, state: '', deadline: _day(-1)),
        _activity(id: 3, state: '', deadline: _day(5)),
      ]);

      expect(find.text('Tomorrow'), findsOneWidget);
      expect(find.text('Overdue'), findsOneWidget);
      expect(find.text('Planned'), findsOneWidget);
    });

    testWidgets('keeps the summary and the note', (tester) async {
      await _openDialog(tester, [
        _activity(summary: 'Ring the supplier', note: '<p>Ask about stock</p>'),
      ]);

      expect(find.text('Ring the supplier'), findsOneWidget);
      expect(find.textContaining('Ask about stock'), findsOneWidget);
    });

    testWidgets('a summary of "false" or blank is not shown', (tester) async {
      await _openDialog(tester, [
        _activity(id: 1, summary: 'false'),
        _activity(id: 2, summary: '   '),
      ]);

      expect(find.text('false'), findsNothing);
    });

    testWidgets('an unparseable due date does not throw', (tester) async {
      await _openDialog(tester, [_activity(deadline: 'not-a-date', state: '')]);

      expect(tester.takeException(), isNull);
      expect(find.text('—'), findsOneWidget);
    });

    testWidgets('a type or assignee with no name does not throw', (
      tester,
    ) async {
      await _openDialog(tester, [
        _activity(type: [1], user: const []),
      ]);

      expect(tester.takeException(), isNull);
      expect(find.text('Activity'), findsOneWidget);
      expect(find.text('Unassigned'), findsOneWidget);
    });

    testWidgets('the two bare icon buttons are gone', (tester) async {
      await _openDialog(tester, [_activity()]);

      expect(find.byTooltip('Mark as Done'), findsNothing);
      expect(find.byTooltip('Delete'), findsNothing);
    });

    testWidgets('draws in dark mode', (tester) async {
      await _openDialog(tester, [_activity()], isDark: true);

      expect(tester.takeException(), isNull);
      expect(find.text('Planned'), findsOneWidget);
    });

    testWidgets('one card per activity', (tester) async {
      await _openDialog(tester, [
        _activity(id: 1, type: [1, 'Call']),
        _activity(id: 2, type: [2, 'Email']),
      ]);

      expect(
        find.widgetWithText(ElevatedButton, 'Mark as Done'),
        findsNWidgets(2),
      );
      expect(find.text('Email'), findsOneWidget);
    });
  });

  group('Delete / Mark as Done', () {
    testWidgets('Delete (outlined) sits left of Mark as Done (filled)', (
      tester,
    ) async {
      await _openDialog(tester, [_activity()]);

      expect(find.widgetWithText(OutlinedButton, 'Delete'), findsOneWidget);
      expect(
        find.widgetWithText(ElevatedButton, 'Mark as Done'),
        findsOneWidget,
      );
      expect(
        tester.getCenter(find.text('Delete')).dx,
        lessThan(tester.getCenter(find.text('Mark as Done')).dx),
      );
    });

    testWidgets('Mark as Done completes it, refreshes the parent, closes', (
      tester,
    ) async {
      final provider = await _openDialog(tester, [_activity(id: 42)]);

      await tester.tap(find.text('Mark as Done'));
      await tester.pumpAndSettle();

      expect(provider.done, [42]);
      expect(provider.deleted, isEmpty);
      expect(_changed, 1, reason: 'the task list behind must refresh');
      expect(find.byType(CompactActivityOverlay), findsNothing);
    });

    testWidgets('a failed Mark as Done leaves the dialog open and usable', (
      tester,
    ) async {
      final provider = await _openDialog(tester, [
        _activity(id: 42),
      ], succeed: false);

      await tester.tap(find.text('Mark as Done'));
      await tester.pumpAndSettle();

      expect(find.byType(CompactActivityOverlay), findsOneWidget);
      expect(_changed, 0);

      // Not left locked: a retry goes through.
      await tester.tap(find.text('Mark as Done'));
      await tester.pumpAndSettle();
      expect(provider.done, [42, 42]);
    });

    testWidgets('the footer is the app-wide shared pair', (tester) async {
      await _openDialog(tester, [_activity()]);

      expect(_inDialog(find.byType(MoboDialogActions)), findsOneWidget);
    });

    testWidgets('Delete asks first, and does nothing if declined', (
      tester,
    ) async {
      final provider = await _openDialog(tester, [_activity(id: 42)]);

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Delete Activity'), findsOneWidget);
      expect(
        find.byType(CommonDialog),
        findsOneWidget,
        reason: 'the same confirmation dialog the rest of the app uses',
      );
      expect(provider.deleted, isEmpty, reason: 'nothing sent before confirm');

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(provider.deleted, isEmpty);
      expect(find.byType(CompactActivityOverlay), findsOneWidget);
    });

    testWidgets(
      'the delete confirmation shows an alert, not a trash can, in the brand colour',
      (tester) async {
        await _openDialog(tester, [_activity()]);

        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        final icon = tester.widget<HugeIcon>(
          find.descendant(
            of: find.byType(CommonDialog),
            matching: find.byType(HugeIcon),
          ),
        );
        expect(
          icon.icon,
          HugeIcons.strokeRoundedAlert02,
          reason: 'the shared centred alert icon, as in the other confirm dialogs',
        );

        final confirm = tester.widget<ElevatedButton>(
          find.descendant(
            of: find.byType(CommonDialog),
            matching: find.byType(ElevatedButton),
          ),
        );
        expect(
          confirm.style?.backgroundColor?.resolve({}),
          ThemeData.light().primaryColor,
          reason: 'the primary colour, not the error red',
        );
      },
    );

    testWidgets('Delete removes the activity once confirmed', (tester) async {
      final provider = await _openDialog(tester, [_activity(id: 42)]);

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(CommonDialog),
          matching: find.text('Delete'),
        ),
      );
      await tester.pumpAndSettle();

      expect(provider.deleted, [42]);
      expect(provider.done, isEmpty);
      expect(_changed, 1);
      expect(find.byType(CompactActivityOverlay), findsNothing);
    });

    testWidgets('while one is in flight every button is locked', (
      tester,
    ) async {
      final gate = Completer<void>();
      final provider = await _openDialog(tester, [
        _activity(id: 1, type: [1, 'Call']),
        _activity(id: 2, type: [2, 'Email']),
      ], gate: gate);

      await tester.tap(find.text('Mark as Done').first);
      await tester.pump();

      // The overlay hides itself behind a modal loading dialog for the whole
      // request, so neither card's buttons can be reached a second time.
      expect(find.text('Marking as done...'), findsOneWidget);
      expect(find.text('Mark as Done'), findsNothing);
      expect(find.text('Delete'), findsNothing);

      expect(provider.done, [1], reason: 'not sent twice, nor for card two');
      expect(provider.deleted, isEmpty);

      gate.complete();
      await tester.pumpAndSettle();
    });
  });

  group('empty and loading', () {
    testWidgets('an empty record offers to create the first activity', (
      tester,
    ) async {
      await _openDialog(tester, const []);

      expect(find.text('No activities found'), findsOneWidget);
      expect(find.text('Create Activity'), findsOneWidget);
    });
  });
}
