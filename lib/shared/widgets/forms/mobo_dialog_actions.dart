import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../loaders/loading_widget.dart';

/// The two-button action pair from §5.
///
/// A row of two [Expanded] buttons with a 12px gap: the left an outlined
/// dismiss ("Cancel"/"Discard"), the right a filled confirm ("Save"/"Log
/// Out"). Both are 48 tall at radius 12, and both take the brand colour —
/// the outlined one as its border and label, the filled one as its ground.
///
/// Every dialog and form footer in the app routes through this. They used to
/// hand-roll the pair, and had drifted into three different looks: a bare
/// text Cancel with no border, a grey-bordered one, and this. Equal widths
/// matter too — a text-only dismiss next to a filled confirm reads as the
/// lesser of two unequal things rather than a genuine choice.
class MoboDialogActions extends StatelessWidget {
  final String cancelLabel;
  final String confirmLabel;

  /// Shown on the confirm button while [isSubmitting] is true.
  final String? submittingLabel;

  final VoidCallback? onCancel;
  final VoidCallback? onConfirm;
  final bool isSubmitting;

  /// Paints the confirm button in the error colour. Use for an action that
  /// destroys data — not merely for one that is final, like signing out.
  final bool isDestructive;

  /// Whether the cancel/discard button is rendered at all. When false, the
  /// confirm button takes the full width on its own.
  final bool showCancel;

  const MoboDialogActions({
    super.key,
    required this.confirmLabel,
    this.cancelLabel = 'Cancel',
    this.submittingLabel,
    this.onCancel,
    this.onConfirm,
    this.isSubmitting = false,
    this.isDestructive = false,
    this.showCancel = true,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    final confirmColor = isDestructive ? StatusColors.statusRed : primary;

    const disabledForeground = Colors.white;

    final confirmButton = SizedBox(
      height: 48,
      child: ElevatedButton(
        onPressed: isSubmitting ? null : onConfirm,
        style: ElevatedButton.styleFrom(
          elevation: 0,
          shadowColor: Colors.transparent,
          backgroundColor: confirmColor,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppTheme.disabledButtonColor,
          disabledForegroundColor: disabledForeground,
          padding: const EdgeInsets.symmetric(vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        // The button centres its label, so no Row is needed when idle — and
        // one with a bare Text child has nothing to ellipsise against, so on
        // a narrow button the busy label overflowed instead.
        child: isSubmitting
            ? Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      submittingLabel ?? confirmLabel,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  LoadingWidget(
                    color: disabledForeground,
                    size: 18,
                    variant: LoadingVariant.staggeredDots,
                  ),
                ],
              )
            : Text(
                confirmLabel,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
      ),
    );

    if (!showCancel) {
      return confirmButton;
    }

    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 48,
            child: OutlinedButton(
              onPressed: isSubmitting ? null : onCancel,
              style: OutlinedButton.styleFrom(
                foregroundColor: primary,
                side: BorderSide(color: primary, width: 1.5),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                cancelLabel,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: confirmButton),
      ],
    );
  }
}
