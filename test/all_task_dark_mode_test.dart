import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/theme/app_surfaces.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/core/widget/task_widget.dart';
import 'package:mobo_todo/features/activity%20screen/provider/old_acitivity_provider.dart';
import 'package:mobo_todo/features/task%20screen/model/Task_model.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_details_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:mobo_todo/shared/widgets/filters/active_filters_badge.dart';
import 'package:mobo_todo/shared/widgets/search/mobo_search_filter_bar.dart';
import 'package:provider/provider.dart';

/// The All Task tab used to paint its cards, search field and pills from
/// neutral `Colors.grey[…]` values. The dark scaffold is a blue-tinted
/// `#181A20` (now neutral `#1C1C1C`), so those greys read as a different, muddier family sitting on
/// it, and a few foregrounds (the empty-state title, the filter pill's text)
/// were chosen for a light page. These pin the surfaces to the app's own
/// `AppSurfaces` tokens so they cannot drift back.

class _FakeTaskProvider extends TaskProvider {
  @override
  Future<void> fetchTasks({bool silent = false}) async {}
}

TaskModel _task() => TaskModel(
  id: 7,
  name: 'Change left screen cable',
  activityIds: const [],
  tagIds: const [],
  userIds: const [],
  userNames: const ['Mitchell Admin'],
  priority: '0',
);

ThemeData _theme(bool dark) =>
    (dark ? AppTheme.darkTheme : AppTheme.lightTheme)
    // InkSparkle needs a compiled shader the test binding cannot load.
    .copyWith(splashFactory: InkRipple.splashFactory);

Future<void> _pump(WidgetTester tester, {required bool dark}) async {
  final provider = _FakeTaskProvider()..debugMarkLoadCompleted();
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<TaskProvider>.value(value: provider),
        ChangeNotifierProvider(create: (_) => TaskDetailsProvider()),
        ChangeNotifierProvider(create: (_) => OldAcitivityProvider()),
      ],
      child: MaterialApp(
        theme: _theme(dark),
        home: Scaffold(
          body: TasksListCard(
            task: _task(),
            screenHeight: 800,
            isDarkmode: dark,
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

BoxDecoration _cardDecoration(WidgetTester tester) {
  final card = tester.widget<Container>(
    find
        .descendant(
          of: find.byType(TasksListCard),
          matching: find.byType(Container),
        )
        .first,
  );
  return card.decoration! as BoxDecoration;
}

void main() {
  for (final dark in [true, false]) {
    final surfaces = dark ? AppSurfaces.dark : AppSurfaces.light;
    final mode = dark ? 'dark' : 'light';

    group('task card in $mode mode', () {
      testWidgets('sits on the card surface with the token border', (
        tester,
      ) async {
        await _pump(tester, dark: dark);

        final decoration = _cardDecoration(tester);
        expect(decoration.color, surfaces.card);
        expect((decoration.border! as Border).top.color, surfaces.border);
      });

      testWidgets('title is brand-coloured, assignees use the text token', (
        tester,
      ) async {
        await _pump(tester, dark: dark);

        final title = tester.widget<Text>(
          find.text('Change left screen cable'),
        );
        final assignee = tester.widget<Text>(find.text('Mitchell Admin'));
        expect(title.style!.color, surfaces.accent);
        expect(assignee.style!.color, surfaces.textSecondary);
      });
    });
  }

  group('filter pills', () {
    testWidgets('the group-by pill is the inverse of the mode, readable', (
      tester,
    ) async {
      final surfaces = AppSurfaces.dark;
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme(true),
          home: const Scaffold(body: GroupByPill(label: 'Assignees')),
        ),
      );

      final pill = tester.widget<Container>(
        find
            .ancestor(
              of: find.text('Assignees'),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(
        (pill.decoration! as BoxDecoration).color,
        surfaces.inverseSurface,
      );
      expect(
        tester.widget<Text>(find.text('Assignees')).style!.color,
        surfaces.onInverseSurface,
      );
    });
  });

  group('search bar in dark mode', () {
    testWidgets('the field and the filter button share the card surface', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme(true),
          home: Scaffold(
            body: MoboSearchFilterBar(title: 'Task', onFilterPressed: () {}),
          ),
        ),
      );
      await tester.pump();

      final onCard = tester.widgetList<Container>(find.byType(Container)).where(
        (c) {
          final d = c.decoration;
          return d is BoxDecoration && d.color == AppSurfaces.dark.card;
        },
      );
      // The text field and the 48x48 filter button.
      expect(onCard.length, 2);
      expect(tester.takeException(), isNull);
    });
  });
}
