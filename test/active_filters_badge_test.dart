import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/theme/app_surfaces.dart';
import 'package:mobo_todo/shared/widgets/filters/active_filters_badge.dart';

Future<ThemeData> _pumpBadge(
  WidgetTester tester, {
  required int count,
  bool hasGroupBy = false,
  Brightness brightness = Brightness.light,
}) async {
  final theme = ThemeData(brightness: brightness);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: Scaffold(
        body: Builder(
          builder: (context) => ActiveFiltersBadge(
            count: count,
            theme: Theme.of(context),
            hasGroupBy: hasGroupBy,
          ),
        ),
      ),
    ),
  );
  return theme;
}

BoxDecoration _pillDecoration(WidgetTester tester) {
  final container = tester.widget<Container>(
    find.ancestor(of: find.byType(Text), matching: find.byType(Container)).first,
  );
  return container.decoration! as BoxDecoration;
}

void main() {
  group('ActiveFiltersBadge', () {
    testWidgets('reads "<count> Active" when filters are applied', (
      tester,
    ) async {
      await _pumpBadge(tester, count: 3);

      expect(find.text('3 Active'), findsOneWidget);
      expect(find.text('No filters applied'), findsNothing);
    });

    testWidgets('is a solid pill, not an outline', (tester) async {
      // The reference draws this filled so it reads as a state the list is
      // in rather than as something to tap; the version it replaces here
      // was a transparent, outlined capsule.
      await _pumpBadge(tester, count: 2);

      final decoration = _pillDecoration(tester);
      expect(decoration.color, AppSurfaces.light.inverseSurface);
      expect(decoration.border, isNull);
      expect(
        decoration.borderRadius,
        BorderRadius.circular(10),
        reason: 'the reference pill is a rounded rectangle, not a 20px capsule',
      );
    });

    testWidgets('its text contrasts with the fill', (tester) async {
      await _pumpBadge(tester, count: 1);

      final label = tester.widget<Text>(find.text('1 Active'));
      expect(label.style?.color, AppSurfaces.light.onInverseSurface);
      expect(label.style?.fontSize, 12);
      expect(label.style?.fontWeight, FontWeight.w500);
    });

    testWidgets('says so when nothing is applied', (tester) async {
      await _pumpBadge(tester, count: 0);

      expect(find.text('No filters applied'), findsOneWidget);
    });

    testWidgets('stays silent at zero when grouping is in play', (
      tester,
    ) async {
      await _pumpBadge(tester, count: 0, hasGroupBy: true);

      expect(find.text('No filters applied'), findsNothing);
      expect(find.byType(Container), findsNothing);
    });

    testWidgets('works in dark mode', (tester) async {
      await _pumpBadge(tester, count: 4, brightness: Brightness.dark);

      expect(_pillDecoration(tester).color, AppSurfaces.dark.inverseSurface);
      expect(
        tester.widget<Text>(find.text('4 Active')).style?.color,
        AppSurfaces.dark.onInverseSurface,
      );
    });
  });
}
