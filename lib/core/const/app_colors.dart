import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Legacy top-level colour constants. Like [ColorConstants], these now
/// forward to the style-guide palette in [AppTheme] (§1) rather than holding
/// their own values.
///
/// Prefer [AppTheme] directly in new code.
const Color primaryColor = AppTheme.primaryColor;

const Color whiteColor = AppTheme.white;

/// Generic light background — the guide's `#F3F3F3`, not `#F5F5F5`.
const Color backgroundColor = AppTheme.lightGrey;

/// Was an olive `#9EA700` that appears nowhere in the style guide.
const Color secondaryColor = AppTheme.secondaryColor;

const Color blackColor = AppTheme.textPrimary;
