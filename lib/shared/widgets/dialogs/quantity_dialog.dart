import 'package:flutter/material.dart';
import 'package:mobo_todo/shared/widgets/forms/mobo_dialog_actions.dart';

/// Reusable quantity input dialog
class QuantityDialog {
  static Future<double?> show(
    BuildContext context, {
    String title = 'Enter Quantity',
    double initialValue = 1.0,
  }) {
    final controller = TextEditingController(text: initialValue.toString());

    return showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Quantity',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            // The shared pair, in the content rather than `actions`: an
            // AlertDialog lays its actions out for small text buttons, not for
            // the equal-width pair every other dialog in the app uses.
            MoboDialogActions(
              cancelLabel: 'Cancel',
              confirmLabel: 'Confirm',
              onCancel: () => Navigator.pop(ctx),
              onConfirm: () {
                final value = double.tryParse(controller.text);
                Navigator.pop(ctx, value);
              },
            ),
          ],
        ),
      ),
    );
  }
}
