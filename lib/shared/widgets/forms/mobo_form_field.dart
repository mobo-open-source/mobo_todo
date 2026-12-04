import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// A field label (§6/§2): 16px, with a red bold `*` when the field is
/// required.
///
/// The star is part of the label rather than appended to the hint, so it is
/// visible before the user touches the field — which is the point of marking
/// something required.
class MoboFieldLabel extends StatelessWidget {
  final String text;
  final bool isRequired;

  /// Bold when the field is the emphasised one on its card (§2).
  final bool emphasized;

  const MoboFieldLabel(
    this.text, {
    super.key,
    this.isRequired = false,
    this.emphasized = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: RichText(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: 16,
            fontWeight: emphasized ? FontWeight.bold : FontWeight.normal,
            color: AppTheme.textPrimaryOn(isDark),
          ),
          children: [
            if (isRequired)
              const TextSpan(
                text: ' *',
                style: TextStyle(
                  color: StatusColors.statusRed,
                  fontWeight: FontWeight.bold,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The standard text field (§6): a filled container with a transparent
/// border that turns red on error, a 12px radius, and its error message as
/// plain text *below* the field.
///
/// Deliberately does not use `InputDecoration.errorText`. The previous field
/// drew its own border on a `Container` while the inner `TextFormField` fell
/// back to the theme's `errorBorder`, so an invalid field showed two
/// competing outlines and the layout jumped as the built-in error text
/// appeared inside the decoration.
class MoboTextField extends StatefulWidget {
  final TextEditingController? controller;
  final String? label;
  final bool isRequired;
  final String? hintText;
  final String? Function(String?)? validator;
  final FocusNode? focusNode;
  final int? maxLines;
  final int? minLines;
  final bool readOnly;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final Widget? suffixIcon;
  final Widget? prefixIcon;
  final AutovalidateMode? autovalidateMode;
  final VoidCallback? onTap;

  const MoboTextField({
    super.key,
    this.controller,
    this.label,
    this.isRequired = false,
    this.hintText,
    this.validator,
    this.focusNode,
    this.maxLines = 1,
    this.minLines,
    this.readOnly = false,
    this.keyboardType,
    this.onChanged,
    this.suffixIcon,
    this.prefixIcon,
    this.autovalidateMode,
    this.onTap,
  });

  @override
  State<MoboTextField> createState() => _MoboTextFieldState();
}

class _MoboTextFieldState extends State<MoboTextField> {
  FocusNode? _internalFocusNode;
  FocusNode get _focusNode =>
      widget.focusNode ?? (_internalFocusNode ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _internalFocusNode?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label != null)
          MoboFieldLabel(widget.label!, isRequired: widget.isRequired),

        FormField<String>(
          initialValue: widget.controller?.text ?? '',
          validator: widget.validator,
          autovalidateMode:
              widget.autovalidateMode ?? AutovalidateMode.onUserInteraction,
          builder: (field) {
            final hasError = field.hasError;
            final borderColor = hasError
                ? StatusColors.statusRed
                : (_focusNode.hasFocus
                      ? AppTheme.primaryColor
                      : Colors.transparent);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: isDark ? Colors.grey[850] : AppTheme.inputFill,
                    border: Border.all(
                      color: borderColor,
                      // 2px on focus matches §6's focus ring without the
                      // field resizing, because the colour is what changes,
                      // not the presence of a border.
                      width: hasError || _focusNode.hasFocus ? 1.5 : 1,
                    ),
                  ),
                  child: TextField(
                    controller: widget.controller,
                    focusNode: _focusNode,
                    readOnly: widget.readOnly,
                    onTap: widget.onTap,
                    maxLines: widget.maxLines,
                    minLines: widget.minLines,
                    keyboardType: widget.keyboardType,
                    onChanged: (value) {
                      field.didChange(value);
                      widget.onChanged?.call(value);
                    },
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      hintText: widget.hintText,
                      hintStyle: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        fontStyle: FontStyle.italic,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                      prefixIcon: widget.prefixIcon,
                      prefixIconConstraints: const BoxConstraints(
                        minWidth: 40,
                        minHeight: 0,
                      ),
                      suffixIcon: widget.suffixIcon,
                      // Every border is cleared so the Container above is the
                      // only thing drawing one.
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      focusedErrorBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                    ),
                  ),
                ),

                // §6 — the message sits below the field as plain text, so the
                // field itself never changes height when it appears.
                if (hasError)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, left: 4),
                    child: Text(
                      field.errorText!,
                      style: const TextStyle(
                        color: StatusColors.statusRed,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// A tappable field shell that looks exactly like [MoboTextField] but hosts
/// arbitrary content — chips, a placeholder, a trailing chevron.
///
/// Used by the multi-select and picker fields so every control on a form
/// shares one silhouette.
class MoboFieldShell extends StatelessWidget {
  final String? label;
  final bool isRequired;
  final VoidCallback? onTap;
  final Widget child;
  final String? errorText;

  /// Draws the primary focus border. Controls that manage their own
  /// open/closed state (the multi-select's dropdown) pass this instead of
  /// relying on a [FocusNode].
  final bool isFocused;

  const MoboFieldShell({
    super.key,
    required this.child,
    this.label,
    this.isRequired = false,
    this.onTap,
    this.errorText,
    this.isFocused = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasError = errorText != null;

    final Color borderColor = hasError
        ? StatusColors.statusRed
        : isFocused
        ? AppTheme.primaryColor
        : Colors.transparent;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null) MoboFieldLabel(label!, isRequired: isRequired),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: isDark ? Colors.grey[850] : AppTheme.inputFill,
              border: Border.all(
                color: borderColor,
                width: hasError || isFocused ? 1.5 : 1,
              ),
            ),
            child: child,
          ),
        ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: Text(
              errorText!,
              style: const TextStyle(
                color: StatusColors.statusRed,
                fontSize: 12,
              ),
            ),
          ),
      ],
    );
  }
}
