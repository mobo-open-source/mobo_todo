import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/features/profile/pages/profile_detail_screen.dart';
import 'package:mobo_todo/features/profile/providers/profile_provider.dart';
import 'package:mobo_todo/shared/widgets/dialogs/common_dialog.dart';
import 'package:mobo_todo/shared/widgets/forms/custom_text_field.dart';
import 'package:provider/provider.dart';

/// A profile that is already loaded, so the screen never goes to a server.
class _LoadedProfileProvider extends ProfileProvider {
  _LoadedProfileProvider(this._profile);

  final Map<String, dynamic> _profile;

  @override
  Map<String, dynamic>? get userData => _profile;

  @override
  bool get isLoading => false;

  @override
  Future<Map<String, dynamic>?> loadRelatedCompany() async => null;

  @override
  Future<void> fetchUserProfile({bool forceRefresh = false}) async {}
}

/// The label of a field as plain text, star included.
Finder _label(String text) => find.byWidgetPredicate(
  (widget) => widget is RichText && widget.text.toPlainText() == text,
);

/// The `*` span of a label, if it has one.
TextSpan? _starOf(WidgetTester tester, String labelWithStar) {
  final label = tester.widget<RichText>(_label(labelWithStar));
  TextSpan? star;
  label.text.visitChildren((span) {
    if (span is TextSpan && span.text == ' *') star = span;
    return true;
  });
  return star;
}

void main() {
  group('CustomTextField', () {
    Future<void> pumpField(
      WidgetTester tester, {
      required bool isRequired,
      required bool isDark,
    }) {
      return tester.pumpWidget(
        MaterialApp(
          theme: isDark ? AppTheme.darkTheme : AppTheme.lightTheme,
          home: Scaffold(
            body: CustomTextField(
              controller: TextEditingController(),
              labelText: 'Street Address',
              isRequired: isRequired,
              isDark: isDark,
            ),
          ),
        ),
      );
    }

    for (final isDark in [false, true]) {
      final theme = isDark ? 'dark' : 'light';

      testWidgets('a required label carries a red bold star ($theme)', (
        tester,
      ) async {
        await pumpField(tester, isRequired: true, isDark: isDark);

        expect(_label('Street Address *'), findsOneWidget);
        final star = _starOf(tester, 'Street Address *')!;
        expect(star.style!.color, StatusColors.statusRed);
        expect(star.style!.fontWeight, FontWeight.bold);
      });

      testWidgets('an optional label has none ($theme)', (tester) async {
        await pumpField(tester, isRequired: false, isDark: isDark);

        expect(_label('Street Address'), findsOneWidget);
        expect(find.textContaining('*', findRichText: true), findsNothing);
      });
    }

    testWidgets('keeps the label colour for the text, not the star', (
      tester,
    ) async {
      await pumpField(tester, isRequired: true, isDark: false);

      final label = tester.widget<RichText>(_label('Street Address *'));
      final root = label.text as TextSpan;
      expect(root.children, hasLength(1));
      expect(root.style!.color, isNot(StatusColors.statusRed));
    });
  });

  group('CommonDialog primaryEnabled', () {
    Future<void> pumpDialog(
      WidgetTester tester, {
      required bool primaryEnabled,
      required VoidCallback onPrimary,
      bool withSecondary = true,
    }) {
      return tester.pumpWidget(
        MaterialApp(
          // No ink-sparkle ripple: its shader does not load in the test
          // engine, which fails any test that taps a button.
          theme: AppTheme.lightTheme.copyWith(
            splashFactory: NoSplash.splashFactory,
          ),
          home: Scaffold(
            body: CommonDialog(
              title: 'Edit',
              primaryLabel: 'Save',
              primaryEnabled: primaryEnabled,
              onPrimary: onPrimary,
              secondaryLabel: withSecondary ? 'Cancel' : null,
              onSecondary: withSecondary ? () {} : null,
            ),
          ),
        ),
      );
    }

    ElevatedButton save(WidgetTester tester) => tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Save'),
    );

    testWidgets('is enabled by default', (tester) async {
      var saved = 0;
      await pumpDialog(tester, primaryEnabled: true, onPrimary: () => saved++);

      expect(save(tester).onPressed, isNotNull);
      await tester.tap(find.text('Save'));
      expect(saved, 1);
    });

    testWidgets('disabled, Save is inert', (tester) async {
      var saved = 0;
      await pumpDialog(tester, primaryEnabled: false, onPrimary: () => saved++);

      expect(save(tester).onPressed, isNull);
      await tester.tap(find.text('Save'), warnIfMissed: false);
      expect(saved, 0);
    });

    testWidgets('disabled, a lone primary button is inert too', (tester) async {
      var saved = 0;
      await pumpDialog(
        tester,
        primaryEnabled: false,
        onPrimary: () => saved++,
        withSecondary: false,
      );

      expect(save(tester).onPressed, isNull);
      await tester.tap(find.text('Save'), warnIfMissed: false);
      expect(saved, 0);
    });
  });

  group('Edit Address dialog', () {
    Map<String, dynamic> profile({Object? street = '1 Main St'}) => {
      'id': 7,
      'name': 'Alice',
      'email': 'alice@example.com',
      'street': street,
      'street2': false,
      'city': 'Springfield',
      'zip': '12345',
      'state_id': false,
      'country_id': false,
    };

    Future<void> openDialog(
      WidgetTester tester, {
      Object? street = '1 Main St',
    }) async {
      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ChangeNotifierProvider<ProfileProvider>.value(
          value: _LoadedProfileProvider(profile(street: street)),
          child: MaterialApp(
            theme: AppTheme.lightTheme.copyWith(
              splashFactory: NoSplash.splashFactory,
            ),
            home: const ProfileDetailScreen(),
          ),
        ),
      );
      await tester.pump();

      // The address row only opens its dialog in edit mode.
      await tester.tap(find.widgetWithText(TextButton, 'Edit'));
      await tester.pump();

      await tester.tap(find.textContaining('Springfield'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Edit Address'), findsOneWidget);
    }

    Finder streetField() => find.descendant(
      of: find.ancestor(
        of: _label('Street Address *'),
        matching: find.byType(CustomTextField),
      ),
      matching: find.byType(TextFormField),
    );

    ElevatedButton save(WidgetTester tester) => tester.widget<ElevatedButton>(
      find.descendant(
        of: find.byType(CommonDialog),
        matching: find.widgetWithText(ElevatedButton, 'Save'),
      ),
    );

    testWidgets('marks the street as required and no other field', (
      tester,
    ) async {
      await openDialog(tester);

      expect(_label('Street Address *'), findsOneWidget);
      expect(_label('Street Address 2'), findsOneWidget);
      expect(_label('City'), findsOneWidget);
      expect(_label('ZIP Code'), findsOneWidget);
    });

    testWidgets('Save is enabled while the street is filled in', (
      tester,
    ) async {
      await openDialog(tester);

      expect(save(tester).onPressed, isNotNull);
    });

    testWidgets('Save is off from the start when the street is empty', (
      tester,
    ) async {
      await openDialog(tester, street: false);

      expect(save(tester).onPressed, isNull);
    });

    testWidgets('clearing the street turns Save off, typing turns it on', (
      tester,
    ) async {
      await openDialog(tester);

      await tester.enterText(streetField(), '');
      await tester.pump();
      expect(save(tester).onPressed, isNull);

      await tester.enterText(streetField(), '   ');
      await tester.pump();
      expect(
        save(tester).onPressed,
        isNull,
        reason: 'spaces alone are not a street',
      );

      await tester.enterText(streetField(), '2 High St');
      await tester.pump();
      expect(save(tester).onPressed, isNotNull);
    });

    testWidgets('tapping a disabled Save leaves the dialog open', (
      tester,
    ) async {
      await openDialog(tester, street: false);

      await tester.tap(
        find.descendant(
          of: find.byType(CommonDialog),
          matching: find.text('Save'),
        ),
        warnIfMissed: false,
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Edit Address'), findsOneWidget);
    });

    testWidgets('Cancel still closes it', (tester) async {
      await openDialog(tester, street: false);

      await tester.tap(find.widgetWithText(OutlinedButton, 'Cancel'));
      // The pop animates from its first frame; the dialog's controllers are
      // disposed 400 ms after that.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Edit Address'), findsNothing);
    });
  });
}
