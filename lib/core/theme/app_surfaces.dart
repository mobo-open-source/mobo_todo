import 'package:flutter/material.dart';

/// Design tokens for every elevated surface in the app — cards, dialogs,
/// bottom sheets, list tiles and the shimmer placeholders that stand in for
/// them while loading.
///
/// Registered on both [ThemeData]s in `AppTheme`, so a widget never has to
/// branch on `Brightness` itself. Read it with `context.surfaces`:
///
/// ```dart
/// final s = context.surfaces;
/// Container(decoration: BoxDecoration(color: s.card, boxShadow: s.cardShadow));
/// ```
@immutable
class AppSurfaces extends ThemeExtension<AppSurfaces> {
  /// Background of a card sitting directly on the scaffold.
  final Color card;

  /// Recessed fill *inside* a card — image placeholders, chips, steppers.
  final Color cardMuted;

  /// Background of a dialog, which floats above the scaffold and so reads one
  /// step lighter than [card] in dark mode.
  final Color dialog;

  /// Hairline border around cards and tiles.
  final Color border;

  /// Border for interactive outlines (buttons, input fields, steppers).
  final Color borderStrong;

  /// Divider / separator lines.
  final Color divider;

  /// Highest-contrast body text.
  final Color textPrimary;

  /// Supporting text — subtitles, secondary values.
  final Color textSecondary;

  /// De-emphasised text — captions, hints, units.
  final Color textTertiary;

  /// Non-semantic icon colour on card surfaces.
  final Color iconMuted;

  /// Brand colour tuned for *text and icons* on a card or dialog surface.
  ///
  /// The raw brand red only reaches ~2.4:1 against the dark card, so dark mode
  /// uses a lightened tint. Keep using `primaryColor` for filled buttons and
  /// tinted chip backgrounds — this token is for foreground use.
  final Color accent;

  /// Positive / success foreground, readable on both card surfaces.
  final Color success;

  /// Warning foreground, readable on both card surfaces.
  final Color warning;

  /// Destructive / negative foreground, readable on both card surfaces.
  final Color danger;

  /// Fill for text fields on a card or dialog surface.
  final Color inputFill;

  /// Shadow colour, already carrying the right opacity for the mode.
  final Color shadow;

  /// Modal barrier behind dialogs.
  final Color barrier;

  /// Shimmer base colour for loading placeholders.
  final Color shimmerBase;

  /// Shimmer sweep colour for loading placeholders.
  final Color shimmerHighlight;

  /// Background of high-contrast "pill" elements — filter badges, group-by
  /// pills, and the filled buttons on empty/list states. Deliberately the
  /// opposite of the mode's own background: black in light mode, white in
  /// dark. Feeds [ColorScheme.inverseSurface].
  final Color inverseSurface;

  /// Text and icons drawn on [inverseSurface]. Feeds
  /// [ColorScheme.onInverseSurface].
  final Color onInverseSurface;

  const AppSurfaces({
    required this.card,
    required this.cardMuted,
    required this.dialog,
    required this.border,
    required this.borderStrong,
    required this.divider,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.iconMuted,
    required this.accent,
    required this.success,
    required this.warning,
    required this.danger,
    required this.inputFill,
    required this.shadow,
    required this.barrier,
    required this.shimmerBase,
    required this.shimmerHighlight,
    required this.inverseSurface,
    required this.onInverseSurface,
  });

  /// Light-mode tokens.
  static const AppSurfaces light = AppSurfaces(
    card: Color(0xFFFFFFFF),
    cardMuted: Color(0xFFF1F3F5),
    dialog: Color(0xFFFFFFFF),
    border: Color(0xFFE6E8EB),
    borderStrong: Color(0xFFD5D9DE),
    divider: Color(0xFFEDEFF2),
    textPrimary: Color(0xDD000000),
    textSecondary: Color(0xFF5F6672),
    textTertiary: Color(0xFF8A9099),
    iconMuted: Color(0xFF9AA0A8),
    accent: Color(0xFFC03355),
    success: Color(0xFF2E7D32),
    warning: Color(0xFFE07C00),
    danger: Color(0xFFD32F2F),
    inputFill: Color(0xFFF7F8FA),
    shadow: Color(0x0D000000),
    barrier: Color(0x8A000000),
    shimmerBase: Color(0xFFE4E6EA),
    shimmerHighlight: Color(0xFFF4F5F7),
    inverseSurface: Color(0xFF000000),
    onInverseSurface: Color(0xFFFFFFFF),
  );

  /// Dark-mode tokens.
  ///
  /// Elevation is expressed as lightness, not shadow: the scaffold is
  /// `#1C1C1C`, cards step up to `#2C2C2C`, dialogs to `#333333`. Shadows in
  /// dark mode only deepen the separation, they never create it.
  static const AppSurfaces dark = AppSurfaces(
    card: Color(0xFF2C2C2C),
    cardMuted: Color(0xFF383838),
    dialog: Color(0xFF333333),
    border: Color(0xFF3F3F3F),
    borderStrong: Color(0xFF505050),
    divider: Color(0xFF3A3A3A),
    textPrimary: Color(0xFFF1F2F5),
    textSecondary: Color(0xFFA9B0BD),
    textTertiary: Color(0xFF7B828F),
    iconMuted: Color(0xFF8A919E),
    accent: Color(0xFFC03355),
    success: Color(0xFF6BD48C),
    warning: Color(0xFFF3B24A),
    danger: Color(0xFFF07A7A),
    inputFill: Color(0xFF383838),
    shadow: Color(0x66000000),
    barrier: Color(0xB3000000),
    shimmerBase: Color(0xFF383838),
    shimmerHighlight: Color(0xFF454545),
    inverseSurface: Color(0xFFFFFFFF),
    onInverseSurface: Color(0xFF000000),
  );

  /// Standard drop shadow for a card resting on the scaffold.
  List<BoxShadow> get cardShadow => [
    BoxShadow(color: shadow, blurRadius: 10, offset: const Offset(0, 4)),
  ];

  /// Softer, wider shadow for grouped/section cards.
  List<BoxShadow> get sectionShadow => [
    BoxShadow(
      color: shadow,
      blurRadius: 16,
      spreadRadius: 2,
      offset: const Offset(0, 6),
    ),
  ];

  /// Pronounced shadow for floating surfaces (dialogs, hero cards).
  List<BoxShadow> get floatingShadow => [
    BoxShadow(color: shadow, blurRadius: 20, offset: const Offset(0, 10)),
  ];

  @override
  AppSurfaces copyWith({
    Color? card,
    Color? cardMuted,
    Color? dialog,
    Color? border,
    Color? borderStrong,
    Color? divider,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? iconMuted,
    Color? accent,
    Color? success,
    Color? warning,
    Color? danger,
    Color? inputFill,
    Color? shadow,
    Color? barrier,
    Color? shimmerBase,
    Color? shimmerHighlight,
    Color? inverseSurface,
    Color? onInverseSurface,
  }) {
    return AppSurfaces(
      card: card ?? this.card,
      cardMuted: cardMuted ?? this.cardMuted,
      dialog: dialog ?? this.dialog,
      border: border ?? this.border,
      borderStrong: borderStrong ?? this.borderStrong,
      divider: divider ?? this.divider,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      iconMuted: iconMuted ?? this.iconMuted,
      accent: accent ?? this.accent,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      inputFill: inputFill ?? this.inputFill,
      shadow: shadow ?? this.shadow,
      barrier: barrier ?? this.barrier,
      shimmerBase: shimmerBase ?? this.shimmerBase,
      shimmerHighlight: shimmerHighlight ?? this.shimmerHighlight,
      inverseSurface: inverseSurface ?? this.inverseSurface,
      onInverseSurface: onInverseSurface ?? this.onInverseSurface,
    );
  }

  @override
  AppSurfaces lerp(ThemeExtension<AppSurfaces>? other, double t) {
    if (other is! AppSurfaces) return this;
    return AppSurfaces(
      card: Color.lerp(card, other.card, t)!,
      cardMuted: Color.lerp(cardMuted, other.cardMuted, t)!,
      dialog: Color.lerp(dialog, other.dialog, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderStrong: Color.lerp(borderStrong, other.borderStrong, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      iconMuted: Color.lerp(iconMuted, other.iconMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      inputFill: Color.lerp(inputFill, other.inputFill, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
      barrier: Color.lerp(barrier, other.barrier, t)!,
      shimmerBase: Color.lerp(shimmerBase, other.shimmerBase, t)!,
      shimmerHighlight: Color.lerp(
        shimmerHighlight,
        other.shimmerHighlight,
        t,
      )!,
      inverseSurface: Color.lerp(inverseSurface, other.inverseSurface, t)!,
      onInverseSurface: Color.lerp(
        onInverseSurface,
        other.onInverseSurface,
        t,
      )!,
    );
  }
}

/// Convenience accessors for the surface tokens.
extension AppSurfacesX on BuildContext {
  /// The [AppSurfaces] tokens for the active theme.
  ///
  /// Falls back to the light/dark defaults if a widget is built under a
  /// [ThemeData] that has not registered the extension (e.g. in a test that
  /// uses a bare `ThemeData()`).
  AppSurfaces get surfaces {
    final theme = Theme.of(this);
    return theme.extension<AppSurfaces>() ??
        (theme.brightness == Brightness.dark
            ? AppSurfaces.dark
            : AppSurfaces.light);
  }

  /// Whether the active theme is dark. Prefer [surfaces] over branching on
  /// this, but it remains useful for asset and semantic-colour swaps.
  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;
}
