import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_surfaces.dart';

/// App-wide colour palette and both [ThemeData]s.
///
/// Token names and values come from the Mobo UI style guide (§1). Widgets
/// read these rather than hard-coding hex values or raw Material colours.
class AppTheme {
  // ── Brand ────────────────────────────────────────────────────────────
  /// Brand colour — AppBar, primary buttons, links, selected states, icons.
  static const Color primaryColor = Color(0xFFC03355);

  /// Secondary/contrast colour.
  static const Color secondaryColor = Color(0xFFFFFFFF);

  /// Pale primary tint used behind tag chips and multi-select chips (§7/§10).
  static const Color primaryTint = Color(0xFFFCE7EE);

  /// Filled priority star — the same yellow in the task list, the task detail
  /// and the task form.
  static const Color priorityStarColor = Color(0xFFFFC107);

  /// Inactive primary button: grey fill with a white label.
  static const Color disabledButtonColor = Color(0xFFBDBDBD);

  // ── Neutrals (light) ─────────────────────────────────────────────────
  /// Primary text (light mode).
  static const Color dark = Color(0xFF101010);

  /// Surfaces (light mode).
  static const Color white = Color(0xFFFFFFFF);

  /// Generic light background.
  static const Color lightGrey = Color(0xFFF3F3F3);

  /// Alias of [lightGrey], kept because the guide names both.
  static const Color background = lightGrey;

  /// Scaffold background (light theme).
  static const Color scaffoldBackground = Color(0xFFFAFAFA);

  /// Primary text.
  static const Color textPrimary = Color(0xFF101010);

  /// Secondary/meta text.
  static const Color textSecondary = Color(0xFF666666);

  /// Hairlines.
  static const Color divider = Color(0xFFE0E0E0);

  /// Reference shadow colour constant — black @ ~10%.
  static const Color shadow = Color(0x1A000000);

  /// Fill for standard text fields and numeric fields (§6).
  static const Color inputFill = Color(0xFFF2F4F6);

  // ── Neutrals (dark) ──────────────────────────────────────────────────
  /// Scaffold background (dark theme).
  static const Color darkScaffoldBackground = Color(0xFF1C1C1C);

  /// Card surface (dark) — the one colour every dark-mode card uses. Matches
  /// `AppSurfaces.dark.card`.
  static const Color darkSurface = Color(0xFF2C2C2C);

  /// Popup menu surface (dark) — §9.
  static const Color darkPopupSurface = Color(0xFF2C2C2E);

  /// Surface colour for a card, resolved for the active [isDark] mode.
  static Color cardColor(bool isDark) => isDark ? darkSurface : white;

  /// Primary text colour, resolved for the active [isDark] mode.
  static Color textPrimaryOn(bool isDark) => isDark ? white : textPrimary;

  /// Page-heading style (app-bar titles): `titleLarge`, semibold, white on
  /// dark and black87 on light. Pages use this rather than their own
  /// [TextStyle] so every heading shares one size.
  static TextStyle? pageTitleStyle(BuildContext context) {
    final theme = Theme.of(context);
    return theme.textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w600,
      color: theme.brightness == Brightness.dark
          ? Colors.white
          : Colors.black87,
    );
  }

  /// Secondary text colour, resolved for the active [isDark] mode.
  static Color textSecondaryOn(bool isDark) =>
      isDark ? Colors.grey[400]! : textSecondary;

  static TextTheme _buildTextTheme(TextTheme base) {
    return base.copyWith(
      displayLarge: GoogleFonts.manrope(textStyle: base.displayLarge),
      displayMedium: GoogleFonts.manrope(textStyle: base.displayMedium),
      displaySmall: GoogleFonts.manrope(textStyle: base.displaySmall),
      headlineLarge: GoogleFonts.manrope(textStyle: base.headlineLarge),
      headlineMedium: GoogleFonts.manrope(textStyle: base.headlineMedium),
      headlineSmall: GoogleFonts.manrope(textStyle: base.headlineSmall),
      titleLarge: GoogleFonts.manrope(textStyle: base.titleLarge),
      titleMedium: GoogleFonts.manrope(textStyle: base.titleMedium),
      titleSmall: GoogleFonts.manrope(textStyle: base.titleSmall),
      bodyLarge: GoogleFonts.manrope(textStyle: base.bodyLarge),
      bodyMedium: GoogleFonts.manrope(textStyle: base.bodyMedium),
      bodySmall: GoogleFonts.manrope(textStyle: base.bodySmall),
      labelLarge: GoogleFonts.manrope(textStyle: base.labelLarge),
      labelMedium: GoogleFonts.manrope(textStyle: base.labelMedium),
      labelSmall: GoogleFonts.manrope(textStyle: base.labelSmall),
    );
  }

  /// Shared across both themes: flat by convention (§3) — elevation 0 and a
  /// transparent shadow on buttons, AppBar and dialogs, with depth coming
  /// only from explicit [BoxShadow]s on containers.
  ///
  /// Padding is deliberately *not* set here. §5's
  /// `padding: EdgeInsets.symmetric(vertical: 12)` belongs to the full-width
  /// primary-button recipe, where the button is wrapped in a
  /// `SizedBox(height: 48)` and stretches edge to edge. Hoisting it into the
  /// global theme applied it to every button in the app, which did two
  /// things it shouldn't: it stripped the horizontal padding from auto-width
  /// buttons, and it shrank the 48px button's content box to 24px, so an
  /// inline loader inside one overflowed. Call sites following the §5 recipe
  /// set that padding themselves.
  static ElevatedButtonThemeData _elevatedButtonTheme() {
    return ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        disabledBackgroundColor: disabledButtonColor,
        disabledForegroundColor: Colors.white,
        elevation: 0,
        shadowColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  static OutlinedButtonThemeData _outlinedButtonTheme() {
    return OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: primaryColor,
        side: const BorderSide(color: primaryColor, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  static InputDecorationTheme _inputDecorationTheme(bool isDark) {
    return InputDecorationTheme(
      filled: true,
      fillColor: isDark ? const Color(0xFF383838) : inputFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      hintStyle: TextStyle(
        fontWeight: FontWeight.w400,
        fontStyle: FontStyle.italic,
        color: isDark ? Colors.grey[400] : Colors.grey[600],
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: primaryColor, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: StatusColors.statusRed, width: 1),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: StatusColors.statusRed, width: 2),
      ),
    );
  }

  static ThemeData lightTheme = ThemeData(
    brightness: Brightness.light,
    primaryColor: primaryColor,
    fontFamily: GoogleFonts.manrope().fontFamily,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primaryColor,
      brightness: Brightness.light,
      primary: primaryColor,
      secondary: secondaryColor,
      surface: white,
    ),
    scaffoldBackgroundColor: scaffoldBackground,
    dividerColor: divider,
    // foregroundColor was white on a white background, which made every
    // AppBar title and back arrow invisible in light mode.
    appBarTheme: AppBarTheme(
      backgroundColor: white,
      surfaceTintColor: Colors.transparent,
      foregroundColor: textPrimary,
      elevation: 0,
      shadowColor: Colors.transparent,
      // Same as pageTitleStyle: titleLarge (22), semibold.
      titleTextStyle: GoogleFonts.manrope(
        color: Colors.black87,
        fontSize: 22,
        fontWeight: FontWeight.w600,
      ),
      iconTheme: IconThemeData(color: textPrimary),
    ),
    elevatedButtonTheme: _elevatedButtonTheme(),
    outlinedButtonTheme: _outlinedButtonTheme(),
    inputDecorationTheme: _inputDecorationTheme(false),
    // §9 — plain white menu, no surface tint, elevation 4.
    popupMenuTheme: PopupMenuThemeData(
      color: white,
      surfaceTintColor: Colors.transparent,
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    // MenuAnchor/MenuItemButton (e.g. the description editor's heading
    // dropdown) don't read popupMenuTheme — without this they fall back to
    // Material's own default menu surface instead of the app's.
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(white),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(4),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    ),
    // §19 — dialogs are fully rounded at radius 20 and carry no elevation.
    dialogTheme: DialogThemeData(
      backgroundColor: white,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    // §19 — sheets are top-rounded only, which is what distinguishes them
    // from a dialog.
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
    ),
    primaryTextTheme: _buildTextTheme(const TextTheme()),
    textTheme: _buildTextTheme(const TextTheme()),
    extensions: const <ThemeExtension<dynamic>>[
      StatusColors.light,
      AppSurfaces.light,
    ],
  );

  static ThemeData darkTheme = ThemeData(
    brightness: Brightness.dark,
    primaryColor: primaryColor,
    fontFamily: GoogleFonts.manrope().fontFamily,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primaryColor,
      brightness: Brightness.dark,
      primary: primaryColor,
      secondary: secondaryColor,
      surface: darkSurface,
    ),
    scaffoldBackgroundColor: darkScaffoldBackground,
    dividerColor: const Color(0xFF3A3A3A),
    // Was hard-coded to a white background with white foreground, giving the
    // dark theme a blinding white AppBar with invisible text on it.
    appBarTheme: AppBarTheme(
      backgroundColor: darkScaffoldBackground,
      surfaceTintColor: Colors.transparent,
      foregroundColor: white,
      elevation: 0,
      shadowColor: Colors.transparent,
      titleTextStyle: GoogleFonts.manrope(
        color: white,
        fontSize: 22,
        fontWeight: FontWeight.w600,
      ),
      iconTheme: IconThemeData(color: white),
    ),
    elevatedButtonTheme: _elevatedButtonTheme(),
    outlinedButtonTheme: _outlinedButtonTheme(),
    inputDecorationTheme: _inputDecorationTheme(true),
    popupMenuTheme: PopupMenuThemeData(
      color: darkPopupSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(darkPopupSurface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(4),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: darkSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shadowColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
    ),
    primaryTextTheme: _buildTextTheme(const TextTheme()),
    textTheme: _buildTextTheme(const TextTheme()),
    extensions: const <ThemeExtension<dynamic>>[
      StatusColors.dark,
      AppSurfaces.dark,
    ],
  );
}

/// Semantic/status colours (§1).
///
/// Every status or stage indicator resolves its colour through here rather
/// than reaching for `Colors.green`/`Colors.orange` directly, so the same
/// state reads the same way on every screen.
///
/// Registered as a [ThemeExtension] on both themes so the info/success/
/// warning/error tint pairs can differ per mode; the six status constants are
/// mode-independent and are exposed as plain statics.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  /// approved, done, posted, won, paid, planned.
  ///
  /// Material green 500, kept as a plain token rather than the `Colors.green`
  /// swatch.
  static const Color statusGreen = Color(0xFF4CAF50);

  /// sent, qualified, in-progress/proposal.
  static const Color statusBlue = Color(0xFF3B82F6);

  /// draft.
  static const Color statusOrange = Color(0xFFF97316);

  /// cancelled, lost.
  static const Color statusRed = Color(0xFFEF4444);

  /// locked/done (secondary "complete" state).
  static const Color statusTeal = Color(0xFF14B8A6);

  /// unknown/default fallback.
  static const Color statusGrey = Color(0xFF6B7280);

  /// Pastel icon colour for an informational tinted chip (§16).
  final Color infoIcon;

  /// 12–20% alpha background behind [infoIcon].
  final Color infoIconBackground;

  /// Page-level informational background.
  final Color infoBackground;

  final Color successIcon;
  final Color successIconBackground;
  final Color successBackground;

  final Color warningIcon;
  final Color warningIconBackground;
  final Color warningBackground;

  final Color errorIcon;
  final Color errorIconBackground;
  final Color errorBackground;

  const StatusColors({
    required this.infoIcon,
    required this.infoIconBackground,
    required this.infoBackground,
    required this.successIcon,
    required this.successIconBackground,
    required this.successBackground,
    required this.warningIcon,
    required this.warningIconBackground,
    required this.warningBackground,
    required this.errorIcon,
    required this.errorIconBackground,
    required this.errorBackground,
  });

  static const StatusColors light = StatusColors(
    infoIcon: statusBlue,
    infoIconBackground: Color(0x1F3B82F6),
    infoBackground: Color(0xFFEFF6FF),
    successIcon: statusGreen,
    successIconBackground: Color(0x1F00A63E),
    successBackground: Color(0xFFECFDF3),
    warningIcon: statusOrange,
    warningIconBackground: Color(0x1FF97316),
    warningBackground: Color(0xFFFFF7ED),
    errorIcon: statusRed,
    errorIconBackground: Color(0x1FEF4444),
    errorBackground: Color(0xFFFEF2F2),
  );

  static const StatusColors dark = StatusColors(
    infoIcon: Color(0xFF7FB1FF),
    infoIconBackground: Color(0x333B82F6),
    infoBackground: Color(0xFF1B2434),
    successIcon: Color(0xFF6BD48C),
    successIconBackground: Color(0x3300A63E),
    successBackground: Color(0xFF16261D),
    warningIcon: Color(0xFFF3B24A),
    warningIconBackground: Color(0x33F97316),
    warningBackground: Color(0xFF2A2016),
    errorIcon: Color(0xFFF07A7A),
    errorIconBackground: Color(0x33EF4444),
    errorBackground: Color(0xFF2A1A1A),
  );

  /// The semantic colour for an Odoo state/stage key.
  ///
  /// Covers the `project.task` states this app reads plus the generic
  /// document states the guide lists, so any screen showing a state gets a
  /// consistent colour without inventing its own map.
  static Color forState(String? state) {
    switch (state?.toLowerCase().trim()) {
      case 'done':
      case '1_done':
      case '03_approved':
      case 'approved':
      case 'posted':
      case 'paid':
      case 'won':
      case 'planned':
      case 'sale':
        return statusGreen;

      case 'in_progress':
      case '01_in_progress':
      case 'sent':
      case 'qualified':
      case 'proposal':
      case 'assigned':
      case 'open':
      case 'inbox':
        return statusBlue;

      case 'draft':
      case 'new':
      case 'waiting':
      case 'confirmed':
      case '04_waiting_normal':
      case '02_changes_requested':
        return statusOrange;

      case 'cancel':
      case 'cancelled':
      case 'canceled':
      case '1_canceled':
      case 'lost':
        return statusRed;

      case 'locked':
      case 'closed':
        return statusTeal;

      default:
        return statusGrey;
    }
  }

  /// The semantic colour for an `activity_state` on `mail.activity`.
  ///
  /// Odoo reports three states — `planned`, `today`, `overdue` — and this app
  /// draws each of them in several places: the activity card's badge, its
  /// type-icon circle, the task card's activity indicator, and the activity
  /// overlay's summary. Every one of those used to carry its own
  /// `Colors.green`/`Colors.orange`/`Colors.red` ladder, so the same activity
  /// could be drawn in two different colours on one screen — the badge and
  /// the icon beside it had already drifted apart.
  ///
  /// Mapping follows §1: green is the "planned" semantic, orange the warning
  /// one, red the error one, grey the unknown fallback.
  static Color forActivityState(String? activityState) {
    switch (activityState?.toLowerCase().trim()) {
      case 'planned':
      case 'tomorrow':
        return statusGreen;
      case 'today':
        return statusOrange;
      case 'overdue':
      case 'late':
        return statusRed;
      default:
        return statusGrey;
    }
  }

  /// The most urgent state represented by a set of activity counts.
  ///
  /// The summary widgets colour themselves from counts rather than a single
  /// record — "does this task have anything overdue?" — and each had its own
  /// copy of the same overdue > today > planned ladder. Routing them through
  /// here means a count-driven badge and a record-driven one can't disagree.
  static String activityStateForCounts({
    required int overdue,
    required int today,
  }) {
    if (overdue > 0) return 'overdue';
    if (today > 0) return 'today';
    return 'planned';
  }

  /// The label shown for an `activity_state`, so the wording matches the
  /// colour everywhere too.
  static String labelForActivityState(String? activityState) {
    switch (activityState?.toLowerCase().trim()) {
      case 'planned':
        return 'Planned';
      case 'tomorrow':
        return 'Tomorrow';
      case 'today':
        return 'Today';
      case 'overdue':
      case 'late':
        return 'Overdue';
      default:
        return '';
    }
  }

  /// The canonical status badge (§10): no border, radius 18, 11px w600 text,
  /// a 12%-alpha tint of [color] in light mode and a flat white wash in dark.
  ///
  /// Pass [color] to override the colour resolved from [label].
  static Widget buildStatusBadge(
    BuildContext context,
    String label, {
    Color? color,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statusColor = color ?? forState(label);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withOpacity(0.15)
            : statusColor.withOpacity(0.12),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white : statusColor,
          letterSpacing: 0.1,
        ),
      ),
    );
  }

  /// The [StatusColors] for the active theme, falling back to the light
  /// tokens if a widget is built under a bare [ThemeData] (e.g. in a test).
  static StatusColors of(BuildContext context) =>
      Theme.of(context).extension<StatusColors>() ??
      (Theme.of(context).brightness == Brightness.dark ? dark : light);

  @override
  StatusColors copyWith({
    Color? infoIcon,
    Color? infoIconBackground,
    Color? infoBackground,
    Color? successIcon,
    Color? successIconBackground,
    Color? successBackground,
    Color? warningIcon,
    Color? warningIconBackground,
    Color? warningBackground,
    Color? errorIcon,
    Color? errorIconBackground,
    Color? errorBackground,
  }) {
    return StatusColors(
      infoIcon: infoIcon ?? this.infoIcon,
      infoIconBackground: infoIconBackground ?? this.infoIconBackground,
      infoBackground: infoBackground ?? this.infoBackground,
      successIcon: successIcon ?? this.successIcon,
      successIconBackground:
          successIconBackground ?? this.successIconBackground,
      successBackground: successBackground ?? this.successBackground,
      warningIcon: warningIcon ?? this.warningIcon,
      warningIconBackground:
          warningIconBackground ?? this.warningIconBackground,
      warningBackground: warningBackground ?? this.warningBackground,
      errorIcon: errorIcon ?? this.errorIcon,
      errorIconBackground: errorIconBackground ?? this.errorIconBackground,
      errorBackground: errorBackground ?? this.errorBackground,
    );
  }

  @override
  StatusColors lerp(ThemeExtension<StatusColors>? other, double t) {
    if (other is! StatusColors) return this;
    return StatusColors(
      infoIcon: Color.lerp(infoIcon, other.infoIcon, t)!,
      infoIconBackground: Color.lerp(
        infoIconBackground,
        other.infoIconBackground,
        t,
      )!,
      infoBackground: Color.lerp(infoBackground, other.infoBackground, t)!,
      successIcon: Color.lerp(successIcon, other.successIcon, t)!,
      successIconBackground: Color.lerp(
        successIconBackground,
        other.successIconBackground,
        t,
      )!,
      successBackground: Color.lerp(
        successBackground,
        other.successBackground,
        t,
      )!,
      warningIcon: Color.lerp(warningIcon, other.warningIcon, t)!,
      warningIconBackground: Color.lerp(
        warningIconBackground,
        other.warningIconBackground,
        t,
      )!,
      warningBackground: Color.lerp(
        warningBackground,
        other.warningBackground,
        t,
      )!,
      errorIcon: Color.lerp(errorIcon, other.errorIcon, t)!,
      errorIconBackground: Color.lerp(
        errorIconBackground,
        other.errorIconBackground,
        t,
      )!,
      errorBackground: Color.lerp(errorBackground, other.errorBackground, t)!,
    );
  }
}

/// The three shadow tokens from §3.
///
/// Depth comes only from these, never from Material `elevation`.
class AppShadows {
  const AppShadows._();

  /// Standard "flat card" shadow — list items, list-style cards, form cards.
  static const BoxShadow cardShadow = BoxShadow(
    color: Color(0x0D000000), // black @ 5%
    offset: Offset(0, 6),
    blurRadius: 16,
    spreadRadius: 2,
  );

  /// "Panel" shadow — bigger surfaces like chart containers and dashboard
  /// sections.
  static BoxShadow panelShadow(bool isDark) => BoxShadow(
    color: isDark ? Colors.black26 : Colors.black.withOpacity(0.08),
    blurRadius: 12,
    offset: const Offset(0, 4),
  );

  /// Diffuse shadow for the dashboard's count tiles.
  ///
  /// Lighter and wider than [cardShadow] — 3% rather than 5%, a 24px blur, and
  /// no spread — so it fades into the page instead of reading as a band under
  /// the tile. The tiles sit in a horizontal scroll view that clips at its
  /// padding; at this intensity the tail that gets clipped is below what the
  /// eye can see.
  static const List<BoxShadow> statTileShadow = [
    BoxShadow(
      color: Color(0x08000000), // black @ 3%
      offset: Offset(0, 4),
      blurRadius: 24,
    ),
  ];

  /// Soft shadow for pill-shaped search bars only.
  static const BoxShadow searchShadow = BoxShadow(
    color: Color(0x0A000000), // black @ 4%
    offset: Offset(3, 11),
    blurRadius: 8.5,
    spreadRadius: -3,
  );
}
