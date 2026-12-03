import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/shared/widgets/dialogs/common_dialog.dart';
import 'package:mobo_todo/shared/widgets/dialogs/quantity_dialog.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_dialog_actions.dart';

Widget _host(Widget child, {double? width}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: SizedBox(width: width, child: child),
    ),
  ),
);

void main() {
  group('the shared action pair', () {
    testWidgets('is two equal 48-tall buttons, outlined then filled', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const MoboDialogActions(
            cancelLabel: 'Delete',
            confirmLabel: 'Mark as Done',
          ),
          width: 320,
        ),
      );

      final outlined = find.byType(OutlinedButton);
      final filled = find.byType(ElevatedButton);
      expect(outlined, findsOneWidget);
      expect(filled, findsOneWidget);
      expect(tester.getSize(outlined).height, 48);
      expect(tester.getSize(filled).height, 48);
      expect(tester.getSize(outlined).width, tester.getSize(filled).width);
      expect(
        tester.getCenter(outlined).dx,
        lessThan(tester.getCenter(filled).dx),
        reason: 'the inviting action is on the right',
      );
    });

    testWidgets('busy, a long label on a narrow button does not overflow', (
      tester,
    ) async {
      // The busy label sat in a Row with nothing to ellipsise against, so on a
      // narrow button it overflowed instead of truncating.
      await tester.pumpWidget(
        _host(
          const MoboDialogActions(
            cancelLabel: 'Delete',
            confirmLabel: 'Mark as Done',
            isSubmitting: true,
          ),
          width: 200,
        ),
      );

      expect(tester.takeException(), isNull);
    });

    testWidgets('busy, both buttons are disabled', (tester) async {
      await tester.pumpWidget(
        _host(
          MoboDialogActions(
            cancelLabel: 'Cancel',
            confirmLabel: 'Save',
            isSubmitting: true,
            onCancel: () {},
            onConfirm: () {},
          ),
          width: 320,
        ),
      );

      expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNull,
      );
      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );
    });

    testWidgets('shows the submitting label while busy', (tester) async {
      await tester.pumpWidget(
        _host(
          const MoboDialogActions(
            cancelLabel: 'Reset',
            confirmLabel: 'Confirm',
            submittingLabel: 'Applying...',
            isSubmitting: true,
          ),
          width: 320,
        ),
      );

      expect(find.text('Applying...'), findsOneWidget);
      expect(find.text('Confirm'), findsNothing);
    });

    testWidgets('a null onConfirm leaves the button disabled, not live', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const MoboDialogActions(
            cancelLabel: 'Reset',
            confirmLabel: 'Confirm',
          ),
          width: 320,
        ),
      );

      expect(
        tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
        isNull,
      );
    });
  });

  group('dialogs that used to hand-roll their own buttons', () {
    testWidgets('the quantity dialog uses the shared pair', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              ctx = c;
              return const Scaffold();
            },
          ),
        ),
      );

      double? result = -1;
      final future = QuantityDialog.show(
        ctx,
        initialValue: 1,
      ).then((v) => result = v);
      await tester.pumpAndSettle();

      expect(find.byType(MoboDialogActions), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Cancel'), findsOneWidget);
      expect(find.widgetWithText(ElevatedButton, 'Confirm'), findsOneWidget);
      expect(find.byType(TextButton), findsNothing);

      await tester.enterText(find.byType(TextField), '2.5');
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      await future;

      expect(result, 2.5);
    });

    testWidgets('cancelling the quantity dialog returns nothing', (
      tester,
    ) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              ctx = c;
              return const Scaffold();
            },
          ),
        ),
      );

      double? result = -1;
      final future = QuantityDialog.show(ctx).then((v) => result = v);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await future;

      expect(result, isNull);
    });

    testWidgets(
      'CommonDialog.confirm is the shared pair, red when destructive',
      (tester) async {
        late BuildContext ctx;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (c) {
                ctx = c;
                return const Scaffold();
              },
            ),
          ),
        );

        bool? result;
        final future = CommonDialog.confirm(
          ctx,
          title: 'Delete Activity',
          confirmText: 'Delete',
          destructive: true,
        ).then((v) => result = v);
        await tester.pumpAndSettle();

        expect(find.byType(MoboDialogActions), findsOneWidget);
        final confirm = tester.widget<ElevatedButton>(
          find.byType(ElevatedButton),
        );
        expect(
          confirm.style?.backgroundColor?.resolve({}),
          const Color(0xFFEF4444),
        );

        await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
        await tester.pumpAndSettle();
        await future;
        expect(result, isTrue);
      },
    );
  });
}
