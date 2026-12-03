import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

/// Translates between the HTML Odoo's editor writes and the HTML the
/// in-app rich-text editor (Quill) understands.
///
/// The two describe the same formatting differently, and the conversion
/// library in between only recognises one of the spellings. Left untranslated
/// the differences are not cosmetic — they silently drop formatting, and a
/// save writes the flattened result back to Odoo:
///
/// | Odoo writes                          | Quill understands            |
/// |--------------------------------------|------------------------------|
/// | `<font style="…">`                   | `<span style="…">`           |
/// | `text-decoration-line: line-through` | `text-decoration: …`         |
/// | `font-weight: bolder`                | `font-weight: bold`          |
/// | `<ul class="o_checklist"><li>`       | `<li data-checked="false">`   |
/// | `<li class="o_checked">`             | `<li data-checked="true">`    |
///
/// Odoo also pretty-prints its markup, putting newlines and indentation
/// between inline elements. That whitespace is meaningful in HTML (it
/// collapses to a single space), but the converter trims each source line
/// before joining, so "Select text to <b>Highlight</b>, …" arrives as
/// "Select text toHighlight,…" — words run together. Collapsing whitespace
/// up front avoids that.
///
/// What this cannot preserve: `<hr>`. Quill has no horizontal-rule format,
/// so a separator is lost when a note is edited and saved.
///
/// Three of the editor's "/" snippets — the star rating, the button, and the
/// alert banner — have no Quill format to round-trip through either, so they
/// are flattened one-way into the closest thing Quill can show (plain star
/// characters, a coloured span, a highlighted line) rather than vanishing
/// outright. Editing and saving a note that had one replaces it with that
/// flattened stand-in for good.
class OdooHtml {
  const OdooHtml._();

  /// Odoo markup as the editor should receive it.
  static String toEditor(String? html) {
    final source = html?.trim() ?? '';
    if (source.isEmpty) return '';

    // Collapsed before parsing: this is the whitespace the converter would
    // otherwise trim away between inline elements.
    final flattened = source.replaceAll(RegExp(r'\s+'), ' ');

    final doc = _tryParse(flattened);
    if (doc == null) return flattened;
    final body = doc.body ?? doc.documentElement;
    if (body == null) return flattened;

    _fontToSpan(body);
    _normalizeInlineStyles(body);
    _unwrapSizeOnlySpans(body);
    _checklistToQuill(body);
    _starsToQuill(body);
    _buttonToQuill(body);
    _bannerToQuill(body);

    return body.innerHtml;
  }

  /// Editor markup as Odoo should receive it.
  static String fromEditor(String? html) {
    final source = html?.trim() ?? '';
    if (source.isEmpty) return '';

    final doc = _tryParse(source);
    if (doc == null) return source;
    final body = doc.body ?? doc.documentElement;
    if (body == null) return source;

    _checklistToOdoo(body);
    _sizeClassToStyle(body);

    return body.innerHtml;
  }

  static dom.Document? _tryParse(String html) {
    try {
      return html_parser.parse(html);
    } catch (_) {
      return null;
    }
  }

  /// `<font style="…">` carries Odoo's highlights and accent colours, but
  /// the converter only reads the `style` attribute of a `<span>`.
  static void _fontToSpan(dom.Element root) {
    for (final font in root.querySelectorAll('font')) {
      final span = dom.Element.tag('span');
      span.attributes.addAll(font.attributes);
      span.nodes.addAll(font.nodes.toList());
      font.replaceWith(span);
    }
  }

  static final _styleRewrites = <RegExp, String>{
    RegExp(r'text-decoration-line\s*:', caseSensitive: false):
        'text-decoration:',
    RegExp(r'font-weight\s*:\s*bolder', caseSensitive: false):
        'font-weight: bold',
    RegExp(r'font-weight\s*:\s*lighter', caseSensitive: false):
        'font-weight: normal',
  };

  static void _normalizeInlineStyles(dom.Element root) {
    for (final el in root.querySelectorAll('[style]')) {
      var style = el.attributes['style']!;
      _styleRewrites.forEach((pattern, replacement) {
        style = style.replaceAll(pattern, replacement);
      });
      el.attributes['style'] = style;
    }
  }

  static final _declaration = RegExp(r'[^;]+');

  /// Replaces a `<span>` whose only styling is a font size with its
  /// contents.
  ///
  /// Odoo wraps each block's text in `<span style="font-size: 14px;">` —
  /// its body size, applied to essentially everything. That wrapper is not
  /// harmless here: a list item's children are resolved by the span
  /// handler, which reads that outer span's own style and then processes
  /// everything inside it with nested-span styling turned off. So the
  /// wrapper silently swallows the strikethrough, highlight and italic runs
  /// within it. Dropping a redundant size (one the toolbar does not even
  /// expose) is the lesser loss, and spans that carry any other declaration
  /// are left alone.
  static void _unwrapSizeOnlySpans(dom.Element root) {
    for (final span in root.querySelectorAll('span[style]').toList()) {
      if (span.attributes.keys.any((k) => k != 'style' && k != 'class')) {
        continue;
      }

      final declarations = _declaration
          .allMatches(span.attributes['style']!)
          .map((m) => m[0]!.trim())
          .where((d) => d.isNotEmpty)
          .toList();
      final onlySizing =
          declarations.isNotEmpty &&
          declarations.every((d) => d.toLowerCase().startsWith('font-size'));
      if (!onlySizing) continue;

      final parent = span.parent;
      if (parent == null) continue;
      final index = parent.nodes.indexOf(span);
      final children = span.nodes.toList();
      span.remove();
      parent.nodes.insertAll(index, children);
    }
  }

  static void _checklistToQuill(dom.Element root) {
    for (final list in root.querySelectorAll('ul.o_checklist')) {
      list.classes.remove('o_checklist');
      for (final item in list.children) {
        if (item.localName != 'li') continue;
        // A nested `li.oe-nested` only wraps a sub-list; it is not a row.
        if (item.classes.contains('oe-nested')) continue;
        final checked = item.classes.remove('o_checked');
        item.attributes['data-checked'] = checked ? 'true' : 'false';
      }
    }
  }

  /// Odoo's rating snippet (`/rating`) draws each star through its own icon
  /// font, keyed off `data-icon` on an otherwise-empty `<i>` — there is no
  /// text or image content for anything outside Odoo's own stylesheet to
  /// render, which is why the stars disappeared rather than showing
  /// malformed. Swapped for the plain character closest to each icon so the
  /// rating is at least visible as text.
  static void _starsToQuill(dom.Element root) {
    for (final stars in root.querySelectorAll('span.o_stars').toList()) {
      final glyphs = stars
          .querySelectorAll('i[data-icon]')
          .map((i) => _starGlyph(i.attributes['data-icon'] ?? ''))
          .join();
      stars.replaceWith(dom.Text(glyphs));
    }
  }

  static String _starGlyph(String icon) {
    if (icon.contains('half')) return '⯪';
    if (icon.endsWith('-o')) return '☆';
    return '★';
  }

  static final _bootstrapPalette = <String, (String, String)>{
    'primary': ('#0d6efd', '#ffffff'),
    'secondary': ('#6c757d', '#ffffff'),
    'success': ('#198754', '#ffffff'),
    'danger': ('#dc3545', '#ffffff'),
    'warning': ('#ffc107', '#000000'),
    'info': ('#0dcaf0', '#000000'),
    'light': ('#f8f9fa', '#000000'),
    'dark': ('#212529', '#ffffff'),
  };

  /// Odoo's button snippet (`<a class="btn btn-*">`) has no Quill button
  /// format. Kept as a coloured span rather than the plain underlined link
  /// Quill would otherwise show, so it still reads as a call-to-action.
  static void _buttonToQuill(dom.Element root) {
    for (final btn in root.querySelectorAll('a.btn').toList()) {
      final variant = btn.classes
          .firstWhere(
            (c) => c.startsWith('btn-'),
            orElse: () => 'btn-secondary',
          )
          .replaceFirst('btn-', '');
      final colors =
          _bootstrapPalette[variant] ?? _bootstrapPalette['secondary']!;

      final span = dom.Element.tag('span');
      span.attributes['style'] =
          'background-color: ${colors.$1}; color: ${colors.$2};';
      span.nodes.addAll(btn.nodes.toList());
      btn.replaceWith(span);
    }
  }

  /// Odoo's alert banner snippet (an `alert-*` callout with an icon) has no
  /// Quill callout block either. Its icon and text are flattened into one
  /// highlighted line per banner — the colour survives, the callout chrome
  /// (border, layout) does not.
  static void _bannerToQuill(dom.Element root) {
    for (final banner
        in root.querySelectorAll('div.o_editor_banner').toList()) {
      final variant = banner.classes
          .firstWhere(
            (c) => c.startsWith('alert-'),
            orElse: () => 'alert-secondary',
          )
          .replaceFirst('alert-', '');
      final colors =
          _bootstrapPalette[variant] ?? _bootstrapPalette['secondary']!;

      final iconText = banner
          .querySelector('.o_editor_banner_icon')
          ?.text
          .trim();
      final bodyText = banner
          .querySelector('.o_editor_banner_content')
          ?.text
          .trim();
      final text = [
        iconText,
        bodyText,
      ].where((s) => s != null && s.isNotEmpty).join(' ');

      final replacement = dom.Element.tag('p');
      if (text.isNotEmpty) {
        final span = dom.Element.tag('span');
        span.attributes['style'] =
            'background-color: ${colors.$1}; color: ${colors.$2};';
        span.append(dom.Text(text));
        replacement.append(span);
      }
      banner.replaceWith(replacement);
    }
  }

  static void _checklistToOdoo(dom.Element root) {
    for (final list in root.querySelectorAll('ul')) {
      final rows = list.children
          .where((el) => el.localName == 'li')
          .where((el) => el.attributes.containsKey('data-checked'))
          .toList();
      if (rows.isEmpty) continue;

      list.classes.add('o_checklist');
      for (final row in rows) {
        final checked = row.attributes.remove('data-checked') == 'true';
        if (checked) row.classes.add('o_checked');
      }
    }
  }

  static final _sizeClass = RegExp(r'^ql-size-(\d+)$');

  /// Quill exports a font size as its own `ql-size-N` class, which means
  /// nothing outside Quill's stylesheet — Odoo would render it as unstyled
  /// text and keep the dead class forever. Put back as an inline size.
  static void _sizeClassToStyle(dom.Element root) {
    for (final el in root.querySelectorAll('[class]')) {
      final sizeClass = el.classes.firstWhere(
        (c) => _sizeClass.hasMatch(c),
        orElse: () => '',
      );
      if (sizeClass.isEmpty) continue;

      el.classes.remove(sizeClass);
      final size = _sizeClass.firstMatch(sizeClass)!.group(1);
      final existing = el.attributes['style'];
      final declaration = 'font-size: ${size}px';
      el.attributes['style'] = existing == null || existing.trim().isEmpty
          ? '$declaration;'
          : '${existing.trimRight()}${existing.trimRight().endsWith(';') ? '' : ';'} $declaration;';
    }
  }
}
