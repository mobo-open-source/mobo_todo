import 'package:flutter/material.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/shared/widgets/dialogs/rating_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pumpDialog(
    WidgetTester tester, {
    void Function(double, String)? onGood,
    void Function(double, String)? onBad,
    VoidCallback? onAskLater,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: CustomRatingDialog(
            onGoodReview: onGood ?? (_, __) {},
            onBadReview: onBad ?? (_, __) {},
            onAskLater: onAskLater,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('renders the reference layout', (tester) async {
    await pumpDialog(tester);

    expect(find.text("How's your experience?"), findsOneWidget);
    expect(
      find.text('Your feedback helps us improve\nand serve you better.'),
      findsOneWidget,
    );
    expect(find.byType(RatingBar), findsOneWidget);
    expect(find.text('Submit'), findsOneWidget);
    expect(find.text('Skip for Now'), findsOneWidget);

    // A 28px rounded card, not the 4px header-banner dialog this replaced.
    final dialog = tester.widget<Dialog>(find.byType(Dialog));
    final shape = dialog.shape as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(28));
  });

  testWidgets('the comment box only appears below 4 stars', (tester) async {
    await pumpDialog(tester);

    // Opens at 5 stars, so no comment box.
    expect(find.byType(TextField), findsNothing);

    // Tap the second star.
    final stars = find.byIcon(Icons.star_rounded);
    await tester.tap(stars.at(1));
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Any comments or feedback? (Optional)'), findsOneWidget);
  });

  testWidgets('4 stars and above routes to the store review', (tester) async {
    double? goodRating;
    double? badRating;

    await pumpDialog(
      tester,
      onGood: (r, _) => goodRating = r,
      onBad: (r, _) => badRating = r,
    );

    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();

    expect(goodRating, 5.0);
    expect(badRating, isNull);
  });

  testWidgets('below 4 stars routes to feedback, carrying the comment', (
    tester,
  ) async {
    double? badRating;
    String? comment;

    await pumpDialog(
      tester,
      onBad: (r, c) {
        badRating = r;
        comment = c;
      },
    );

    await tester.tap(find.byIcon(Icons.star_rounded).at(1));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Too slow');
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();

    expect(badRating, 2.0);
    expect(comment, 'Too slow');
  });

  testWidgets('Skip for Now reports back so the prompt is postponed', (
    tester,
  ) async {
    var askedLater = false;

    await pumpDialog(tester, onAskLater: () => askedLater = true);

    await tester.tap(find.text('Skip for Now'));
    await tester.pumpAndSettle();

    expect(
      askedLater,
      isTrue,
      reason: 'the dialog this replaced had no skip affordance at all',
    );
  });
}
