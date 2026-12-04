import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

/// Helpers for working with Odoo's HTML rich-text fields
/// (`project.task.description`).
class HtmlText {
  const HtmlText._();

  static final RegExp _tag = RegExp(r'<[^>]*>');

  /// Whether [html] carries no readable content.
  ///
  /// Odoo returns an emptied rich-text field as `<p><br></p>`, which is not
  /// the empty string but should still be treated as absent.
  static bool isBlank(String? html) {
    if (html == null) return true;
    final stripped = html.replaceAll(_tag, '').replaceAll('&nbsp;', ' ').trim();
    return stripped.isEmpty;
  }

  /// Prepares Odoo's raw `description` HTML for read-only display.
  ///
  /// flutter_html is a Flutter render tree, not a browser with Odoo's
  /// stylesheet loaded, so several things Odoo's own editor relies on break
  /// here and are normalised in the markup instead:
  ///
  /// - It doesn't collapse margins between adjacent block elements. Odoo's
  ///   editor commonly leaves several empty `<p><br></p>` paragraphs as
  ///   blank-line separators, which a browser visually collapses but
  ///   flutter_html stacks additively — one blank line becomes a small gap,
  ///   several become a large one. Those empty blocks are dropped entirely,
  ///   since our own card layout already supplies the spacing between
  ///   sections.
  /// - An inline `style="font-size: …"` on a heading wins over any tag-level
  ///   style flutter_html is given (inline styles are more specific), so a
  ///   heading authored with an oversized inline font-size renders oversized
  ///   no matter what the caller's `Html(style: …)` map says. Font-size is
  ///   stripped from inline styles so the caller's design-system sizes
  ///   always apply; other inline styling (colour, weight) is left alone.
  /// - `<input type="checkbox">` has no flutter_html renderer at all and is
  ///   simply dropped, silently discarding the checked/unchecked state. Each
  ///   one is replaced with a plain ☑/☐ glyph before rendering, as are
  ///   Odoo's own checklist rows, which carry no `<input>` to begin with —
  ///   see [_markChecklistItems].
  /// - Highlighted runs need a box before their background is painted at
  ///   all — see [highlightClass].
  /// - Three of the editor's "/" snippets — the star rating, the button, and
  ///   the alert banner — are built from Odoo's own icon font and Bootstrap
  ///   classes, neither of which exist here, so they rendered as nothing or
  ///   as a bare link. Each is flattened into the closest thing flutter_html
  ///   can show — see [_starsToGlyphs], [_buttonToHighlight] and
  ///   [_bannerToHighlight].
  /// - Odoo's own images and links are server-relative, so they need
  ///   [baseUrl] (the session's server URL) to resolve — see
  ///   [_absolutizeUrls].
  ///
  /// The caller pairs this with a style map; between them they decide how
  /// the note reads. See `TaskDetailScreen._descriptionStyle`, which also
  /// has to pin `<hr>` down — flutter_html's default for it is a childless
  /// box with a full border, which lays out as a ~300px outlined rectangle.
  static String sanitizeForDisplay(String? html, {String? baseUrl}) {
    if (html == null || html.trim().isEmpty) return '';

    dom.Document doc;
    try {
      doc = html_parser.parse(html);
    } catch (_) {
      return html;
    }

    final body = doc.body ?? doc.documentElement;
    if (body == null) return html;

    _replaceCheckboxes(body);
    _markChecklistItems(body);
    _starsToGlyphs(body);
    _buttonToHighlight(body);
    _bannerToHighlight(body);
    _markHighlights(body);
    _stripFontSize(body);
    _removeBlankBlocks(body);
    if (baseUrl != null) _absolutizeUrls(body, baseUrl);

    return body.innerHtml;
  }

  /// Class put on inline runs that carry a `background-color`.
  ///
  /// flutter_html drops `background-color` when it builds the `TextStyle`
  /// for an inline element, so Odoo's highlight — white text on a coloured
  /// ground — renders as white text on white, i.e. invisible. It *does*
  /// paint the background of a box, so the caller's style map gives this
  /// class `display: inline-block` to get one. Scoped to the runs that
  /// actually need it: inline-block text cannot wrap internally, so it is
  /// not something to put on every `<span>`.
  static const highlightClass = 'mobo-highlight';

  static final RegExp _backgroundDecl = RegExp(
    r'background(-color)?\s*:',
    caseSensitive: false,
  );

  static void _markHighlights(dom.Element root) {
    for (final el in root.querySelectorAll('[style]')) {
      if (_backgroundDecl.hasMatch(el.attributes['style'] ?? '')) {
        el.classes.add(highlightClass);
      }
    }
  }

  static const _blockTags = {'p', 'div', 'li'};

  static void _replaceCheckboxes(dom.Element root) {
    final inputs = root.querySelectorAll('input[type="checkbox"]').toList();
    for (final input in inputs) {
      final checked =
          input.attributes.containsKey('checked') ||
          input.classes.contains('o_checked') ||
          input.parent?.classes.contains('o_checked') == true;
      final glyph = dom.Text(checked ? '☑ ' : '☐ ');
      input.replaceWith(glyph);
    }
  }

  /// Gives Odoo's checklist items a visible checkbox.
  ///
  /// Odoo writes a checklist as `<ul class="o_checklist"><li>…` with no
  /// `<input>` anywhere — the box is drawn purely by CSS on `li::before`,
  /// and the checked state is the `o_checked` class. Outside a browser that
  /// stylesheet doesn't exist, so the items would render as ordinary
  /// bullets with their checked/unchecked state lost entirely. The glyph is
  /// put into the markup instead; the caller's style map is what suppresses
  /// the list's own bullet (`.o_checklist { list-style-type: none }`).
  static void _markChecklistItems(dom.Element root) {
    for (final list in root.querySelectorAll('ul.o_checklist')) {
      for (final item in list.children) {
        if (item.localName != 'li') continue;
        // A nested `li.oe-nested` is only a wrapper around a sub-list; it
        // has no checkbox of its own.
        if (item.classes.contains('oe-nested')) continue;
        final checked = item.classes.contains('o_checked');
        item.nodes.insert(0, dom.Text(checked ? '☑ ' : '☐ '));
      }
    }
  }

  /// Odoo's rating snippet (`/rating`) draws each star through its own icon
  /// font, keyed off `data-icon` on an otherwise-empty `<i>` — flutter_html
  /// has no renderer for it and there is no text for one to fall back on, so
  /// the stars vanished rather than showing malformed. Swapped for the plain
  /// character closest to each icon so the rating is at least visible.
  static void _starsToGlyphs(dom.Element root) {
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

  static const _bootstrapPalette = <String, (String, String)>{
    'primary': ('#0d6efd', '#ffffff'),
    'secondary': ('#6c757d', '#ffffff'),
    'success': ('#198754', '#ffffff'),
    'danger': ('#dc3545', '#ffffff'),
    'warning': ('#ffc107', '#000000'),
    'info': ('#0dcaf0', '#000000'),
    'light': ('#f8f9fa', '#000000'),
    'dark': ('#212529', '#ffffff'),
  };

  /// Odoo's button snippet (`<a class="btn btn-*">`) has no flutter_html
  /// button either. Kept as a coloured run — see [highlightClass] for why a
  /// background needs that class to actually paint — rather than the plain
  /// underlined link flutter_html would otherwise show.
  static void _buttonToHighlight(dom.Element root) {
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
  /// flutter_html callout block either. Its icon and text are flattened into
  /// one highlighted line per banner — the colour survives, the callout
  /// chrome (border, layout) does not.
  static void _bannerToHighlight(dom.Element root) {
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

  static const _urlAttributes = {'src', 'href'};

  /// Points root-relative links and images at the Odoo server.
  ///
  /// Odoo stores its own assets as server-relative paths such as
  /// `/project_todo/static/img/todo_access.png`. There is no page origin to
  /// resolve those against here, so without a base they silently fail to
  /// load.
  static void _absolutizeUrls(dom.Element root, String baseUrl) {
    final base = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;

    for (final el in root.querySelectorAll('[src], [href]')) {
      for (final attr in _urlAttributes) {
        final value = el.attributes[attr];
        if (value == null || !value.startsWith('/') || value.startsWith('//')) {
          continue;
        }
        el.attributes[attr] = '$base$value';
      }
    }
  }

  static final RegExp _fontSizeDecl = RegExp(
    r'font-size\s*:\s*[^;]+;?',
    caseSensitive: false,
  );

  static void _stripFontSize(dom.Element root) {
    for (final el in root.querySelectorAll('[style]')) {
      final cleaned = el.attributes['style']!.replaceAll(_fontSizeDecl, '');
      if (cleaned.trim().isEmpty) {
        el.attributes.remove('style');
      } else {
        el.attributes['style'] = cleaned;
      }
    }
  }

  static void _removeBlankBlocks(dom.Element root) {
    // Every matching element anywhere in the tree, not just root's direct
    // children — Odoo commonly wraps a note's whole body in one outer <div>.
    final candidates = root.querySelectorAll(_blockTags.join(', ')).toList();

    for (final el in candidates) {
      if (_isBlankBlock(el)) el.remove();
    }
  }

  static bool _isBlankBlock(dom.Element el) {
    final text = el.text.replaceAll(' ', ' ').trim();
    if (text.isNotEmpty) return false;
    // A blank paragraph with an embedded image/checkbox glyph etc. still has
    // no text but does have element children worth keeping.
    return el.children.every((child) => child.localName == 'br');
  }
}
