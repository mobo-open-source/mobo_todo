import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_multi_select_field.dart';

const _options = [
  MoboSelectOption(value: 1, label: 'Alpha'),
  MoboSelectOption(value: 2, label: 'Bravo'),
  MoboSelectOption(value: 3, label: 'Charlie'),
];

/// Space above the field, chosen so the form can be scrolled far enough to
/// move the field from the top of the viewport to the bottom.
const _above = 1000.0;

/// A viewport short enough that the room on each side of the field is less
/// than the panel's 320px ceiling — otherwise the cap clamps to 320 on both
/// sides and cannot show that it is being recomputed at all.
const _viewport = Size(800, 400);

Widget _scrollingForm({
  required ScrollController controller,
  required Widget field,
}) {
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        controller: controller,
        child: Column(
          children: [
            const SizedBox(height: _above),
            SizedBox(width: 320, child: field),
            const SizedBox(height: 1600),
          ],
        ),
      ),
    ),
  );
}

/// The panel's follower, which carries the direction it opens in.
CompositedTransformFollower _follower(WidgetTester tester) =>
    tester.widget<CompositedTransformFollower>(
      find.byType(CompositedTransformFollower),
    );

/// The height cap the panel is laid out under.
///
/// The outermost [ConstrainedBox] inside the follower — inner ones belong to
/// the rows and dividers the panel is built from.
double _panelMaxHeight(WidgetTester tester) {
  final box = tester
      .widgetList<ConstrainedBox>(
        find.descendant(
          of: find.byType(CompositedTransformFollower),
          matching: find.byType(ConstrainedBox),
        ),
      )
      .firstWhere((c) => c.constraints.maxHeight.isFinite);
  return box.constraints.maxHeight;
}

/// Scrolls so the field's top edge sits [fromTop] pixels down the viewport.
Future<void> _placeField(
  WidgetTester tester,
  ScrollController controller,
  double fromTop,
) async {
  controller.jumpTo(_above - fromTop);
  await tester.pumpAndSettle();
}

Future<void> _useShortViewport(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(_viewport);
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

void main() {
  group('an open dropdown keeps up with the field it is anchored to', () {
    testWidgets('shrinks as the field scrolls toward the bottom', (
      tester,
    ) async {
      // The panel's direction and height were decided once, when it opened,
      // from where the field happened to be then. CompositedTransformFollower
      // kept dragging the panel along as the form scrolled, so a panel opened
      // near the top kept its full downward height and hung off the bottom
      // once the field had scrolled down behind it.
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await _useShortViewport(tester);

      await tester.pumpWidget(
        _scrollingForm(
          controller: controller,
          field: MoboMultiSelectField<int>(
            label: 'Tags',
            options: _options,
            selected: const [],
            onChanged: (_) {},
          ),
        ),
      );

      // Field at the top of the viewport: all the room is below it.
      await _placeField(tester, controller, 0);
      await tester.tap(find.byIcon(Icons.arrow_drop_down));
      await tester.pumpAndSettle();

      final atTop = _panelMaxHeight(tester);

      // Now slide the field down the screen without closing the panel. It
      // runs out of room below and flips up, into a space that is smaller
      // than what it had.
      await _placeField(tester, controller, 200);

      expect(
        _panelMaxHeight(tester),
        lessThan(atTop),
        reason: 'with the field further down there is less room below it',
      );
    });

    testWidgets('flips direction when the field runs out of room below', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _scrollingForm(
          controller: controller,
          field: MoboMultiSelectField<int>(
            label: 'Tags',
            options: _options,
            selected: const [],
            onChanged: (_) {},
          ),
        ),
      );

      await _placeField(tester, controller, 0);
      await tester.tap(find.byIcon(Icons.arrow_drop_down));
      await tester.pumpAndSettle();

      // Opened at the top, it drops downward.
      expect(_follower(tester).targetAnchor, Alignment.bottomLeft);

      await _placeField(tester, controller, 350);

      expect(
        _follower(tester).targetAnchor,
        Alignment.topLeft,
        reason: 'near the bottom it has to open upward instead',
      );
    });

    testWidgets('the single-select panel behaves the same way', (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await _useShortViewport(tester);

      await tester.pumpWidget(
        _scrollingForm(
          controller: controller,
          field: MoboSingleSelectField<int>(
            label: 'Stage',
            options: _options,
            selected: null,
            onChanged: (_) {},
          ),
        ),
      );

      await _placeField(tester, controller, 0);
      await tester.tap(find.byIcon(Icons.arrow_drop_down));
      await tester.pumpAndSettle();

      final atTop = _panelMaxHeight(tester);

      await _placeField(tester, controller, 200);

      expect(_panelMaxHeight(tester), lessThan(atTop));
    });
  });
}
