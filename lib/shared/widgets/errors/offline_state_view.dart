import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../../../core/theme/app_surfaces.dart';
import '../snackbars/custom_snackbar.dart';

/// What a screen shows in place of its content while the app cannot reach the
/// server: the 404 robot, a title, a hint, and a Retry button.
///
/// Used through [OfflineGate] rather than placed by hand, so every screen
/// shows the same thing and reacts to the connection coming back the same way.
class OfflineStateView extends StatefulWidget {
  const OfflineStateView({
    super.key,
    required this.onRetry,
    this.title = 'Something went wrong',
    this.message = 'Tap Retry to refresh',
  });

  final String title;
  final String message;

  /// Called when Retry is tapped; returns whether the server could be reached.
  /// The button shows a spinner until it completes, so a tap is visibly
  /// acknowledged, and a `false` is reported rather than leaving the view
  /// looking as if nothing happened.
  final Future<bool> Function() onRetry;

  @override
  State<OfflineStateView> createState() => _OfflineStateViewState();
}

class _OfflineStateViewState extends State<OfflineStateView> {
  bool _retrying = false;

  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    var reached = false;
    try {
      // A floor on how long the spinner shows: a check that fails at once
      // would otherwise flicker the button and read as a tap that did not
      // register.
      final results = await Future.wait([
        widget.onRetry(),
        Future<void>.delayed(const Duration(milliseconds: 600)),
      ]);
      reached = results.first as bool;
    } catch (_) {
      // A check that blows up is not a reason to leave the button disabled.
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
    // When it did reach the server this view is already being replaced by the
    // screen, so there is nothing to say.
    if (!reached && mounted) {
      CustomSnackbar.showError(
        context,
        'Still unable to connect. Please try again.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = context.surfaces;

    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 24,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 280,
                      height: 280,
                      child: Lottie.asset(
                        'assets/lotties/Error 404.json',
                        fit: BoxFit.contain,
                        repeat: true,
                        errorBuilder: (context, error, stackTrace) => Icon(
                          Icons.wifi_off_rounded,
                          size: 96,
                          color: surfaces.iconMuted,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      widget.title,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: surfaces.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.message,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: surfaces.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 24),
                    OutlinedButton(
                      onPressed: _retrying ? null : _retry,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(120, 48),
                        foregroundColor: surfaces.accent,
                        side: BorderSide(
                          color: surfaces.accent.withValues(alpha: 0.4),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _retrying
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: surfaces.accent,
                              ),
                            )
                          : const Text(
                              'Retry',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
