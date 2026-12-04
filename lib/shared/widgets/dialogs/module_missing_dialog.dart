import 'package:flutter/material.dart';

import 'blocking_notice_dialog.dart';

/// Displays a blocking dialog for a server that doesn't have the required
/// "To-do" module installed.
///
/// [onClose] runs after the dialog has been popped — callers reached
/// mid-flow (adding a second account) use it to pop back to where that flow
/// started, instead of leaving the user on a form for a server they can't
/// use. Matches [showAccessDeniedDialog]'s shape so both blocking dialogs in
/// the login flow behave and close the same way.
Future<void> showModuleMissingDialog(
  BuildContext context, {
  String actionLabel = 'Back to Login',
  VoidCallback? onClose,
}) {
  return showBlockingNoticeDialog(
    context,
    title: 'Module Missing',
    message:
        'The required "To-do" module is not installed on this server. '
        'Please contact your administrator to enable it.',
    actionLabel: actionLabel,
    onClose: onClose,
  );
}
