import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/features/task%20screen/model/Task_model.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_details_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:mobo_todo/features/task%20screen/screens/task_detail_screen.dart';
import 'package:provider/provider.dart';

/// The description Odoo itself writes into every new user's first to-do,
/// taken verbatim from `project_todo/data/todo_template.xml` with the QWeb
/// placeholders filled in. Rendering the real thing is the point: it is the
/// note every user sees first, and it exercises headings, `<hr>` rules,
/// checklists, nested checklists, highlights, strikethrough and images all
/// at once.
String _welcomeNote() =>
    File('test/fixtures/odoo_todo_welcome.html').readAsStringSync();

TaskModel _taskWith(String description) => TaskModel(
  id: 1,
  name: 'Welcome note',
  description: description,
  activityIds: const [],
  tagIds: const [],
  userIds: const [],
  userNames: const ['Mitchell Admin'],
  priority: '0',
);

Future<void> _pumpDetail(WidgetTester tester, TaskModel task) async {
  await tester.binding.setSurfaceSize(const Size(400, 4000));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => TaskProvider()),
        ChangeNotifierProvider(create: (_) => TaskDetailsProvider()),
      ],
      child: MaterialApp(home: TaskDetailScreen(task: task)),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

String _renderedText(WidgetTester tester) => tester
    .widgetList<RichText>(find.byType(RichText))
    .map((rt) => rt.text.toPlainText())
    .join(' ')
    .replaceAll(RegExp(r'\s+'), ' ');

void main() {
  group('task description rendering', () {
    testWidgets('no <hr> renders as a huge empty block', (tester) async {
      // flutter_html styles <hr> as `border: Border.all()` on a childless
      // box, which lays out as a ~300px tall outlined rectangle. Odoo's
      // note puts an <hr> under every heading, so the description was
      // mostly empty space. This is that regression.
      await _pumpDetail(tester, _taskWith(_welcomeNote()));

      final oversizedEmptyBoxes = <double>[];
      for (final element in find.byType(CssBoxWidget).evaluate()) {
        final renderObject = element.renderObject;
        if (renderObject is! RenderBox || !renderObject.hasSize) continue;

        var hasText = false;
        void walk(Element e) {
          final widget = e.widget;
          if (widget is RichText &&
              widget.text.toPlainText().trim().isNotEmpty) {
            hasText = true;
          }
          e.visitChildren(walk);
        }

        element.visitChildren(walk);

        if (!hasText && renderObject.size.height > 100) {
          oversizedEmptyBoxes.add(renderObject.size.height);
        }
      }

      expect(
        oversizedEmptyBoxes,
        isEmpty,
        reason: 'empty boxes taller than 100px: $oversizedEmptyBoxes',
      );
    });

    testWidgets('checklist items show a checkbox, not a bullet or number', (
      tester,
    ) async {
      await _pumpDetail(tester, _taskWith(_welcomeNote()));

      final text = _renderedText(tester);
      expect(text, contains('Check this box to indicate it\'s done'));

      // The box is drawn as a widget (a 16px rounded outline), not left as a
      // ☐ glyph, so it renders the same whatever the device font is.
      final boxes = find.byType(Container).evaluate().where((e) {
        final decoration = (e.widget as Container).decoration;
        return decoration is BoxDecoration &&
            decoration.borderRadius == BorderRadius.circular(3) &&
            decoration.border is Border &&
            (decoration.border! as Border).top.width == 1.5;
      });
      expect(boxes, isNotEmpty, reason: 'no checklist box was drawn');
      expect(text, isNot(contains('☐')), reason: 'the raw glyph leaked through');

      // Each row must carry the checkbox glyph and nothing else. The list
      // marker renders as its own span right after the row's text, so with
      // it left on a row reads "…done •", and `list-style-type: none` turns
      // that bullet into "1." rather than removing it — flutter_html
      // resolves that through a counter-style registry with no "none"
      // entry, which falls back to decimal.
      expect(
        RegExp(r'done\s*(?:[•·]|\d+\.)').hasMatch(text),
        isFalse,
        reason: 'a checklist row still renders a list marker: $text',
      );
    });

    testWidgets('a highlighted run gets a painted background', (tester) async {
      // Odoo highlights as white text on a coloured ground. flutter_html
      // drops background-color from an inline TextStyle, so without the
      // inline-block treatment this renders white-on-white — invisible.
      await _pumpDetail(tester, _taskWith(_welcomeNote()));

      final painted = find.byType(Container).evaluate().where((e) {
        final decoration = (e.widget as Container).decoration;
        return decoration is BoxDecoration &&
            decoration.color == const Color(0xFF017E84);
      });

      expect(painted, isNotEmpty);
    });

    testWidgets('renders without throwing', (tester) async {
      await _pumpDetail(tester, _taskWith(_welcomeNote()));
      expect(tester.takeException(), isNull);
    });
  });
}
