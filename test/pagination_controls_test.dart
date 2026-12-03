import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/shared/widgets/pagination/pagination_controls.dart';

Widget _harness({
  required bool canPrevious,
  required bool canNext,
  String text = '1-14/14',
}) {
  return MaterialApp(
    theme: AppTheme.lightTheme,
    home: Scaffold(
      body: Center(
        child: PaginationControls(
          isDark: false,
          theme: AppTheme.lightTheme,
          paginationText: text,
          canGoToPreviousPage: canPrevious,
          canGoToNextPage: canNext,
          onPreviousPage: () {},
          onNextPage: () {},
        ),
      ),
    ),
  );
}

void main() {
  group('PaginationControls', () {
    testWidgets('hides entirely when everything fits on one page', (
      tester,
    ) async {
      // Both arrows disabled means there is nothing to page through — the
      // counter pill and two dead buttons were pure noise on every list
      // short enough to fit on a single page.
      await tester.pumpWidget(
        _harness(canPrevious: false, canNext: false, text: '1-14/14'),
      );

      expect(find.text('1-14/14'), findsNothing);
      expect(find.byIcon(Icons.chevron_left), findsNothing);
      expect(find.byIcon(Icons.chevron_right), findsNothing);
      expect(find.byType(PaginationControls), findsOneWidget);
    });

    testWidgets('hides when the list is empty too', (tester) async {
      await tester.pumpWidget(
        _harness(canPrevious: false, canNext: false, text: '0-0/0'),
      );

      expect(find.text('0-0/0'), findsNothing);
    });

    testWidgets('shows when there is a next page', (tester) async {
      await tester.pumpWidget(
        _harness(canPrevious: false, canNext: true, text: '1-40/58'),
      );

      expect(find.text('1-40/58'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_left), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    });

    testWidgets('shows when there is a previous page', (tester) async {
      await tester.pumpWidget(
        _harness(canPrevious: true, canNext: false, text: '41-58/58'),
      );

      expect(find.text('41-58/58'), findsOneWidget);
    });
  });
}
