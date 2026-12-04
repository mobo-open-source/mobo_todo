import 'package:flutter/material.dart';
import 'package:mobo_todo/shared/widgets/dialogs/common_dialog.dart';
import 'package:mobo_todo/features/activity%20screen/provider/activity_provider.dart';
import 'package:mobo_todo/features/dashboard%20screen/provider/dash_board_provider.dart';
import 'package:mobo_todo/features/task%20screen/provider/task_provider.dart';
import 'package:provider/provider.dart';
import '../services/session_service.dart';
import '../../features/settings/providers/settings_provider.dart';
import '../../shared/widgets/snackbars/custom_snackbar.dart';
import '../../shared/widgets/loaders/loading_widget.dart';
import '../../app_entry.dart';
import '../routing/page_transition.dart';

/// View model responsible for handling the logout process.
///
/// This includes showing confirmation dialogs, clearing provider states,
/// and coordinating with [SessionService] to terminate the session.
class LogoutViewModel extends ChangeNotifier {
  /// Confirms logout with the user via a dialog and proceeds if accepted.
  Future<void> confirmLogout(BuildContext context) async {
    // Routed through CommonDialog rather than a second hand-rolled
    // AlertDialog. This one styled Cancel as a bare TextButton while the
    // settings screen's version used a bordered one, so the same "Confirm
    // Logout" looked different depending on where it was opened from.
    //
    // Not marked destructive: signing out is final but destroys nothing, and
    // the error colour is reserved for actions that do.
    final confirmed = await CommonDialog.confirm(
      context,
      title: 'Confirm Logout',
      message: 'Are you sure you want to log out? Your session will be ended.',
      confirmText: 'Log Out',
      cancelText: 'Cancel',
      // No leading icon: the dialog this replaced showed the title alone,
      // and the tinted icon box added nothing a two-word title doesn't
      // already say.
    );

    if (confirmed == true && context.mounted) {
      await _performLogout(context);
    }
  }

  /// The internal execution logic for the logout process.
  ///
  /// Clears associated providers, shows a non-dismissible loading dialog,
  /// calls the [SessionService] logout method, and navigates to the root entry.
  Future<void> _performLogout(BuildContext context) async {
    BuildContext? dialogContext;
    context.read<DashBoardProvider>().clearProvider();
    context.read<TaskProvider>().clearProvider();
    context.read<ActivityProvider>().clearProvider();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        dialogContext = ctx;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final color = isDark
            ? Colors.white
            : Theme.of(context).colorScheme.primary;
        return WillPopScope(
          onWillPop: () async => false,
          child: Dialog(
            backgroundColor: isDark ? Colors.grey[900] : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            elevation: 8,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(
                        context,
                      ).colorScheme.primary.withOpacity(0.08),
                      shape: BoxShape.circle,
                    ),
                    padding: const EdgeInsets.all(16),
                    child: Builder(
                      builder: (_) {
                        final reduceMotion = context
                            .read<SettingsProvider>()
                            .reduceMotion;
                        if (reduceMotion) {
                          return Icon(
                            Icons.hourglass_empty_rounded,
                            color: color,
                            size: 50,
                          );
                        }
                        return LoadingWidget(
                          size: 50,
                          color: color,
                          variant: LoadingVariant.staggeredDots,
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Logging out...',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Please wait while we process your request.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: isDark ? Colors.grey[300] : Colors.grey[700],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    // Small delay to let the dialog render smoothly
    await Future.delayed(const Duration(milliseconds: 900));

    // Perform logout using SessionService
    await context.read<SessionService>().logout();

    if (dialogContext != null && dialogContext!.mounted) {
      Navigator.of(dialogContext!).pop();
    }

    // Navigate to AppEntry (root decides next screen based on session state)
    if (context.mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        dynamicRoute(context, const AppEntry()),
        (route) => false,
      );
      CustomSnackbar.showSuccess(context, 'Logged out successfully');
    }
  }
}
