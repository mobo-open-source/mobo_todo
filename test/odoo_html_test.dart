import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/utils/odoo_html.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_html_editor.dart';

void main() {
  group('OdooHtml.toEditor', () {
    test('keeps the spaces between inline elements', () {
      // Odoo pretty-prints its markup. That whitespace collapses to a
      // single space in HTML, but the Delta converter trims each source
      // line before joining, so without flattening the words run together
      // as "Select text toHighlight,strikethrough".
      const html = '''
<p>
    Select text to
    <span style="font-weight: bold;">Highlight</span>,
    <span style="font-style: italic;">strikethrough</span>
</p>''';

      final result = OdooHtml.toEditor(html);

      expect(result, isNot(contains('toHighlight')));
      expect(result, isNot(contains('Highlight,strikethrough')));
    });

    test('rewrites <font> as <span> so its styling is read', () {
      const html = '<p><font style="background-color: #017E84;">Hi</font></p>';

      final result = OdooHtml.toEditor(html);

      expect(result, isNot(contains('<font')));
      expect(result, contains('<span'));
      expect(result, contains('background-color: #017E84'));
    });

    test('normalises the style spellings Quill does not recognise', () {
      const html =
          '<p><span style="text-decoration-line: line-through; font-weight: bolder;">Hi</span></p>';

      final result = OdooHtml.toEditor(html);

      expect(result, contains('text-decoration: line-through'));
      expect(result, contains('font-weight: bold'));
      expect(result, isNot(contains('text-decoration-line')));
      expect(result, isNot(contains('bolder')));
    });

    test('unwraps a span that only sets a font size', () {
      // Odoo wraps each block's text in its body size. Left in place, that
      // wrapper swallows the formatting of everything nested inside it.
      const html =
          '<li><span style="font-size: 14px;">Text <span style="font-weight: bold;">bold</span></span></li>';

      final result = OdooHtml.toEditor(html);

      expect(result, isNot(contains('font-size')));
      expect(result, contains('font-weight: bold'));
      expect(result, contains('bold'));
    });

    test('keeps a span that sets anything besides a size', () {
      const html =
          '<p><span style="font-size: 14px; color: red;">Text</span></p>';

      final result = OdooHtml.toEditor(html);

      expect(result, contains('color: red'));
    });

    test('turns an Odoo checklist into the checkbox list Quill reads', () {
      const html =
          '<ul class="o_checklist">'
          '<li class="o_checked">Done</li>'
          '<li>Open</li>'
          '</ul>';

      final result = OdooHtml.toEditor(html);

      expect(result, contains('data-checked="true"'));
      expect(result, contains('data-checked="false"'));
      expect(result, isNot(contains('o_checklist')));
    });

    test('blank input gives an empty string', () {
      expect(OdooHtml.toEditor(null), '');
      expect(OdooHtml.toEditor('   '), '');
    });
  });

  group('OdooHtml.fromEditor', () {
    test('turns a checkbox list back into Odoo markup', () {
      const html =
          '<ul><li data-checked="true">Done</li><li data-checked="false">Open</li></ul>';

      final result = OdooHtml.fromEditor(html);

      expect(result, contains('o_checklist'));
      expect(result, contains('o_checked'));
      expect(result, isNot(contains('data-checked')));
    });

    test('leaves a plain list as a plain list', () {
      final result = OdooHtml.fromEditor('<ul><li>Plain</li></ul>');
      expect(result, isNot(contains('o_checklist')));
    });

    test('puts a Quill size class back as an inline size', () {
      // `ql-size-36` means nothing outside Quill's own stylesheet; Odoo
      // would render it unstyled and keep the dead class forever.
      const html = '<p><span class="ql-size-36">Big</span></p>';

      final result = OdooHtml.fromEditor(html);

      expect(result, isNot(contains('ql-size')));
      expect(result, contains('font-size: 36px'));
    });

    test('blank input gives an empty string', () {
      expect(OdooHtml.fromEditor(null), '');
      expect(OdooHtml.fromEditor('   '), '');
    });
  });

  group('the real Odoo welcome note through the editor', () {
    String note() =>
        File('test/fixtures/odoo_todo_welcome.html').readAsStringSync();

    test('loads with its formatting intact', () {
      final controller = MoboHtmlEditorController(initialHtml: note());
      addTearDown(controller.dispose);

      final found = <String, int>{
        'bold': 0,
        'strike': 0,
        'italic': 0,
        'underline': 0,
        'background': 0,
        'color': 0,
        'checklist': 0,
      };
      for (final op in controller.quill.document.toDelta().toJson()) {
        final attributes = op['attributes'];
        if (attributes is! Map) continue;
        for (final key in ['bold', 'strike', 'italic', 'underline']) {
          if (attributes[key] == true) found[key] = found[key]! + 1;
        }
        for (final key in ['background', 'color']) {
          if (attributes[key] != null) found[key] = found[key]! + 1;
        }
        if (attributes['list'] == 'checked' ||
            attributes['list'] == 'unchecked') {
          found['checklist'] = found['checklist']! + 1;
        }
      }

      // Every kind of formatting the note uses has to survive the trip in.
      found.forEach((kind, count) {
        expect(count, greaterThan(0), reason: '$kind was lost: $found');
      });
    });

    test('words are not run together', () {
      final controller = MoboHtmlEditorController(initialHtml: note());
      addTearDown(controller.dispose);

      final text = controller.quill.document.toPlainText();
      expect(text, contains('Select text to Highlight'));
      expect(text, isNot(contains('toHighlight')));
      expect(text, isNot(contains('asassignees')));
    });

    test('an untouched editor hands back exactly what it was given', () {
      // The round trip is lossy — <hr> has no Quill equivalent — so
      // re-serialising a description nobody edited would quietly rewrite
      // it. Editing only a task's title must leave its description alone.
      final original = note();
      final controller = MoboHtmlEditorController(initialHtml: original);
      addTearDown(controller.dispose);

      expect(controller.isDirty, isFalse);
      expect(controller.toHtml(), original);
    });

    test('an edited note is written back in Odoo\'s own markup', () {
      final controller = MoboHtmlEditorController(initialHtml: note());
      addTearDown(controller.dispose);

      controller.quill.document.insert(0, 'Edited ');
      expect(controller.isDirty, isTrue);

      final saved = controller.toHtml();
      expect(saved, contains('Edited'));
      expect(saved, contains('o_checklist'));
      expect(saved, contains('<s>'));
      expect(saved, contains('<strong>'));
      expect(saved, contains('background-color'));
      // Quill's own class names must not leak into Odoo's field.
      expect(saved, isNot(contains('ql-size')));
    });
  });
}
