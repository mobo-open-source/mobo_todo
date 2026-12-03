import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill_delta_from_html/flutter_quill_delta_from_html.dart';
import 'package:vsc_quill_delta_to_html/vsc_quill_delta_to_html.dart';

import 'package:mobo_todo/core/theme/app_surfaces.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/core/theme/description_typography.dart';
import 'package:mobo_todo/core/utils/html_text.dart';
import 'package:mobo_todo/core/utils/odoo_html.dart';

/// Pairs a [QuillController] with the HTML round-trip Odoo needs.
///
/// `project.task.description` is an HTML field, so this editor works in
/// real HTML rather than the plain text the form used before: opening it
/// for edit no longer flattens headings, lists and bold/italic runs down to
/// bare text, and saving no longer has to re-wrap plain text into `<p>`
/// tags and guess at what formatting the author meant.
class MoboHtmlEditorController {
  MoboHtmlEditorController({String? initialHtml})
    : _initialHtml = initialHtml,
      quill = QuillController(
        document: _documentFromHtml(initialHtml),
        selection: const TextSelection.collapsed(offset: 0),
      ) {
    _initialPlainText = quill.document.toPlainText();
    _initialDelta = quill.document.toDelta().toJson().toString();
  }

  final QuillController quill;

  /// What the field held when the form opened, returned verbatim by
  /// [toHtml] while the editor is untouched.
  ///
  /// The HTML ⇄ Delta round trip is lossy — Odoo's `<hr>` separators have
  /// no Quill equivalent, and its markup comes back spelled Quill's way —
  /// so re-serialising a description the user never touched would quietly
  /// rewrite it. Someone editing only a task's title should not find its
  /// description changed underneath them.
  final String? _initialHtml;

  late final String _initialPlainText;
  late final String _initialDelta;

  /// Whether the document differs from what was loaded.
  bool get isDirty =>
      quill.document.toPlainText() != _initialPlainText ||
      quill.document.toDelta().toJson().toString() != _initialDelta;

  /// Block-level tags that must end their own line.
  ///
  /// flutter_quill_delta_from_html only inserts a line break after a block
  /// element when that element carries an alignment/indent attribute — a
  /// plain `<p>` (the overwhelming majority of real content) does not, so by
  /// default two adjacent paragraphs are silently run together with no
  /// separator at all: `<p>First.</p><p>Second.</p>` converts to one line
  /// reading "First.Second.". This tells it to always end a line after any
  /// of these, regardless of that element's own attributes, so a task's
  /// existing paragraph/heading/list structure survives opening it for
  /// edit instead of collapsing into one run-on block.
  static const _blockTags = {
    'p',
    'div',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
    'li',
    'blockquote',
    'pre',
    'tr',
    'hr',
    'ul',
    'ol',
    'table',
  };

  static Document _documentFromHtml(String? html) {
    // Translated out of Odoo's spelling first, or its highlights, strike-
    // throughs and checklists arrive as unformatted text — see [OdooHtml].
    final prepared = OdooHtml.toEditor(html);
    if (prepared.isEmpty) return Document();

    try {
      final delta = HtmlToDelta(
        shouldInsertANewLine: _blockTags.contains,
      ).convert(prepared);
      if (delta.isEmpty) return Document();
      return Document.fromDelta(delta);
    } catch (_) {
      // Content flutter_quill_delta_from_html can't parse falls back to a
      // blank document rather than crashing the form open.
      return Document();
    }
  }

  /// The document as Odoo-storable HTML, or `''` for an emptied editor —
  /// never a stray empty `<p></p>`.
  ///
  /// An untouched editor returns exactly what it was given, so opening a
  /// task and saving it without touching the description leaves the stored
  /// HTML byte-for-byte as it was.
  String toHtml() {
    // An untouched editor that started out empty still normalises to '':
    // handing back the original whitespace would write it to Odoo.
    if (!isDirty) {
      final original = _initialHtml ?? '';
      return HtmlText.isBlank(original) ? '' : original;
    }
    if (isBlank) return '';

    final ops = quill.document.toDelta().toJson();
    return OdooHtml.fromEditor(QuillDeltaToHtmlConverter(ops).convert());
  }

  /// Whether the document has no visible content.
  bool get isBlank => quill.document.toPlainText().trim().isEmpty;

  /// Resets the editor to a blank document, e.g. when the surrounding form
  /// is cleared back to its empty state.
  void clear() {
    quill.clear();
  }

  void dispose() => quill.dispose();
}

/// Stands in for any embed the editor cannot edit — in practice the images
/// Odoo puts in its own notes.
///
/// Without a builder for them, `QuillEditor` throws
/// `UnimplementedError: Embeddable type "image" is not supported` while
/// building the line, drops a `RenderErrorBox` into the text, and then fails
/// again casting it (`RenderErrorBox is not a RenderContentProxyBox`) —
/// which is the red box that appeared where the description should be. The
/// embed is left in the document rather than dropped, so it still round-trips
/// back to Odoo untouched when the description is saved.
class _UneditableEmbedBuilder extends EmbedBuilder {
  const _UneditableEmbedBuilder();

  @override
  String get key => 'unknown';

  @override
  String toPlainText(Embed node) => '';

  @override
  Widget build(BuildContext context, EmbedContext embedContext) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final label = embedContext.node.value.type;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      margin: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.grey[200],
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.image_outlined,
            size: 14,
            color: AppTheme.textSecondaryOn(isDark),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondaryOn(isDark),
            ),
          ),
        ],
      ),
    );
  }
}

/// A compact rich-text editor for task descriptions (§6/§8), restricted to
/// the formatting Odoo's own description editor offers: bold, italic,
/// underline, strikethrough, headings, and bullet/numbered/check lists.
class MoboHtmlEditor extends StatefulWidget {
  final MoboHtmlEditorController controller;
  final String? placeholder;
  final double height;

  const MoboHtmlEditor({
    super.key,
    required this.controller,
    this.placeholder,
    this.height = 340,
  });

  @override
  State<MoboHtmlEditor> createState() => _MoboHtmlEditorState();
}

class _MoboHtmlEditorState extends State<MoboHtmlEditor> {
  /// Owned here, and for the life of the field.
  ///
  /// `QuillEditor.basic` builds its own `FocusNode` whenever it is handed a
  /// null one — so while this was a StatelessWidget, every rebuild handed
  /// the editor a brand new, unfocused node and dropped the old one
  /// undisposed. The surrounding form rebuilds on every provider
  /// notification, which meant the description lost focus mid-sentence.
  ///
  /// The scroll controller is deliberately *not* owned the same way. A
  /// `ScrollController` drives exactly one `Scrollable`, and the editor
  /// builds its own scroll view internally; holding one across rebuilds
  /// gave two of those scroll views the same controller whenever the
  /// editor's element was re-inflated, and the framework failed on the
  /// reparented `Scrollable` ("child == _child", then a duplicate
  /// GlobalKey). Letting the editor make its own per build is what it did
  /// before and is the supported arrangement.
  late final FocusNode _focusNode = FocusNode(debugLabel: 'MoboHtmlEditor');

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  /// [DescriptionTypography] expressed as Quill's own style objects, so
  /// the editor lays text out exactly as the detail screen renders it.
  DefaultStyles _editorStyles(bool isDark) {
    const noHorizontal = HorizontalSpacing(0, 0);
    const betweenBlocks = VerticalSpacing(
      0,
      DescriptionTypography.blockSpacing,
    );
    const betweenLines = VerticalSpacing(0, 0);
    const betweenListItems = VerticalSpacing(
      0,
      DescriptionTypography.listItemSpacing,
    );

    DefaultTextBlockStyle heading(int level) => DefaultTextBlockStyle(
      DescriptionTypography.headingStyle(level, isDark),
      noHorizontal,
      betweenBlocks,
      betweenLines,
      null,
    );

    final body = DescriptionTypography.bodyStyle(isDark);

    return DefaultStyles(
      h1: heading(1),
      h2: heading(2),
      h3: heading(3),
      h4: heading(4),
      h5: heading(5),
      h6: heading(6),
      paragraph: DefaultTextBlockStyle(
        body,
        noHorizontal,
        betweenBlocks,
        betweenLines,
        null,
      ),
      lists: DefaultListBlockStyle(
        body,
        const HorizontalSpacing(DescriptionTypography.listIndent, 0),
        betweenBlocks,
        betweenListItems,
        null,
        _MoboCheckboxBuilder(),
      ),
      link: TextStyle(
        color: AppTheme.primaryColor,
        decoration: TextDecoration.underline,
      ),
      placeHolder: DefaultTextBlockStyle(
        body.copyWith(color: AppTheme.textSecondaryOn(isDark)),
        noHorizontal,
        betweenBlocks,
        betweenLines,
        null,
      ),
      color: DescriptionTypography.textColor(isDark),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? Colors.grey[800]! : Colors.grey[300]!;
    final toolbarBackground = isDark ? Colors.grey[900]! : Colors.grey[100]!;

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.cardColor(isDark),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              decoration: BoxDecoration(
                color: toolbarBackground,
                border: Border(bottom: BorderSide(color: borderColor)),
              ),
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: QuillSimpleToolbar(
                controller: widget.controller.quill,
                config: QuillSimpleToolbarConfig(
                  toolbarSectionSpacing: 0,
                  showFontFamily: false,
                  showFontSize: false,
                  showSmallButton: false,
                  showLineHeightButton: false,
                  showInlineCode: false,
                  showColorButton: false,
                  showBackgroundColorButton: false,
                  showAlignmentButtons: false,
                  showCodeBlock: false,
                  showQuote: false,
                  showIndent: false,
                  showDirection: false,
                  showSearchButton: false,
                  showSubscript: false,
                  showSuperscript: false,
                  iconTheme: QuillIconTheme(
                    iconButtonSelectedData: IconButtonData(
                      color: AppTheme.primaryColor,
                    ),
                    iconButtonUnselectedData: IconButtonData(
                      color: AppTheme.textPrimaryOn(isDark),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: widget.height,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: QuillEditor.basic(
                  controller: widget.controller.quill,
                  focusNode: _focusNode,
                  config: QuillEditorConfig(
                    placeholder: widget.placeholder,
                    padding: EdgeInsets.zero,
                    expands: true,
                    scrollable: true,
                    // Quill's own defaults are a different type scale from
                    // the detail screen's, so the same description changed
                    // size and spacing the moment it was opened for edit.
                    // Both are built from one spec instead.
                    customStyles: _editorStyles(isDark),
                    // Odoo's notes carry images, which arrive as embeds the
                    // editor has no builder for — see
                    // [_UneditableEmbedBuilder].
                    unknownEmbedBuilder: const _UneditableEmbedBuilder(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A checklist item's checkbox in the brand colour: a primary outline when
/// empty, a primary fill with a white tick when ticked. Quill's own default
/// outlines an empty box in grey.
class _MoboCheckboxBuilder implements QuillCheckboxBuilder {
  @override
  Widget build({
    required BuildContext context,
    required bool isChecked,
    required ValueChanged<bool> onChanged,
  }) {
    final primary = context.surfaces.accent;
    const size = 16.0;

    return Container(
      alignment: AlignmentDirectional.centerEnd,
      padding: const EdgeInsetsDirectional.only(end: size / 2),
      child: GestureDetector(
        onTap: () => onChanged(!isChecked),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: isChecked ? primary : Colors.transparent,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: primary, width: 1.5),
          ),
          child: isChecked
              ? const Icon(Icons.check, size: 12, color: Colors.white)
              : null,
        ),
      ),
    );
  }
}
