import 'package:flutter/material.dart';

import 'mobo_dialog_actions.dart';

/// The two-button form footer (§5).
///
/// A row of two [Expanded] buttons with a 12px gap: the left an outlined
/// dismiss ("Cancel"/"Discard"), the right a filled confirm ("Save"/"Add
/// Task"). Both are 48 tall at radius 12.
///
/// The §5 `vertical: 12` padding is set here, on the recipe, rather than in
/// the global button theme — as a global default it squeezed every button in
/// the app and broke inline content inside fixed-height ones.
class MoboFormFooter extends StatelessWidget {
  final String cancelLabel;
  final String confirmLabel;

  /// Shown on the confirm button while [isSubmitting] is true.
  final String? submittingLabel;

  final VoidCallback? onCancel;
  final VoidCallback? onConfirm;
  final bool isSubmitting;

  /// Lifts the footer clear of the home indicator / navigation bar when it
  /// sits at the bottom of a screen.
  final bool useSafeArea;

  /// Whether the cancel/discard button is rendered at all. When false, the
  /// confirm button takes the full width on its own.
  final bool showCancel;

  /// Left and right inset of the buttons. Pass 0 when the caller already
  /// insets the footer to line up with the content above it.
  final double horizontalPadding;

  const MoboFormFooter({
    super.key,
    required this.confirmLabel,
    this.cancelLabel = 'Discard',
    this.submittingLabel,
    this.onCancel,
    this.onConfirm,
    this.isSubmitting = false,
    this.useSafeArea = true,
    this.showCancel = true,
    this.horizontalPadding = 16,
  });

  @override
  Widget build(BuildContext context) {
    final footer = Padding(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        12,
        horizontalPadding,
        12 + (useSafeArea ? MediaQuery.of(context).padding.bottom : 0),
      ),
      child: MoboDialogActions(
        cancelLabel: cancelLabel,
        confirmLabel: confirmLabel,
        submittingLabel: submittingLabel,
        onCancel: onCancel,
        onConfirm: onConfirm,
        isSubmitting: isSubmitting,
        showCancel: showCancel,
      ),
    );

    return footer;
  }
}
