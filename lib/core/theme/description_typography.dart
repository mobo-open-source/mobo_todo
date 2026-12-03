import 'package:flutter/material.dart';

import 'package:mobo_todo/core/theme/app_theme.dart';

/// The one description of how a task's description reads.
///
/// The same text is shown by two different engines — flutter_html on the
/// detail screen, Quill in the create/edit form — each with its own
/// defaults. Described once here and translated into both, so the text does
/// not change size or spacing when you open a task for edit.
///
/// The numbers themselves are the detail screen's: it is the read-only view
/// the description is usually seen in, and Odoo's own note is authored
/// against a 14px body.
class DescriptionTypography {
  const DescriptionTypography._();

  /// Body text.
  static const double bodySize = 14;
  static const double lineHeight = 1.5;

  /// Heading sizes, by level. Odoo's notes lean on h1–h3; the rest are kept
  /// in step so nothing jumps if a note uses them.
  static const Map<int, double> headingSizes = {
    1: 18,
    2: 17,
    3: 16,
    4: 15,
    5: 14,
    6: 14,
  };

  /// Space below a block, before the next one starts.
  static const double blockSpacing = 8;

  /// Space below one item of a list.
  static const double listItemSpacing = 4;

  /// How far a list's contents sit in from the margin.
  static const double listIndent = 20;

  /// Odoo's accent colour, used by its own notes for links and highlights.
  static const Color odooAccent = Color(0xFF017E84);

  static FontWeight get headingWeight => FontWeight.bold;

  static Color textColor(bool isDark) => AppTheme.textPrimaryOn(isDark);

  static Color ruleColor(bool isDark) =>
      isDark ? Colors.grey[800]! : Colors.grey[300]!;

  /// Body text as a Flutter [TextStyle], for the engines that want one.
  static TextStyle bodyStyle(bool isDark) => TextStyle(
    fontSize: bodySize,
    height: lineHeight,
    color: textColor(isDark),
  );

  /// A heading as a Flutter [TextStyle].
  static TextStyle headingStyle(int level, bool isDark) => TextStyle(
    fontSize: headingSizes[level] ?? bodySize,
    height: lineHeight,
    fontWeight: headingWeight,
    color: textColor(isDark),
  );
}
