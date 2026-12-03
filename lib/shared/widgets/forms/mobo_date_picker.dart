import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Shows the app's date picker.
///
/// Every date field goes through this rather than calling [showDatePicker]
/// directly, so the calendar looks the same on the task form and the
/// activity form. Both used to pass their own inline `builder:` with a
/// copied `Theme` override; when those were dropped during a refactor each
/// screen silently fell back to Material's default picker — a washed-out
/// dialog with none of the brand colours.
///
/// Styling follows §19 (dialog radius 20, flat) and §1 (brand primary for
/// the header and the selected day).
Future<DateTime?> showMoboDatePicker({
  required BuildContext context,
  DateTime? initialDate,
  DateTime? firstDate,
  DateTime? lastDate,
  String? helpText,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final primary = Theme.of(context).primaryColor;

  final surface = isDark ? AppTheme.darkSurface : AppTheme.white;
  final onSurface = isDark ? AppTheme.white : AppTheme.textPrimary;

  return showDatePicker(
    context: context,
    initialDate: initialDate ?? DateTime.now(),
    firstDate: firstDate ?? DateTime(2000),
    lastDate: lastDate ?? DateTime(2100),
    helpText: helpText,
    builder: (context, child) {
      return Theme(
        data: Theme.of(context).copyWith(
          colorScheme:
              (isDark ? const ColorScheme.dark() : const ColorScheme.light())
                  .copyWith(
                    primary: primary,
                    onPrimary: Colors.white,
                    surface: surface,
                    onSurface: onSurface,
                  ),
          datePickerTheme: DatePickerThemeData(
            backgroundColor: surface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            shadowColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            // The brand header the default picker does not draw.
            headerBackgroundColor: primary,
            headerForegroundColor: Colors.white,
            // The hairline under the header reads as clutter against a
            // coloured header.
            dividerColor: Colors.transparent,
            dayStyle: const TextStyle(fontWeight: FontWeight.w500),
            todayBorder: BorderSide(color: primary, width: 1.5),
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              foregroundColor: primary,
              textStyle: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ),
        child: child ?? const SizedBox.shrink(),
      );
    },
  );
}

/// Shows the app's date picker followed by its time picker, returning the
/// combined local [DateTime].
///
/// Returns null if the user backs out of either step. Both dialogs carry the
/// same theme, so the two halves of picking a deadline look like one flow.
Future<DateTime?> showMoboDateTimePicker({
  required BuildContext context,
  DateTime? initialDateTime,
  DateTime? firstDate,
  DateTime? lastDate,
}) async {
  final seed = initialDateTime ?? DateTime.now();

  final date = await showMoboDatePicker(
    context: context,
    initialDate: seed,
    firstDate: firstDate,
    lastDate: lastDate,
  );
  if (date == null || !context.mounted) return null;

  final time = await showMoboTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(seed),
  );
  // Backing out of the time step cancels the whole edit rather than silently
  // storing midnight, which would be a deadline the user never chose.
  if (time == null) return null;

  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

/// Shows the app's time picker, themed to match [showMoboDatePicker].
///
/// Every surface is set explicitly. Overriding only `primary` on the colour
/// scheme is not enough: the time picker also draws from `secondaryContainer`
/// and `tertiaryContainer`, so Material 3's default purple hour/minute field
/// and teal AM/PM selector came through untouched.
Future<TimeOfDay?> showMoboTimePicker({
  required BuildContext context,
  TimeOfDay? initialTime,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final primary = Theme.of(context).primaryColor;

  final surface = isDark ? AppTheme.darkSurface : AppTheme.white;
  final onSurface = isDark ? AppTheme.white : AppTheme.textPrimary;
  final neutralFill = isDark ? Colors.grey[850]! : AppTheme.inputFill;

  // WidgetStateColor rather than WidgetStateProperty: these slots are typed
  // as Color?, and WidgetStateColor is itself a Color that resolves per
  // state.
  WidgetStateColor selectedTinted() => WidgetStateColor.resolveWith((states) {
    return states.contains(WidgetState.selected)
        ? Color.alphaBlend(
            primary.withValues(alpha: isDark ? 0.32 : 0.12),
            surface,
          )
        : neutralFill;
  });

  WidgetStateColor selectedText() => WidgetStateColor.resolveWith((states) {
    return states.contains(WidgetState.selected) ? primary : onSurface;
  });

  return showTimePicker(
    context: context,
    initialTime: initialTime ?? TimeOfDay.now(),
    builder: (context, child) {
      final base = isDark
          ? const ColorScheme.dark()
          : const ColorScheme.light();

      return Theme(
        data: Theme.of(context).copyWith(
          colorScheme: base.copyWith(
            primary: primary,
            onPrimary: Colors.white,
            surface: surface,
            onSurface: onSurface,
            // The two the time picker reaches for directly.
            secondaryContainer: primary.withValues(alpha: 0.12),
            onSecondaryContainer: primary,
            tertiaryContainer: primary.withValues(alpha: 0.12),
            onTertiaryContainer: primary,
          ),
          timePickerTheme: TimePickerThemeData(
            backgroundColor: surface,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            helpTextStyle: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppTheme.textSecondaryOn(isDark),
            ),

            // Hour / minute fields.
            hourMinuteColor: selectedTinted(),
            hourMinuteTextColor: selectedText(),
            hourMinuteShape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),

            // AM / PM selector.
            dayPeriodColor: selectedTinted(),
            dayPeriodTextColor: selectedText(),
            dayPeriodShape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: primary.withValues(alpha: 0.4)),
            ),
            dayPeriodBorderSide: BorderSide(
              color: primary.withValues(alpha: 0.4),
            ),

            // Dial.
            dialBackgroundColor: neutralFill,
            dialHandColor: primary,
            dialTextColor: WidgetStateColor.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? Colors.white
                  : onSurface,
            ),

            entryModeIconColor: primary,
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              foregroundColor: primary,
              textStyle: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ),
        child: child ?? const SizedBox.shrink(),
      );
    },
  );
}
