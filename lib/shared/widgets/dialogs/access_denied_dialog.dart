import 'package:flutter/material.dart';

import '../../../core/services/todo_access_service.dart';
import 'blocking_notice_dialog.dart';

/// Displays a blocking "Access Denied" dialog for an account that cannot use
/// this app: a portal user, or an internal user without To-do access.
///
/// [denial] picks the heading and the explanation, so the portal case names
/// itself rather than being reported as a generic missing right.
/// [onClose] runs after the dialog has been popped — callers reached
/// mid-flow (adding a second account) use it to pop back to where that flow
/// started, instead of leaving the user on a form for an account that can
/// never sign in here.
Future<void> showAccessDeniedDialog(
  BuildContext context, {
  required AccessDenial denial,
  String actionLabel = 'OK',
  VoidCallback? onClose,
}) {
  return showBlockingNoticeDialog(
    context,
    title: denial == AccessDenial.portalUser
        ? 'Access Denied — Portal User'
        : 'Access Denied',
    message: denial.message,
    actionLabel: actionLabel,
    onClose: onClose,
  );
}
