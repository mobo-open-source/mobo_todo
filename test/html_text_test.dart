import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/utils/html_text.dart';

void main() {
  group('HtmlText.isBlank', () {
    test('null and empty are blank', () {
      expect(HtmlText.isBlank(null), isTrue);
      expect(HtmlText.isBlank(''), isTrue);
    });

    test('an emptied rich-text field is blank', () {
      expect(HtmlText.isBlank('<p><br></p>'), isTrue);
      expect(HtmlText.isBlank('<p>&nbsp;</p>'), isTrue);
    });

    test('real text is not blank', () {
      expect(HtmlText.isBlank('<p>Hello</p>'), isFalse);
    });
  });

  group('HtmlText.sanitizeForDisplay', () {
    test('collapses repeated empty paragraphs between real content', () {
      // Odoo's editor leaves these as blank-line separators; a browser
      // collapses their margins, flutter_html does not, so left alone they
      // stack into a large gap that grows with every extra blank line.
      final html =
          '<p>Using the editor</p>'
          '<p><br></p>'
          '<p><br></p>'
          '<p><br></p>'
          '<p>This private to-do is for you to play around with.</p>';

      final result = HtmlText.sanitizeForDisplay(html);

      expect(result, contains('Using the editor'));
      expect(result, contains('This private to-do'));
      // None of the blank separator paragraphs should survive.
      expect('<br'.allMatches(result).length, 0);
    });

    test('a lone blank paragraph is also removed', () {
      final result = HtmlText.sanitizeForDisplay('<p>Hi</p><p><br></p>');
      expect('<br'.allMatches(result).length, 0);
    });

    test('strips inline font-size but keeps other inline styles', () {
      final html =
          '<h1 style="font-size: 40px; color: red;">Welcome</h1>'
          '<p>Body text</p>';

      final result = HtmlText.sanitizeForDisplay(html);

      expect(result, isNot(contains('font-size')));
      expect(result, contains('color: red'));
      expect(result, contains('Welcome'));
    });

    test('an inline-style element left with nothing loses the attribute', () {
      final html = '<p style="font-size: 20px;">Only a size</p>';
      final result = HtmlText.sanitizeForDisplay(html);
      expect(result, isNot(contains('style=')));
    });

    test('converts checklist checkboxes to glyphs', () {
      final html =
          '<ul class="o_checklist">'
          '<li><input type="checkbox" checked>Done item</li>'
          '<li><input type="checkbox">Open item</li>'
          '</ul>';

      final result = HtmlText.sanitizeForDisplay(html);

      expect(result, isNot(contains('<input')));
      expect(result, contains('☑'));
      expect(result, contains('☐'));
      expect(result, contains('Done item'));
      expect(result, contains('Open item'));
    });

    test('gives Odoo checklist rows a checkbox glyph', () {
      // Odoo writes checklists with no <input> at all — the box is CSS on
      // li::before, and the checked state is the o_checked class.
      const html =
          '<ul class="o_checklist">'
          '<li class="o_checked">Done item</li>'
          '<li>Open item</li>'
          '<li class="oe-nested"><ul class="o_checklist">'
          '<li>Sub item</li>'
          '</ul></li>'
          '</ul>';

      final result = HtmlText.sanitizeForDisplay(html);

      expect(result, contains('☑ Done item'));
      expect(result, contains('☐ Open item'));
      expect(result, contains('☐ Sub item'));
      // The nested wrapper is not itself a checklist row.
      expect(result, isNot(contains('☐ <ul')));
    });

    test('leaves a plain list alone', () {
      final result = HtmlText.sanitizeForDisplay('<ul><li>Plain</li></ul>');
      expect(result, isNot(contains('☐')));
      expect(result, isNot(contains('☑')));
    });

    test('marks runs that carry a background so they can be painted', () {
      const html =
          '<p><font style="background-color: #017E84; color: white">Hi</font></p>';

      final result = HtmlText.sanitizeForDisplay(html);

      expect(result, contains(HtmlText.highlightClass));
    });

    test('leaves runs without a background unmarked', () {
      final result = HtmlText.sanitizeForDisplay(
        '<p><span style="color: red;">Hi</span></p>',
      );
      expect(result, isNot(contains(HtmlText.highlightClass)));
    });

    test('resolves Odoo server-relative urls against the given base', () {
      const html =
          '<p><img src="/project_todo/static/img/todo_access.png">'
          '<a href="/odoo/todo/1">link</a></p>';

      final result = HtmlText.sanitizeForDisplay(
        html,
        baseUrl: 'https://example.odoo.com',
      );

      expect(
        result,
        contains(
          'https://example.odoo.com/project_todo/static/img/todo_access.png',
        ),
      );
      expect(result, contains('https://example.odoo.com/odoo/todo/1'));
    });

    test('leaves absolute urls and urls with no base untouched', () {
      const html = '<p><img src="https://cdn.example.com/a.png"></p>';

      expect(
        HtmlText.sanitizeForDisplay(html, baseUrl: 'https://example.odoo.com'),
        contains('https://cdn.example.com/a.png'),
      );
      expect(
        HtmlText.sanitizeForDisplay('<p><img src="/a.png"></p>'),
        contains('src="/a.png"'),
      );
    });

    test('blank input round-trips to an empty string', () {
      expect(HtmlText.sanitizeForDisplay(null), '');
      expect(HtmlText.sanitizeForDisplay(''), '');
      expect(HtmlText.sanitizeForDisplay('   '), '');
    });
  });
}
