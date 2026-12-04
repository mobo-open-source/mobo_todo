import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/theme/description_typography.dart';
import 'package:mobo_todo/features/task%20screen/model/Task_model.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_details_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:mobo_todo/features/task%20screen/screens/task_detail_screen.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_html_editor.dart';
import 'package:provider/provider.dart';

/// One description, rendered by both engines.
const _description =
    '<h1>A heading</h1>'
    '<p>Body text that runs on for a little while.</p>'
    '<h2>Another heading</h2>'
    '<ul><li>First item</li><li>Second item</li></ul>';

const _delegates = [
  FlutterQuillLocalizations.delegate,
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];

/// The style actually painted for [text], wherever it sits in the tree.
///
/// Styles are merged down the span tree: a leaf often carries only what it
/// overrides, with the size and colour inherited from an ancestor span, so
/// reading a leaf's own `style` alone reports a null font size.
TextStyle? _styleOf(WidgetTester tester, String text) {
  for (final richText in tester.widgetList<RichText>(find.byType(RichText))) {
    TextStyle? found;

    void visit(InlineSpan span, TextStyle? inherited) {
      if (found != null) return;
      if (span is! TextSpan) return;

      final effective = span.style == null
          ? inherited
          : (inherited?.merge(span.style) ?? span.style);

      if (span.text != null && span.text!.contains(text)) {
        found = effective;
        return;
      }
      for (final child in span.children ?? const <InlineSpan>[]) {
        visit(child, effective);
      }
    }

    visit(richText.text, richText.text.style);
    if (found != null) return found;
  }
  return null;
}

Future<void> _pumpDetail(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(400, 2000));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => TaskProvider()),
        ChangeNotifierProvider(create: (_) => TaskDetailsProvider()),
      ],
      child: MaterialApp(
        home: TaskDetailScreen(
          task: TaskModel(
            id: 1,
            name: 'A task',
            description: _description,
            activityIds: const [],
            tagIds: const [],
            userIds: const [],
            userNames: const ['Mitchell Admin'],
            priority: '0',
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> _pumpEditor(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(400, 2000));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  final controller = MoboHtmlEditorController(initialHtml: _description);
  addTearDown(controller.dispose);

  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: _delegates,
      home: Scaffold(body: MoboHtmlEditor(controller: controller, height: 600)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('a description reads the same in the detail screen and the form', () {
    testWidgets('body text is the same size', (tester) async {
      await _pumpDetail(tester);
      final detail = _styleOf(tester, 'Body text that runs on');

      await _pumpEditor(tester);
      final editor = _styleOf(tester, 'Body text that runs on');

      expect(detail?.fontSize, DescriptionTypography.bodySize);
      expect(
        editor?.fontSize,
        detail?.fontSize,
        reason: 'the same paragraph must not change size when opened to edit',
      );
    });

    testWidgets('a heading is the same size and weight', (tester) async {
      await _pumpDetail(tester);
      final detail = _styleOf(tester, 'A heading');

      await _pumpEditor(tester);
      final editor = _styleOf(tester, 'A heading');

      expect(detail?.fontSize, DescriptionTypography.headingSizes[1]);
      expect(detail?.fontWeight, DescriptionTypography.headingWeight);
      expect(editor?.fontSize, detail?.fontSize);
      expect(editor?.fontWeight, detail?.fontWeight);
    });

    testWidgets('a second-level heading matches too', (tester) async {
      await _pumpDetail(tester);
      final detail = _styleOf(tester, 'Another heading');

      await _pumpEditor(tester);
      final editor = _styleOf(tester, 'Another heading');

      expect(detail?.fontSize, DescriptionTypography.headingSizes[2]);
      expect(editor?.fontSize, detail?.fontSize);
    });

    testWidgets('list items are the same size', (tester) async {
      await _pumpDetail(tester);
      final detail = _styleOf(tester, 'First item');

      await _pumpEditor(tester);
      final editor = _styleOf(tester, 'First item');

      expect(detail?.fontSize, DescriptionTypography.bodySize);
      expect(editor?.fontSize, detail?.fontSize);
    });
  });
}
