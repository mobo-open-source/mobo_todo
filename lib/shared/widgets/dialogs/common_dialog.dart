import 'package:flutter/material.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_dialog_actions.dart';
import 'package:mobo_todo/core/theme/app_theme.dart';
import 'package:hugeicons/hugeicons.dart';

/// Common, theme-aware popup dialog used across the app
/// Supports: title, description, optional input field, 1-2 action buttons, and optional leading icon.
class CommonDialog extends StatelessWidget {
  final String title;
  final String? message;
  final List<List<dynamic>>? icon;
  final bool showInput;
  final String? inputHint;
  final TextEditingController? controller;
  final String primaryLabel;
  final VoidCallback onPrimary;

  /// False greys the primary button out and makes it inert — a form's Save
  /// while a required field is still empty, say.
  final bool primaryEnabled;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;
  final bool destructivePrimary;
  /// When true, renders the icon at the top center with centered title/message
  /// to match the app's confirmation/discard dialog design.
  final bool topIconCentered;
  /// Tint of the centred icon and the shade behind it. Orange when null.
  final Color? iconColor;
  /// Optional custom body placed between the header and action buttons
  final Widget? body;

  const CommonDialog({
    super.key,
    required this.title,
    this.message,
    this.icon,
    this.showInput = false,
    this.inputHint,
    this.controller,
    required this.primaryLabel,
    required this.onPrimary,
    this.primaryEnabled = true,
    this.secondaryLabel,
    this.onSecondary,
    this.destructivePrimary = false,
    this.topIconCentered = false,
    this.iconColor,
    this.body,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.primaryColor;
    final accent = iconColor ?? Colors.orangeAccent;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (topIconCentered) ...[
                  if (icon != null) ...[
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark ? accent : accent.withAlpha(20),
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: HugeIcon(
                          icon: icon!,
                          size: 26,
                          color: isDark ? Colors.white : accent,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  if (message != null && message!.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      message!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.35,
                        color: isDark ? Colors.grey[300] : Colors.grey[700],
                      ),
                    ),
                  ],
                ] else ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (icon != null) ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color:
                                (destructivePrimary
                                        ? StatusColors.statusRed
                                        : primary)
                                    .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color:
                                  (destructivePrimary
                                          ? StatusColors.statusRed
                                          : primary)
                                      .withValues(alpha: 0.2),
                            ),
                          ),
                          child: HugeIcon(
                            icon: icon!,
                            size: 20,
                            color: destructivePrimary
                                ? StatusColors.statusRed
                                : primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (message != null && message!.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      message!,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.35,
                        color: isDark ? Colors.grey[300] : Colors.grey[700],
                      ),
                    ),
                  ],
                ],
                if (body != null) ...[const SizedBox(height: 12), body!],
                if (showInput) ...[
                  const SizedBox(height: 14),
                  TextField(
                    controller: controller,
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: inputHint ?? 'Placeholder',
                      filled: true,
                      fillColor: isDark ? Colors.grey[850] : Colors.grey[50],
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: primary, width: 2),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                // §5 — the shared action pair. This used to be hand-rolled here
                // with a grey-bordered secondary, while the logout view model
                // hand-rolled its own with a bare text Cancel; the same
                // confirmation looked different depending on which one opened
                // it.
                if (secondaryLabel != null && onSecondary != null)
                  MoboDialogActions(
                    cancelLabel: secondaryLabel!,
                    confirmLabel: primaryLabel,
                    onCancel: onSecondary,
                    onConfirm: primaryEnabled ? onPrimary : null,
                    isDestructive: destructivePrimary,
                  )
                else
                  SizedBox(
                    height: 48,
                    child: ElevatedButton(
                      onPressed: primaryEnabled ? onPrimary : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: destructivePrimary
                            ? StatusColors.statusRed
                            : primary,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: AppTheme.disabledButtonColor,
                        disabledForegroundColor: Colors.white,
                        elevation: 0,
                        shadowColor: Colors.transparent,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        primaryLabel,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Helpers
  static Future<bool?> confirm(
    BuildContext context, {
    required String title,
    String? message,
    String confirmText = 'Confirm',
    String cancelText = 'Cancel',
    bool destructive = false,
    List<List<dynamic>>? icon,
    bool topIconCentered = false,
    Color? iconColor,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => CommonDialog(
        title: title,
        message: message,
        icon: icon,
        topIconCentered: topIconCentered,
        iconColor: iconColor,
        primaryLabel: confirmText,
        onPrimary: () => Navigator.of(ctx).pop(true),
        secondaryLabel: cancelText,
        onSecondary: () => Navigator.of(ctx).pop(false),
        destructivePrimary: destructive,
      ),
    );
  }

  static Future<String?> prompt(
    BuildContext context, {
    required String title,
    String? message,
    String placeholder = 'Enter value',
    String confirmText = 'Confirm',
    String cancelText = 'Cancel',
    List<List<dynamic>>? icon,
  }) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => CommonDialog(
        title: title,
        message: message,
        icon: icon,
        showInput: true,
        controller: controller,
        inputHint: placeholder,
        primaryLabel: confirmText,
        onPrimary: () => Navigator.of(ctx).pop(controller.text.trim()),
        secondaryLabel: cancelText,
        onSecondary: () => Navigator.of(ctx).pop(null),
      ),
    );
  }
}
