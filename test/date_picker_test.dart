import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_date_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> openPicker(WidgetTester tester, {bool dark = false}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showMoboDatePicker(
                context: context,
                initialDate: DateTime(2026, 9, 14),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('the calendar carries the brand header, not the default one', (
    tester,
  ) async {
    await openPicker(tester);

    final theme = Theme.of(tester.element(find.byType(DatePickerDialog)));

    // The regression this guards: both forms passed their own inline
    // `builder:` Theme, and when those were dropped each fell back to
    // Material's unbranded picker.
    expect(theme.datePickerTheme.headerBackgroundColor, AppTheme.primaryColor);
    expect(theme.datePickerTheme.headerForegroundColor, Colors.white);
    expect(theme.colorScheme.primary, AppTheme.primaryColor);
    expect(tester.takeException(), isNull);
  });

  testWidgets('§19 — radius 20 and flat', (tester) async {
    await openPicker(tester);

    final theme = Theme.of(tester.element(find.byType(DatePickerDialog)));
    final shape = theme.datePickerTheme.shape as RoundedRectangleBorder;

    expect(shape.borderRadius, BorderRadius.circular(20));
    expect(theme.datePickerTheme.elevation, 0);
  });

  testWidgets('dark mode uses the dark surface, not a white sheet', (
    tester,
  ) async {
    await openPicker(tester, dark: true);

    final theme = Theme.of(tester.element(find.byType(DatePickerDialog)));

    expect(theme.datePickerTheme.backgroundColor, AppTheme.darkSurface);
    expect(theme.colorScheme.onSurface, AppTheme.white);
  });

  group('time picker', () {
    Future<ThemeData> openTimePicker(
      WidgetTester tester, {
      bool dark = false,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showMoboTimePicker(
                  context: context,
                  initialTime: const TimeOfDay(hour: 14, minute: 54),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return Theme.of(tester.element(find.byType(TimePickerDialog)));
    }

    testWidgets('hour/minute and AM-PM take the brand colour', (tester) async {
      final theme = await openTimePicker(tester);
      const selected = {WidgetState.selected};

      // Material 3 draws these from secondaryContainer / tertiaryContainer,
      // which is why overriding only `primary` left a purple minute field
      // and a teal AM/PM selector.
      expect(
        (theme.timePickerTheme.hourMinuteTextColor as WidgetStateColor).resolve(
          selected,
        ),
        AppTheme.primaryColor,
      );
      expect(
        (theme.timePickerTheme.dayPeriodTextColor as WidgetStateColor).resolve(
          selected,
        ),
        AppTheme.primaryColor,
      );
      expect(theme.timePickerTheme.dialHandColor, AppTheme.primaryColor);
      expect(theme.timePickerTheme.entryModeIconColor, AppTheme.primaryColor);
    });

    testWidgets('no Material default purple or teal survives', (tester) async {
      final theme = await openTimePicker(tester);

      expect(theme.colorScheme.primary, AppTheme.primaryColor);
      expect(theme.colorScheme.onSecondaryContainer, AppTheme.primaryColor);
      expect(theme.colorScheme.onTertiaryContainer, AppTheme.primaryColor);
    });

    testWidgets('unselected segments stay neutral', (tester) async {
      final theme = await openTimePicker(tester);

      // A brand tint on both halves would say nothing about which is active.
      expect(
        (theme.timePickerTheme.hourMinuteTextColor as WidgetStateColor).resolve(
          const {},
        ),
        isNot(AppTheme.primaryColor),
      );
    });

    testWidgets('§19 — radius 20 and flat', (tester) async {
      final theme = await openTimePicker(tester);
      final shape = theme.timePickerTheme.shape as RoundedRectangleBorder;

      expect(shape.borderRadius, BorderRadius.circular(20));
      expect(theme.timePickerTheme.elevation, 0);
    });

    testWidgets('dark mode uses the dark surface', (tester) async {
      final theme = await openTimePicker(tester, dark: true);
      expect(theme.timePickerTheme.backgroundColor, AppTheme.darkSurface);
    });
  });

  testWidgets('returns the date the user confirms', (tester) async {
    DateTime? picked;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                picked = await showMoboDatePicker(
                  context: context,
                  initialDate: DateTime(2026, 9, 14),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(picked, DateTime(2026, 9, 14));
  });
}
