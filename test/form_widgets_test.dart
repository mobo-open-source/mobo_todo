import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_form_field.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_form_footer.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_multi_select_field.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  _taskFormRegressions();

  Widget wrap(Widget child) => MaterialApp(
    theme: AppTheme.lightTheme,
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );

  group('required marker (§6)', () {
    testWidgets('a required label carries a star, an optional one does not', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          const Column(
            children: [
              MoboFieldLabel('Task Title', isRequired: true),
              MoboFieldLabel('Description'),
            ],
          ),
        ),
      );

      final required = tester.widget<RichText>(find.byType(RichText).first);
      expect(required.text.toPlainText(), 'Task Title *');

      final optional = tester.widget<RichText>(find.byType(RichText).last);
      expect(optional.text.toPlainText(), 'Description');
    });
  });

  group('error state (§6)', () {
    testWidgets('the message renders below the field, not inside it', (
      tester,
    ) async {
      final controller = TextEditingController();

      await tester.pumpWidget(
        wrap(
          MoboTextField(
            label: 'Task Title',
            isRequired: true,
            controller: controller,
            validator: (v) =>
                (v == null || v.isEmpty) ? 'Title is Required' : null,
          ),
        ),
      );

      // Typing then clearing triggers onUserInteraction validation.
      await tester.enterText(find.byType(TextField), 'x');
      await tester.pump();
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();

      expect(find.text('Title is Required'), findsOneWidget);

      // The message is its own Text below the field, so the decoration never
      // draws a second, competing outline.
      final decoration = tester
          .widget<TextField>(find.byType(TextField))
          .decoration!;
      expect(decoration.errorText, isNull);
      expect(decoration.border, InputBorder.none);
      expect(decoration.errorBorder, InputBorder.none);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a valid field shows no message', (tester) async {
      await tester.pumpWidget(
        wrap(
          MoboTextField(
            label: 'Task Title',
            controller: TextEditingController(text: 'Write the report'),
            validator: (v) =>
                (v == null || v.isEmpty) ? 'Title is Required' : null,
          ),
        ),
      );

      expect(find.text('Title is Required'), findsNothing);
    });
  });

  group('multi-select (§7)', () {
    final options = List.generate(
      9,
      (i) => MoboSelectOption(value: i, label: 'Person $i'),
    );

    testWidgets('shows the hint when nothing is selected', (tester) async {
      await tester.pumpWidget(
        wrap(
          MoboMultiSelectField<int>(
            label: 'Assignees',
            hintText: 'Select Assignees',
            options: options,
            selected: const [],
            onChanged: (_) {},
          ),
        ),
      );

      expect(find.text('Select Assignees'), findsOneWidget);
    });

    testWidgets('collapses the remainder into a +N more capsule', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          SizedBox(
            width: 340,
            child: MoboMultiSelectField<int>(
              label: 'Tags',
              options: options,
              selected: List.generate(9, (i) => i),
              onChanged: (_) {},
            ),
          ),
        ),
      );

      // Some chips show, the rest collapse. The exact count depends on the
      // labels' rendered width, so the contract is "a capsule appears and
      // its count is right", not a fixed number.
      final capsule = find.textContaining(RegExp(r'^\+\d+ more$'));
      expect(capsule, findsOneWidget);

      final shown = find
          .byWidgetPredicate(
            (w) => w is Text && RegExp(r'^Person \d$').hasMatch(w.data ?? ''),
          )
          .evaluate()
          .length;
      final label = (tester.widget<Text>(capsule)).data!;
      final hidden = int.parse(RegExp(r'\d+').firstMatch(label)!.group(0)!);

      expect(shown + hidden, 9, reason: 'every selection is accounted for');
      expect(shown, greaterThanOrEqualTo(1));
    });

    testWidgets('never wraps onto a second line', (tester) async {
      await tester.pumpWidget(
        wrap(
          SizedBox(
            width: 300,
            child: MoboMultiSelectField<int>(
              label: 'Tags',
              options: const [
                MoboSelectOption(value: 1, label: 'Bug'),
                MoboSelectOption(value: 2, label: 'Construction'),
                MoboSelectOption(value: 3, label: 'Design'),
                MoboSelectOption(value: 4, label: 'Experiment'),
              ],
              selected: const [1, 2, 3, 4],
              onChanged: (_) {},
            ),
          ),
        ),
      );

      // The reported problem: four tags wrapped onto a second row and grew
      // the field down the form.
      final chips = find
          .byWidgetPredicate(
            (w) =>
                w is Text &&
                const [
                  'Bug',
                  'Construction',
                  'Design',
                  'Experiment',
                ].contains(w.data),
          )
          .evaluate()
          .toList();

      final tops = chips
          .map((e) => tester.getTopLeft(find.byWidget(e.widget)).dy)
          .toSet();
      expect(
        tops.length,
        lessThanOrEqualTo(1),
        reason: 'every visible chip sits on the same line',
      );
      expect(find.textContaining(RegExp(r'^\+\d+ more$')), findsOneWidget);
    });

    testWidgets('the +N more capsule is brand-tinted like the tag chips', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          SizedBox(
            width: 300,
            child: MoboMultiSelectField<int>(
              label: 'Tags',
              options: options,
              selected: List.generate(9, (i) => i),
              onChanged: (_) {},
            ),
          ),
        ),
      );

      final capsuleText = find.textContaining(RegExp(r'^\+\d+ more$'));
      final container = tester.widget<Container>(
        find.ancestor(of: capsuleText, matching: find.byType(Container)).first,
      );
      final decoration = container.decoration as BoxDecoration;

      // Same wash and border as the tag chips beside it, so the row reads
      // as one group.
      expect(decoration.color, AppTheme.primaryTint);
      expect(
        tester.widget<Text>(capsuleText).style?.color,
        AppTheme.primaryColor,
      );
    });

    testWidgets('picker returns the chosen values on Done', (tester) async {
      List<int>? result;

      await tester.pumpWidget(
        wrap(
          MoboMultiSelectField<int>(
            label: 'Assignees',
            options: options,
            selected: const [],
            onChanged: (v) => result = v,
          ),
        ),
      );

      await tester.tap(find.text('Select'));
      await tester.pumpAndSettle();

      // Opens in place, anchored under the field.
      expect(find.text('Done'), findsOneWidget);

      await tester.tap(find.text('Person 1'));
      await tester.pump();
      await tester.tap(find.text('Person 3'));
      await tester.pump();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(result, [1, 3]);
    });

    testWidgets('removing a chip drops just that value', (tester) async {
      List<int>? result;

      await tester.pumpWidget(
        wrap(
          MoboMultiSelectField<int>(
            options: options,
            selected: const [1, 2, 3],
            onChanged: (v) => result = v,
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.close).first);
      await tester.pump();

      expect(result, [2, 3]);
    });
  });

  group('multi-select Clear All', () {
    final many = List.generate(
      9,
      (i) => MoboSelectOption(value: i, label: 'Tag $i'),
    );

    testWidgets('clears every selection, hidden ones included', (tester) async {
      List<int>? result;

      await tester.pumpWidget(
        wrap(
          MoboMultiSelectField<int>(
            label: 'Tags',
            options: many,
            selected: List.generate(9, (i) => i),
            onChanged: (v) => result = v,
            maxVisibleChips: 2,
          ),
        ),
      );

      // Only two chips are visible; the rest are behind "+7 more", so there
      // is no per-chip way to remove them.
      expect(find.text('+7 more'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_drop_down));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Clear All'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(result, isEmpty);
    });

    testWidgets('is disabled while nothing is selected', (tester) async {
      await tester.pumpWidget(
        wrap(
          MoboMultiSelectField<int>(
            label: 'Tags',
            options: many,
            selected: const [],
            onChanged: (_) {},
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.arrow_drop_down));
      await tester.pumpAndSettle();

      final clearAll = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Clear All'),
      );
      expect(
        clearAll.onPressed,
        isNull,
        reason: 'disabled rather than hidden, so Done does not shift position',
      );
      // Done stays usable.
      final done = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Done'),
      );
      expect(done.onPressed, isNotNull);
    });

    testWidgets('Clear All sits left of Done', (tester) async {
      await tester.pumpWidget(
        wrap(
          MoboMultiSelectField<int>(
            label: 'Tags',
            options: many,
            selected: const [1],
            onChanged: (_) {},
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.arrow_drop_down));
      await tester.pumpAndSettle();

      expect(
        tester.getTopLeft(find.text('Clear All')).dx,
        lessThan(tester.getTopLeft(find.text('Done')).dx),
      );
    });

    testWidgets('clearing is not committed until Done', (tester) async {
      var callCount = 0;

      await tester.pumpWidget(
        wrap(
          MoboMultiSelectField<int>(
            label: 'Tags',
            options: many,
            selected: const [1, 2],
            onChanged: (_) => callCount++,
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.arrow_drop_down));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear All'));
      await tester.pumpAndSettle();

      expect(
        callCount,
        0,
        reason: 'the panel edits a draft; Done is what commits it',
      );
    });
  });

  group('single-select (§7)', () {
    const options = [
      MoboSelectOption(value: 1, label: 'Joel Willis'),
      MoboSelectOption(value: 2, label: 'Marc Demo'),
    ];

    testWidgets('shows a clear button once a value is chosen', (tester) async {
      await tester.pumpWidget(
        wrap(
          MoboSingleSelectField<int>(
            label: 'Responsible',
            options: options,
            selected: 1,
            onChanged: (_) {},
          ),
        ),
      );

      expect(find.text('Joel Willis'), findsOneWidget);
      expect(find.byIcon(Icons.close), findsOneWidget);
      expect(find.byIcon(Icons.arrow_drop_down), findsNothing);
    });

    testWidgets('shows a chevron while nothing is chosen', (tester) async {
      await tester.pumpWidget(
        wrap(
          MoboSingleSelectField<int>(
            label: 'Responsible',
            hintText: 'Select assignee',
            options: options,
            selected: null,
            onChanged: (_) {},
          ),
        ),
      );

      expect(find.byIcon(Icons.arrow_drop_down), findsOneWidget);
      expect(find.byIcon(Icons.close), findsNothing);
    });

    testWidgets('tapping clear reports null and does not open the panel', (
      tester,
    ) async {
      int? received = 1;
      var calls = 0;

      await tester.pumpWidget(
        wrap(
          MoboSingleSelectField<int>(
            label: 'Responsible',
            options: options,
            selected: 1,
            onChanged: (v) {
              calls++;
              received = v;
            },
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      expect(calls, 1);
      expect(received, isNull);
      // The clear sits inside the field's own InkWell; it must not also
      // count as a tap on the field.
      expect(find.text('Marc Demo'), findsNothing);
    });

    testWidgets('allowClear: false keeps the chevron', (tester) async {
      await tester.pumpWidget(
        wrap(
          MoboSingleSelectField<int>(
            label: 'Responsible',
            options: options,
            selected: 1,
            allowClear: false,
            onChanged: (_) {},
          ),
        ),
      );

      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.byIcon(Icons.arrow_drop_down), findsOneWidget);
    });

    testWidgets('picking a row commits immediately, with no Done step', (
      tester,
    ) async {
      int? picked;

      await tester.pumpWidget(
        wrap(
          MoboSingleSelectField<int>(
            label: 'Responsible',
            hintText: 'Select assignee',
            options: options,
            selected: null,
            onChanged: (v) => picked = v,
          ),
        ),
      );

      await tester.tap(find.text('Select assignee'));
      await tester.pumpAndSettle();

      expect(find.text('Done'), findsNothing);
      await tester.tap(find.text('Marc Demo'));
      await tester.pumpAndSettle();

      expect(picked, 2);
    });
  });

  group('form footer (§5)', () {
    testWidgets('two 48px buttons, dismiss left and confirm right', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          const MoboFormFooter(
            cancelLabel: 'Discard',
            confirmLabel: 'Add Task',
          ),
        ),
      );

      expect(tester.getSize(find.byType(OutlinedButton)).height, 48);
      expect(tester.getSize(find.byType(ElevatedButton)).height, 48);

      // Dismiss on the left.
      expect(
        tester.getTopLeft(find.byType(OutlinedButton)).dx,
        lessThan(tester.getTopLeft(find.byType(ElevatedButton)).dx),
      );
    });

    testWidgets('submitting disables both buttons and does not overflow', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          const MoboFormFooter(
            confirmLabel: 'Add Task',
            submittingLabel: 'Adding Task',
            isSubmitting: true,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );
      expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    });
  });
}

/// Regressions from migrating the task form to the shared components.
void _taskFormRegressions() {
  group('selection survives a list it was not fetched from', () {
    testWidgets('a selected value missing from options renders no chip', (
      tester,
    ) async {
      // The failure mode: editing a task seeds its assignees from the
      // task-detail provider's user list, while the field builds its options
      // from the add-task provider's. A value present in one but not the
      // other silently vanished from the form.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MoboMultiSelectField<int>(
              label: 'Assignees',
              options: const [MoboSelectOption(value: 1, label: 'Alice')],
              selected: const [1, 99],
              onChanged: (_) {},
            ),
          ),
        ),
      );

      expect(find.text('Alice'), findsOneWidget);
      expect(
        find.text('Marc'),
        findsNothing,
        reason:
            'id 99 has no option, so nothing can be drawn for it — which is '
            'why the screen passes the union of fetched and selected',
      );
    });

    testWidgets('the union keeps a preselected value visible', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MoboMultiSelectField<int>(
              label: 'Assignees',
              options: const [
                MoboSelectOption(value: 1, label: 'Alice'),
                // What the screen now supplies for an already-selected user.
                MoboSelectOption(value: 99, label: 'Marc'),
              ],
              selected: const [1, 99],
              onChanged: (_) {},
            ),
          ),
        ),
      );

      expect(find.text('Alice'), findsOneWidget);
      expect(find.text('Marc'), findsOneWidget);
    });
  });
}
