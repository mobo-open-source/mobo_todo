import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_html_editor.dart';

void main() {
  group('MoboHtmlEditorController', () {
    test('a blank/null initial HTML gives a blank, non-crashing document', () {
      for (final html in [null, '', '   ', '<p><br></p>']) {
        final controller = MoboHtmlEditorController(initialHtml: html);
        expect(controller.isBlank, isTrue, reason: 'for input $html');
        expect(controller.toHtml(), '');
        controller.dispose();
      }
    });

    test('round-trips simple formatted HTML through the Quill document', () {
      final controller = MoboHtmlEditorController(
        initialHtml: '<p>Hello <strong>world</strong></p>',
      );
      addTearDown(controller.dispose);

      expect(controller.isBlank, isFalse);
      expect(controller.quill.document.toPlainText().trim(), 'Hello world');

      final html = controller.toHtml();
      expect(html, contains('Hello'));
      expect(html, contains('world'));
      // Bold formatting must survive the HTML -> Delta -> HTML round trip,
      // not just the plain text.
      expect(html, anyOf(contains('<strong>'), contains('<b>')));
    });

    test(
      'malformed HTML falls back to a blank document instead of throwing',
      () {
        expect(
          () => MoboHtmlEditorController(initialHtml: '<p><<><unclosed'),
          returnsNormally,
        );
      },
    );

    test('editing the document changes what toHtml() returns', () {
      final controller = MoboHtmlEditorController(initialHtml: '<p>Start</p>');
      addTearDown(controller.dispose);

      controller.quill.document.insert(0, 'New ');
      expect(controller.quill.document.toPlainText().trim(), 'New Start');
      expect(controller.toHtml(), contains('New Start'));
    });

    test(
      'keeps adjacent paragraphs separate instead of running them together',
      () {
        // flutter_quill_delta_from_html only inserts a line break after a
        // block element when it carries an alignment/indent attribute, so a
        // plain <p> — the common case for real Odoo content — does not get
        // one by default: two adjacent paragraphs collapse into a single
        // run-on line. This is the regression this test guards.
        final controller = MoboHtmlEditorController(
          initialHtml: '<p>First paragraph.</p><p>Second paragraph.</p>',
        );
        addTearDown(controller.dispose);

        final plainText = controller.quill.document.toPlainText();
        expect(plainText, contains('First paragraph.\n'));
        expect(plainText, isNot(contains('First paragraph.Second')));
      },
    );

    test('a heading still only formats its own line, not what precedes it', () {
      final controller = MoboHtmlEditorController(
        initialHtml: '<p>Intro text.</p><h2>A heading</h2><p>More text.</p>',
      );
      addTearDown(controller.dispose);

      final doc = controller.quill.document;
      final lines = <Line>[
        for (final node in doc.root.children)
          if (node is Line)
            node
          else if (node is Block)
            for (final child in node.children)
              if (child is Line) child,
      ];

      final introLine = lines.firstWhere(
        (l) => l.toPlainText().trim() == 'Intro text.',
      );
      final headingLine = lines.firstWhere(
        (l) => l.toPlainText().trim() == 'A heading',
      );
      expect(introLine.style.attributes['header'], isNull);
      expect(headingLine.style.attributes['header']?.value, 2);
    });

    test('clear() empties the document back to blank', () {
      final controller = MoboHtmlEditorController(
        initialHtml: '<p>Something here</p>',
      );
      addTearDown(controller.dispose);

      expect(controller.isBlank, isFalse);
      controller.clear();
      expect(controller.isBlank, isTrue);
      expect(controller.toHtml(), '');
    });
  });

  group('MoboHtmlEditor', () {
    testWidgets('keeps the same focus node across rebuilds', (tester) async {
      // QuillEditor.basic builds its own FocusNode and ScrollController
      // whenever it is handed null ones. While this widget was stateless,
      // every rebuild handed the editor a fresh, unfocused node and a
      // scroll position back at the top — and the surrounding form rebuilds
      // on every provider notification, so the description lost focus
      // mid-sentence.
      final controller = MoboHtmlEditorController(initialHtml: '<p>Hi</p>');
      addTearDown(controller.dispose);

      var rebuilds = 0;
      late StateSetter rebuild;

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            FlutterQuillLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                rebuilds++;
                return MoboHtmlEditor(controller: controller);
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      FocusNode nodeOf(WidgetTester t) =>
          t.widget<QuillEditor>(find.byType(QuillEditor)).focusNode;

      final before = nodeOf(tester);

      rebuild(() {});
      await tester.pumpAndSettle();

      expect(rebuilds, greaterThan(1), reason: 'the rebuild must happen');
      expect(
        identical(nodeOf(tester), before),
        isTrue,
        reason: 'a new FocusNode on rebuild is what drops the keyboard',
      );
    });

    testWidgets('does not hold one ScrollController across rebuilds', (
      tester,
    ) async {
      // A ScrollController drives exactly one Scrollable, and the editor
      // builds its own scroll view internally. Holding one here gave two of
      // those scroll views the same controller whenever the editor's
      // element was re-inflated, and the framework failed on the reparented
      // Scrollable — "child == _child", then a duplicate GlobalKey.
      final controller = MoboHtmlEditorController(initialHtml: '<p>Hi</p>');
      addTearDown(controller.dispose);

      late StateSetter rebuild;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            FlutterQuillLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                return MoboHtmlEditor(controller: controller);
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      ScrollController scrollerOf(WidgetTester t) =>
          t.widget<QuillEditor>(find.byType(QuillEditor)).scrollController;

      final before = scrollerOf(tester);
      rebuild(() {});
      await tester.pumpAndSettle();

      expect(
        identical(scrollerOf(tester), before),
        isFalse,
        reason: 'the editor must own its scroll controller, not this widget',
      );
    });

    testWidgets('disposes the focus node it owns', (tester) async {
      final controller = MoboHtmlEditorController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            FlutterQuillLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(body: MoboHtmlEditor(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();

      final node = tester
          .widget<QuillEditor>(find.byType(QuillEditor))
          .focusNode;

      // Replacing the tree disposes the editor's state.
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      await tester.pumpAndSettle();

      // A disposed FocusNode throws when its listeners are touched.
      expect(() => node.addListener(() {}), throwsFlutterError);
    });

    testWidgets('renders a description containing images', (tester) async {
      // Odoo's own notes embed images. Those arrive as Quill "image"
      // embeds, and with no builder for them the editor threw
      // UnimplementedError while building the line, put a RenderErrorBox in
      // the text, then failed casting it — the red box that appeared where
      // the description should have been.
      final controller = MoboHtmlEditorController(
        initialHtml:
            '<p>Before</p>'
            '<p><img src="https://example.odoo.com/a.png"></p>'
            '<p>After</p>',
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            FlutterQuillLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: MoboHtmlEditor(controller: controller, height: 300),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    testWidgets('the real Odoo welcome note opens for edit', (tester) async {
      // It carries two <img> tags, so it is the case that actually failed.
      final controller = MoboHtmlEditorController(
        initialHtml: File(
          'test/fixtures/odoo_todo_welcome.html',
        ).readAsStringSync(),
      );
      addTearDown(controller.dispose);

      await tester.binding.setSurfaceSize(const Size(400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            FlutterQuillLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: MoboHtmlEditor(controller: controller, height: 400),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    testWidgets('renders the toolbar and the seeded text without crashing', (
      tester,
    ) async {
      final controller = MoboHtmlEditorController(
        initialHtml: '<p>Existing description</p>',
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            FlutterQuillLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: MoboHtmlEditor(
              controller: controller,
              placeholder: 'Add more detail',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // QuillEditor paints its content through its own text layout rather
      // than plain Text widgets, so this only asserts the tree builds and
      // settles without throwing (e.g. a missing FlutterQuillLocalizations
      // delegate throws at build time) — the content itself is covered by
      // the controller-level round-trip tests above.
      expect(tester.takeException(), isNull);
      expect(find.byType(MoboHtmlEditor), findsOneWidget);
    });
  });
}
