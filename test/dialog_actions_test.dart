import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:mobo_todo/shared/widgets/dialogs/common_dialog.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_dialog_actions.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget wrap(Widget child) => MaterialApp(
    theme: AppTheme.lightTheme,
    home: Scaffold(body: Center(child: child)),
  );

  group('MoboDialogActions (§5)', () {
    testWidgets('both buttons are equal width and 48 tall', (tester) async {
      await tester.pumpWidget(
        wrap(
          const SizedBox(
            width: 320,
            child: MoboDialogActions(
              cancelLabel: 'Cancel',
              confirmLabel: 'Log Out',
            ),
          ),
        ),
      );

      final cancel = tester.getSize(find.byType(OutlinedButton));
      final confirm = tester.getSize(find.byType(ElevatedButton));

      expect(cancel.height, 48);
      expect(confirm.height, 48);
      // Equal widths: a bare text dismiss next to a filled confirm reads as
      // the lesser of two unequal things rather than a real choice.
      expect(cancel.width, confirm.width);
    });

    testWidgets('the dismiss is outlined in the brand colour, not grey', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          const MoboDialogActions(
            cancelLabel: 'Cancel',
            confirmLabel: 'Log Out',
          ),
        ),
      );

      final button = tester.widget<OutlinedButton>(find.byType(OutlinedButton));
      final side = button.style!.side!.resolve({})!;

      expect(side.color, AppTheme.primaryColor);
      expect(side.width, 1.5);
    });

    testWidgets('dismiss sits left of confirm', (tester) async {
      await tester.pumpWidget(
        wrap(
          const SizedBox(
            width: 320,
            child: MoboDialogActions(
              cancelLabel: 'Cancel',
              confirmLabel: 'Log Out',
            ),
          ),
        ),
      );

      expect(
        tester.getTopLeft(find.byType(OutlinedButton)).dx,
        lessThan(tester.getTopLeft(find.byType(ElevatedButton)).dx),
      );
    });

    testWidgets('destructive paints the confirm in the error colour', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          const MoboDialogActions(confirmLabel: 'Delete', isDestructive: true),
        ),
      );

      final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      expect(
        button.style!.backgroundColor!.resolve({}),
        StatusColors.statusRed,
      );
    });
  });

  group('confirm buttons are brand-coloured', () {
    testWidgets('the logout confirm is primary, not the error colour', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => CommonDialog.confirm(
                context,
                title: 'Confirm Logout',
                confirmText: 'Log Out',
                cancelText: 'Cancel',
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      expect(
        button.style!.backgroundColor!.resolve({}),
        AppTheme.primaryColor,
        reason: 'signing out is final but destroys nothing',
      );
    });

    testWidgets('destructive stays available for real deletions', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => CommonDialog.confirm(
                context,
                title: 'Delete account',
                confirmText: 'Delete',
                cancelText: 'Cancel',
                destructive: true,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      expect(
        button.style!.backgroundColor!.resolve({}),
        StatusColors.statusRed,
      );
    });
  });

  group('logout dialog header', () {
    testWidgets('shows the title alone, with no leading icon box', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => CommonDialog.confirm(
                context,
                title: 'Confirm Logout',
                message:
                    'Are you sure you want to log out? Your session will be '
                    'ended.',
                confirmText: 'Log Out',
                cancelText: 'Cancel',
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm Logout'), findsOneWidget);
      // Routing this through CommonDialog briefly introduced a tinted icon
      // box the original dialog never had.
      expect(find.byType(HugeIcon), findsNothing);
    });
  });

  group('CommonDialog uses the shared pair', () {
    testWidgets('a confirm dialog renders the §5 pair', (tester) async {
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => CommonDialog.confirm(
                context,
                title: 'Confirm Logout',
                message: 'Are you sure you want to log out?',
                confirmText: 'Log Out',
                cancelText: 'Cancel',
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.byType(MoboDialogActions), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Log Out'), findsOneWidget);
      // Not a bare TextButton dismiss any more.
      expect(find.byType(OutlinedButton), findsOneWidget);
    });

    testWidgets('a single-action dialog still gets one full-width button', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          const SizedBox(
            width: 320,
            child: CommonDialog(
              title: 'Heads up',
              primaryLabel: 'OK',
              onPrimary: _noop,
            ),
          ),
        ),
      );

      expect(find.byType(MoboDialogActions), findsNothing);
      expect(find.byType(ElevatedButton), findsOneWidget);
      expect(tester.getSize(find.byType(ElevatedButton)).height, 48);
    });
  });
}

void _noop() {}
