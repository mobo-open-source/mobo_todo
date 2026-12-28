import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Legacy colour constants, kept because ~24 screens still reference them.
///
/// Every token here now *forwards* to the style-guide palette in [AppTheme]
/// (§1) instead of carrying its own value, so the screens that have not been
/// converted yet still render the right colours. Notably `primaryRed` was
/// `#BE3456` — a near-miss of the brand `#C03355` — which put every screen
/// using it slightly off-brand.
///
/// Prefer [AppTheme] / [StatusColors] directly in new code; this class is a
/// migration shim, not a second palette.
@Deprecated(
  'Use AppTheme and StatusColors instead — see the UI style guide §1.',
)
/// The app's colours.
class ColorConstants {
  /// Brand colour. Was `#BE3456`; now the guide's `#C03355`.
  static const Color primaryRed = AppTheme.primaryColor;

  static const Color mainWhite = AppTheme.white;
  static const Color mainBlack = AppTheme.dark;

  /// Text-field fill (§6).
  static const Color textFieldFillColor = AppTheme.inputFill;

  /// Secondary/meta text (§1) rather than raw `Colors.grey`.
  static const Color mainGrey = AppTheme.textSecondary;

  /// Destructive/error — the semantic red, not `Colors.red`.
  static const Color mainRed = StatusColors.statusRed;

  static const Color balck87 = AppTheme.textPrimary;

  /// Scaffold background (light).
  static const Color backgroundWhite = AppTheme.scaffoldBackground;

  /// Dark card surface (§1).
  static const Color Grey800 = AppTheme.darkSurface;

  static const Color grey900 = AppTheme.darkScaffoldBackground;

  /// Generic light background.
  static const Color grey100 = AppTheme.lightGrey;

  /// Hairline/divider.
  static const Color grey300 = AppTheme.divider;
}
