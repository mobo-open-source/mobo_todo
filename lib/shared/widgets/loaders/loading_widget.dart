import 'package:flutter/material.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';

/// A shared, flexible loading widget inspired by the loading patterns used in sales_app1.
///
/// Features:
/// - Optional message text
/// - Theme-aware colors with customizable color and size
/// - Optional reduceMotion fallback to a static icon (accessibility)
/// - Optional overlay mode with dimmed barrier and card container
class LoadingWidget extends StatelessWidget {
  const LoadingWidget({
    super.key,
    this.message,
    this.color,
    this.size = 40,
    this.variant = LoadingVariant.staggeredDots,
    this.reduceMotion = false,
    this.overlay = false,
    this.barrierDismissible = false,
  });

  /// Optional message displayed under the loader (inline) or inside the card (overlay)
  final String? message;

  /// Custom color for the loader. Defaults to theme.primaryColor
  final Color? color;

  /// Size of the loader animation
  final double size;

  /// Select which loading animation to use
  final LoadingVariant variant;

  /// When true, shows a static icon instead of an animated loader to reduce motion
  final bool reduceMotion;

  /// When true, renders the loader as an overlay with a dimmed background and card
  final bool overlay;

  /// If [overlay] is true, whether tapping outside should dismiss. This only
  /// affects semantics; the widget itself does not pop routes. Keep false for blocking overlays.
  final bool barrierDismissible;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final resolvedColor = color ?? theme.primaryColor;

    final loader = _buildLoader(resolvedColor, isDark);

    if (!overlay) return loader;

    // Overlay mode: dimmed barrier with a card, similar to LoadingDialog
    return Stack(
      children: [
        // Barrier
        Semantics(
          container: true,
          label: 'Loading overlay',
          child: ModalBarrier(
            dismissible: barrierDismissible,
            color: Colors.black.withOpacity(0.2),
          ),
        ),
        // Centered card
        Center(
          child: Card(
            color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
            elevation: 8,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _buildAnimated(resolvedColor, isDark),
                  if (message != null && message!.trim().isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      message!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: isDark ? Colors.grey[300] : Colors.black87,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoader(Color resolvedColor, bool isDark) {
    final animated = _buildAnimated(resolvedColor, isDark);

    // Without a message there is nothing to lay out in a column — returning
    // the animation directly keeps the widget from imposing a Center's
    // sizing on whatever tight box the caller put it in (an inline button,
    // typically).
    if (message == null || message!.trim().isEmpty) return animated;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          animated,
          const SizedBox(height: 12),
          Text(
            message!,
            style: TextStyle(
              color: isDark ? Colors.grey[300] : Colors.black87,
              fontSize: 14,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildAnimated(Color resolvedColor, bool isDark) {
    final Widget animation;

    if (reduceMotion) {
      // Static, low-motion fallback
      animation = Icon(
        Icons.hourglass_empty_rounded,
        color: resolvedColor,
        size: size,
      );
    } else {
      animation = switch (variant) {
        LoadingVariant.fourRotatingDots =>
          LoadingAnimationWidget.fourRotatingDots(
            color: resolvedColor,
            size: size,
          ),
        LoadingVariant.staggeredDots =>
          LoadingAnimationWidget.staggeredDotsWave(
            color: resolvedColor,
            size: size,
          ),
      };
    }

    // These animations lay out at exactly [size] and will overflow a parent
    // that gives them less — an inline loader inside a fixed-height button
    // is the usual way that happens, since the button's own padding eats
    // into the box before the loader sees it. Scaling down degrades
    // gracefully instead of throwing; an unbounded parent is unaffected,
    // because scaleDown never enlarges.
    return FittedBox(fit: BoxFit.scaleDown, child: animation);
  }
}

/// Supported animation variants for LoadingWidget
enum LoadingVariant { staggeredDots, fourRotatingDots }
