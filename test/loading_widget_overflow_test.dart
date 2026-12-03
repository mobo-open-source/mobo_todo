import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/features/login/pages/login_layout.dart';
import 'package:mobo_todo/shared/widgets/loaders/loading_widget.dart';

/// Regression tests for the RenderFlex overflow raised by an inline
/// [LoadingWidget] inside a fixed-height login button.
void main() {
  Widget wrap(Widget child, {ThemeData? theme}) {
    return MaterialApp(
      theme: theme ?? AppTheme.lightTheme,
      home: Scaffold(body: Center(child: child)),
    );
  }

  testWidgets(
    'LoginButton in its loading state does not overflow at height 48',
    (tester) async {
      await tester.pumpWidget(
        wrap(
          SizedBox(
            width: 300,
            child: LoginButton(
              text: 'Sign In',
              isLoading: true,
              onPressed: () {},
              loadingWidget: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Text('Signing In'),
                  SizedBox(width: 12),
                  LoadingWidget(
                    color: Colors.white,
                    size: 24,
                    variant: LoadingVariant.staggeredDots,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'LoadingWidget scales down instead of overflowing a tighter parent',
    (tester) async {
      // The exact shape of the reported failure: a 28px loader given only
      // 24px of height.
      await tester.pumpWidget(
        wrap(
          const SizedBox(
            height: 24,
            child: LoadingWidget(
              color: Colors.white,
              size: 28,
              variant: LoadingVariant.staggeredDots,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('LoadingWidget still renders its message when given one', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(const LoadingWidget(message: 'Loading tasks', size: 40)),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Loading tasks'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a 48px LoginButton gives its loading row the full height, not a '
      'padding-shrunk 24px box', (tester) async {
    // The regression this pins: with §5's `vertical: 12` hoisted into the
    // global theme, the row was clamped to 24px and a 28px loader
    // overflowed by exactly 4px. The row must now take its natural height.
    await tester.pumpWidget(
      wrap(
        SizedBox(
          width: 320,
          child: LoginButton(
            text: 'Add Account',
            isLoading: true,
            onPressed: () {},
            loadingWidget: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                Text('Adding Account'),
                SizedBox(width: 12),
                LoadingWidget(
                  color: Colors.white,
                  size: 28,
                  variant: LoadingVariant.staggeredDots,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.getSize(find.byType(ElevatedButton)).height, 48);
    expect(tester.getSize(find.byType(Row).first).height, 28);
    expect(tester.takeException(), isNull);
  });

  test('button themes impose no padding that shrinks a 48px button', () {
    // §5's `vertical: 12` belongs to the full-width primary-button recipe,
    // not the global theme. As a global default it left a 48px button only
    // 24px of content height, which is what overflowed the inline loader.
    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      expect(theme.elevatedButtonTheme.style?.padding, isNull);
      expect(theme.outlinedButtonTheme.style?.padding, isNull);
    }
  });

  testWidgets('dark theme AppBar does not paint white-on-white', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const Scaffold(body: SizedBox()),
      ),
    );

    final appBarTheme = AppTheme.darkTheme.appBarTheme;
    expect(appBarTheme.backgroundColor, isNot(appBarTheme.foregroundColor));
    expect(appBarTheme.backgroundColor, AppTheme.darkScaffoldBackground);

    final lightAppBar = AppTheme.lightTheme.appBarTheme;
    expect(lightAppBar.backgroundColor, isNot(lightAppBar.foregroundColor));
  });
}
