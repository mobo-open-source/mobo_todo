import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/shared/widgets/pagination/pagination_controls.dart';
import 'package:mobo_todo/shared/widgets/search/mobo_search_filter_bar.dart';

/// The task screen declares `PreferredSize(Size.fromHeight(116))` for this
/// bar. If the bar grows past that the AppBar clips it, so the height is
/// pinned here rather than left to arithmetic in a comment.
const double kDeclaredHeaderHeight = 116;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpBar(WidgetTester tester, {required bool dark}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        home: Scaffold(
          // Exactly what AppBar.bottom does: hand the bar a tight box of the
          // declared height. If its content needs more, this overflows —
          // which is the failure being guarded against.
          body: SizedBox(
            height: kDeclaredHeaderHeight,
            child: MoboSearchFilterBar(
              title: 'Task',
              controller: TextEditingController(),
              onChanged: (_) {},
              onFilterPressed: () {},
              leading: const Text('No filters applied'),
              trailing: PaginationControls(
                isDark: dark,
                theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
                paginationText: '1-40/58',
                canGoToPreviousPage: false,
                canGoToNextPage: true,
                onPreviousPage: () {},
                onNextPage: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('bar fits the declared header height ($mode)', (tester) async {
      await pumpBar(tester, dark: dark);

      expect(
        tester.takeException(),
        isNull,
        reason:
            'MoboSearchFilterBar overflowed the ${kDeclaredHeaderHeight}px '
            'that all_task_screen reserves for it',
      );
    });
  }

  testWidgets('search field and filter button keep the reference geometry', (
    tester,
  ) async {
    await pumpBar(tester, dark: false);

    // The field is 48 tall; the filter button is a separate 48x48 square
    // beside it, not an icon tucked inside the field.
    final fieldHeight = tester.getSize(find.byType(TextField)).height;
    expect(fieldHeight, 48);

    expect(find.byType(InkWell), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hint reads "Search by <title>" and clears on focus', (
    tester,
  ) async {
    await pumpBar(tester, dark: false);

    expect(find.text('Search by Task'), findsOneWidget);

    await tester.tap(find.byType(TextField));
    await tester.pump();

    expect(find.text('Search by Task'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
