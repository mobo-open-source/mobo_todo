import 'package:flutter/material.dart';
import 'package:mobo_todo/core/utils/provider_utils.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:mobo_todo/app_entry.dart';
import 'package:mobo_todo/core/services/biometric_context_service.dart';
import 'package:mobo_todo/core/services/haptics_service.dart';
import 'package:mobo_todo/core/services/odoo_session_manager.dart';
import 'package:mobo_todo/core/services/session_service.dart';
import 'package:mobo_todo/core/services/todo_access_service.dart';
import 'package:mobo_todo/core/utils/database_expiry.dart';
import 'package:mobo_todo/features/login/pages/reset_password_screen.dart';
import 'package:mobo_todo/features/login/pages/two_factor_authentication.dart';

import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/routing/page_transition.dart';
import '../../../shared/widgets/dialogs/access_denied_dialog.dart';
import '../../../shared/widgets/dialogs/module_missing_dialog.dart';
import '../../../shared/widgets/loaders/loading_widget.dart';
import '../providers/login_provider.dart';
import '../services/odoo_server_database.dart';
import '../utils/auth_failure.dart';
import 'login_layout.dart';

/// Screen that collects username and password for a given server/database
/// combination and performs the Odoo login. Also supports adding a second
/// account to an existing session via [isAddingAccount].
class CredentialsScreen extends StatefulWidget {
  /// The fully-qualified server URL passed from the server-setup screen.
  final String url;

  /// The Odoo database name selected on the previous screen.
  final String database;

  /// When true the login flow stores the new session alongside the existing
  /// one rather than replacing it.
  final bool isAddingAccount;

  /// Optional username to pre-populate the email field.
  final String? prefilledUsername;

  /// Optional provider injected by callers that own the login state
  /// (and by tests). When null the screen creates and disposes its own.
  final LoginProvider? provider;

  /// True when the server-setup screen is the route directly beneath this
  /// one. An expired database is then reported back to it (it is where the
  /// user picks another server or database), as this screen's result; with no
  /// such screen beneath — opened from the account switcher, say — the
  /// message is shown here instead.
  final bool fromServerSetup;

  /// The server hides its database list and picks its own database, so
  /// [database] is empty and the name is learnt while signing in.
  final bool serverPicksDatabase;

  const CredentialsScreen({
    super.key,
    required this.url,
    required this.database,
    this.isAddingAccount = false,
    this.prefilledUsername,
    this.provider,
    this.fromServerSetup = false,
    this.serverPicksDatabase = false,
  });

  @override
  State<CredentialsScreen> createState() => _CredentialsScreenState();
}

class _CredentialsScreenState extends State<CredentialsScreen> {
  late LoginProvider _provider;

  /// True when this screen created [_provider] itself and therefore owns
  /// disposing it. A provider handed in by the caller outlives this screen.
  late bool _ownsProvider;

  bool _shouldValidate = false;

  bool emailHasError = false;
  bool passwordHasError = false;

  String? inlineError;

  /// Set by [_addNewAccount] when it fails specifically because the server
  /// is missing the required To-do module, so [_handleSubmit] can show
  /// [showModuleMissingDialog] instead of an inline error for that one case.
  bool _lastAddAccountModuleMissing = false;

  /// Set by [_addNewAccount] when the account was refused because it is a
  /// portal user or lacks To-do access, so [_handleSubmit] can show the
  /// access-denied dialog rather than an inline error.
  AccessDenial? _lastAddAccountDenial;

  /// Set by [_addNewAccount] when the account was refused because its
  /// database has expired, so [_handleSubmit] can send the user back to the
  /// server-setup screen with the reason.
  bool _lastAddAccountDatabaseExpired = false;

  final FocusNode _emailFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _ownsProvider = widget.provider == null;
    // This screen is handed its server and database by the caller, so the
    // history prefill would only race with them (see
    // LoginProvider.prefillFromHistory).
    _provider = widget.provider ?? LoginProvider(prefillFromHistory: false);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Split rather than assigned whole: [widget.url] carries its scheme,
      // and dropping it into the controller verbatim left "https://" in the
      // domain field — which the protocol selector then prefixed a second
      // time when the URL was rebuilt.
      _provider.setUrlFromFullUrl(widget.url);
      _provider.serverPicksDatabase = widget.serverPicksDatabase;
      _provider.setDatabase(widget.database);

      if (widget.prefilledUsername != null &&
          widget.prefilledUsername!.isNotEmpty) {
        _provider.emailController.text = widget.prefilledUsername!;
      }

      if (mounted) {
        if (_provider.emailController.text.isEmpty) {
          FocusScope.of(context).requestFocus(_emailFocus);
        } else {
          FocusScope.of(context).requestFocus(_passwordFocus);
        }
      }
    });
  }

  @override
  void dispose() {
    _emailFocus.dispose();
    _passwordFocus.dispose();
    if (_ownsProvider) _provider.dispose();
    super.dispose();
  }

  /// Pops back [count] screens, stopping early rather than popping past the
  /// app's own root if this flow was reached with a shallower stack than
  /// expected.
  void _popBack(BuildContext screenContext, int count) {
    final navigator = Navigator.of(screenContext);
    for (var i = 0; i < count && navigator.canPop(); i++) {
      navigator.pop();
    }
  }

  Future<void> _openTotpPage(
    LoginProvider provider, {
    required bool isAddingAccount,
  }) async {
    final rejection = await Navigator.push<TotpRejection>(
      context,
      MaterialPageRoute(
        builder: (_) => TotpPage(
          protocol: provider.selectedProtocol,
          serverUrl: provider.getFullUrl(),
          database: provider.database ?? widget.database,
          username: provider.emailController.text.trim(),
          password: provider.passwordController.text.trim(),
          isAddingAccount: isAddingAccount,
        ),
      ),
    );

    // A signed-in user never gets here: the page replaces the whole login
    // stack, this screen included.
    if (!mounted || rejection != TotpRejection.databaseExpired) return;
    await _rejectDatabaseExpired(provider);
  }

  /// Refuses an account whose database has expired.
  ///
  /// Back to the server-setup screen with the message when that screen is
  /// right beneath this one ([CredentialsScreen.fromServerSetup]); nothing
  /// was saved, so there is nothing to undo on the way. Otherwise the message
  /// is shown under the form.
  Future<void> _rejectDatabaseExpired(LoginProvider provider) async {
    await HapticsService.error();
    if (!mounted) return;

    if (widget.fromServerSetup) {
      Navigator.of(context).pop(DatabaseExpiredException.message);
      return;
    }

    provider.errorMessage = DatabaseExpiredException.message;
    setState(() => inlineError = DatabaseExpiredException.message);
  }

  Future<void> _handleSubmit(LoginProvider provider) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _shouldValidate = true;
    });
    final formValid = provider.formKey.currentState?.validate() ?? false;
    setState(() {
      emailHasError = provider.emailController.text.isEmpty;
      passwordHasError = provider.passwordController.text.isEmpty;
      inlineError = null;
    });

    if (!formValid) {
      await HapticsService.warning();
      return;
    }

    if (widget.isAddingAccount) {
      _lastAddAccountModuleMissing = false;
      _lastAddAccountDenial = null;
      _lastAddAccountDatabaseExpired = false;

      final success = await _addNewAccount(provider);
      if (!mounted) return;

      if (success) {
        await HapticsService.success();
        if (!mounted) return;
        setState(() {
          inlineError = null;
        });
      } else if (_lastAddAccountDenial != null) {
        final screenContext = context;
        // The dialog carries the reason; the provider's copy is cleared with
        // the inline one so [build]'s sync cannot put that same text back
        // under the form behind the dialog.
        setState(() {
          inlineError = null;
          provider.errorMessage = null;
        });
        showAccessDeniedDialog(
          context,
          denial: _lastAddAccountDenial!,
          // Pops CredentialsScreen and the ServerSetupScreen beneath it,
          // back to the already-logged-in account this flow started from.
          onClose: () => _popBack(screenContext, 2),
        );
      } else if (_lastAddAccountModuleMissing) {
        final screenContext = context;
        setState(() {
          inlineError = null;
          provider.errorMessage = null;
        });
        showModuleMissingDialog(
          context,
          onClose: () => _popBack(screenContext, 2),
        );
      } else if (_lastAddAccountDatabaseExpired) {
        await _rejectDatabaseExpired(provider);
      } else if (provider.errorMessage != null) {
        await HapticsService.error();
        if (!mounted) return;
        setState(() {
          inlineError = provider.errorMessage;
        });
      } else {
        // The attempt failed but deliberately left no message — the 2FA
        // case, which has already pushed the OTP screen on top of this one.
        setState(() {
          inlineError = null;
        });
      }
    } else {
      final biometricContext = BiometricContextService();
      biometricContext.startAccountOperation('login');

      final result = await provider.login(context);

      if (!mounted) return;

      switch (result) {
        case LoginResult.success:
          await HapticsService.success();
          if (!mounted) return;
          setState(() {
            inlineError = null;
          });

          await Future.delayed(const Duration(milliseconds: 100));
          if (!mounted) return;
          TextInput.finishAutofillContext(shouldSave: true);

          // The account that just signed in may not be the one whose data
          // these providers are still holding, so they are cleared before
          // AppEntry builds the home scaffold over them. This also returns
          // the bottom navigation to the Dashboard tab.
          resetAllAppProviders(context);

          // pushAndRemoveUntil, not push: the whole login stack is done
          // with, and leaving it underneath let the hardware back button
          // walk a signed-in user straight back onto the sign-in form.
          Navigator.of(context).pushAndRemoveUntil(
            dynamicRoute(context, const AppEntry()),
            (route) => false,
          );
          break;

        case LoginResult.twoFactorRequired:
          _openTotpPage(provider, isAddingAccount: false);
          break;

        // Both of these take the provider's own message rather than a
        // literal: [build] syncs `inlineError` back to
        // `provider.errorMessage` on the next frame regardless, so a
        // different literal here only flashes for one frame before being
        // replaced by the provider's wording.
        case LoginResult.invalidCredentials:
          await HapticsService.error();
          if (!mounted) return;
          setState(
            () => inlineError =
                provider.errorMessage ??
                'Incorrect email or password. Please check your login '
                    'credentials.',
          );
          break;

        case LoginResult.networkError:
          await HapticsService.error();
          if (!mounted) return;
          setState(
            () => inlineError =
                provider.errorMessage ??
                'Network error occurred. Please check your internet '
                    'connection and server URL.',
          );
          break;

        case LoginResult.moduleMissing:
          setState(() {
            inlineError = null;
            provider.errorMessage = null;
          });
          showModuleMissingDialog(context);
          break;

        case LoginResult.accessDenied:
          // A blocking dialog, like the missing-module case above: the
          // account is refused by the server outright, which an inline hint
          // under the form is easy to miss.
          setState(() {
            inlineError = null;
            provider.errorMessage = null;
          });
          showAccessDeniedDialog(
            context,
            denial: provider.accessDenial ?? AccessDenial.noTodoAccess,
          );
          break;

        case LoginResult.databaseExpired:
          await _rejectDatabaseExpired(provider);
          break;
      }
    }
  }

  Future<bool> _addNewAccount(LoginProvider provider) async {
    // Cleared up front the same way [LoginProvider.login] clears it, so a
    // message left over from the previous attempt cannot be restored by the
    // provider/inline-error sync in [build] while this attempt is running.
    provider.errorMessage = null;
    provider.setBusy(true);

    final biometricContext = BiometricContextService();
    final sessionService = SessionService.instance;
    final current = sessionService.currentSession;
    // Set once the new account is the active one, until it is accepted.
    var undoNeeded = false;

    Future<void> rollback() async {
      if (!undoNeeded) return;
      undoNeeded = false;
      if (current != null) {
        await OdooSessionManager.updateSession(current);
      } else {
        await OdooSessionManager.logout();
      }
    }

    try {
      biometricContext.startAccountOperation('add_account');

      String serverUrl = widget.url.isNotEmpty
          ? widget.url
          : (current?.serverUrl ?? '');
      // Learnt while signing in when the server picks its own database.
      String database = widget.serverPicksDatabase
          ? ''
          : widget.database.isNotEmpty
          ? widget.database
          : (current?.database ?? '');

      serverUrl = _ensureScheme(serverUrl);

      if (serverUrl.isEmpty ||
          (database.isEmpty && !widget.serverPicksDatabase)) {
        provider.errorMessage =
            'Server URL or Database is missing. Please go back and try again.';
        biometricContext.endAccountOperation('add_account');
        return false;
      }

      // A server that hides its database list names the database it picks
      // only to a signed-in user, so the account signs in through Odoo's
      // login form and that session is kept as the sign-in.
      String? sessionId;
      if (widget.serverPicksDatabase) {
        final signIn = await provider.signInOnServerDatabase(
          serverUrl: serverUrl,
          login: provider.emailController.text.trim(),
          password: provider.passwordController.text,
        );
        database = signIn.database;
        sessionId = signIn.sessionId;
      }

      final newSession = await OdooSessionManager.authenticate(
        serverUrl: serverUrl,
        database: database,
        username: provider.emailController.text.trim(),
        password: provider.passwordController.text,
        sessionId: sessionId,
      );

      if (newSession == null) {
        provider.errorMessage =
            'Incorrect email or password. Please check your login credentials.';
        biometricContext.endAccountOperation('add_account');
        return false;
      }
      undoNeeded = true;

      // OdooSessionManager.authenticate() already pointed the active session
      // at this new account the moment Odoo accepted the password — if the
      // checks below reject it, `current` (captured before authenticating)
      // is what gets restored so the previously active account is never
      // silently lost.
      //
      // Module is checked first: a server without the To-do module is always
      // reported as that, rather than blamed on the user's own access rights
      // (admins typically never bother granting them on a server that
      // doesn't have the module installed anyway). Portal/access is only
      // checked once the module is confirmed present.
      //
      // A session that ends during these checks is the new one, not that of
      // the account that was active: nobody is signed out for it.
      final accessService = TodoAccessService();
      final todoInstalled = await OdooSessionManager.withoutEndingSession(
        accessService.isTodoModuleInstalled,
      );
      if (!todoInstalled) {
        await rollback();
        _lastAddAccountModuleMissing = true;
        biometricContext.endAccountOperation('add_account');
        return false;
      }

      final denial = await OdooSessionManager.withoutEndingSession(
        accessService.checkUserAccess,
      );
      if (denial != null) {
        await rollback();
        _lastAddAccountDenial = denial;
        provider.errorMessage = denial.message;
        biometricContext.endAccountOperation('add_account');
        return false;
      }

      await OdooSessionManager.getClientEnsured();
      await OdooSessionManager.getAllowedCompaniesList();

      final fixedSession = newSession.copyWith(
        selectedCompanyId: newSession.companyId,
        allowedCompanyIds: newSession.allowedCompanyIds,
      );
      await OdooSessionManager.updateSession(fixedSession);
      undoNeeded = false;

      await sessionService.storeAccount(
        fixedSession,
        provider.passwordController.text,
        markAsCurrent: true,
      );

      try {
        final prefs = await SharedPreferences.getInstance();
        List<String> urls = prefs.getStringList('previous_server_urls') ?? [];
        if (!urls.contains(serverUrl)) {
          urls.insert(0, serverUrl);
          if (urls.length > 10) {
            urls = urls.take(10).toList();
          }
          await prefs.setStringList('previous_server_urls', urls);
        }
        await prefs.setString('server_db_$serverUrl', database);
      } catch (_) {}

      await sessionService.switchToAccount(fixedSession);

      if (mounted) {
        // Same reason as the sign-in path: the providers are still holding
        // the account this flow started from.
        resetAllAppProviders(context);
        Navigator.of(context).pushAndRemoveUntil(
          dynamicRoute(context, const AppEntry()),
          (route) => false,
        );
      }

      biometricContext.endAccountOperation('add_account');
      return true;
    } on DatabaseExpiredException {
      // Refused inside OdooSessionManager.authenticate, before the active
      // session was pointed at this account — there is nothing to roll back.
      _lastAddAccountDatabaseExpired = true;
      provider.errorMessage = DatabaseExpiredException.message;
      biometricContext.endAccountOperation('add_account');
      return false;
    } on ServerDatabaseSignInException catch (e) {
      // Refused while learning the database, before anything was changed.
      provider.errorMessage = e.message;
      biometricContext.endAccountOperation('add_account');
      return false;
    } catch (e) {
      await rollback();

      // With the database still unknown, the code screen signs in through
      // the login form, which needs no name.
      if (e is ServerDatabaseTwoFactorRequired || isTwoFactorError(e)) {
        // The account operation is deliberately left open across this hop:
        // ending it starts the biometric grace period, which would let the
        // app lock fire while the user is still entering their OTP. The OTP
        // screen closes it out when it finishes.
        if (!mounted) return false;
        _openTotpPage(provider, isAddingAccount: true);
        // Left blank rather than set: the OTP screen is now on top, and an
        // inline error under the form behind it is both unreachable and
        // wrong — the account was not refused, it just needs a second
        // factor.
        provider.errorMessage = null;
        return false;
      }

      // A wrong password reaches here as the raw OdooException from
      // [OdooSessionManager.authenticate], whose toString() is Odoo's whole
      // error map — server traceback included. Classified into the same one
      // sentence the sign-in screen shows instead of being dumped into the
      // inline error row verbatim.
      provider.errorMessage = authFailureMessage(
        e,
        fallback:
            'Could not add the account. Please check your credentials '
            'and server settings.',
      );
      biometricContext.endAccountOperation('add_account');
      return false;
    } finally {
      provider.setBusy(false);
    }
  }

  /// Prefixes [url] with a scheme when it has none.
  ///
  /// Uses [LoginProvider.selectedProtocol] — the protocol the user actually
  /// selected on the server-setup screen — rather than hard-coding
  /// `https://`. A schemeless [url] should not reach this method in the
  /// normal flow, but forcing HTTPS here would silently break an HTTP-only
  /// server if it ever did.
  String _ensureScheme(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return trimmed;
    final hasScheme =
        trimmed.startsWith('http://') || trimmed.startsWith('https://');
    return hasScheme ? trimmed : '${_provider.selectedProtocol}$trimmed';
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _provider,
      child: Consumer<LoginProvider>(
        builder: (context, provider, child) {
          if (provider.errorMessage != inlineError) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              setState(() {
                inlineError = provider.errorMessage;
              });
            });
          }

          return LoginLayout(
            title: widget.isAddingAccount ? 'Add Account' : 'Sign In',
            subtitle: widget.isAddingAccount
                ? 'Enter credentials for the new account'
                : 'Enter your credentials to continue',
            backButton: Positioned(
              top: 24,
              left: 0,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => Navigator.of(context).pop(),
                  borderRadius: BorderRadius.circular(32),
                  child: Container(
                    height: 64,
                    width: 64,
                    alignment: Alignment.center,
                    child: const HugeIcon(
                      icon: HugeIcons.strokeRoundedArrowLeft01,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ),
            ),
            child: Form(
              key: provider.formKey,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LoginTextField(
                      autofillHints: const [
                        AutofillHints.username,
                        AutofillHints.email,
                      ],
                      controller: provider.emailController,
                      hint: 'Email',
                      prefixIcon: HugeIcons.strokeRoundedMail01,
                      keyboardType: TextInputType.emailAddress,
                      enabled: !provider.disableFields,
                      focusNode: _emailFocus,
                      textInputAction: TextInputAction.next,
                      hasError: emailHasError,
                      autovalidateMode: _shouldValidate
                          ? AutovalidateMode.onUserInteraction
                          : AutovalidateMode.disabled,
                      validator: (value) {
                        if (provider.isLoadingDatabases || !_shouldValidate) {
                          return null;
                        }
                        if (value == null || value.isEmpty) {
                          return 'Email is required';
                        }
                        return null;
                      },
                      onChanged: (val) {
                        setState(() {
                          emailHasError = val.isEmpty;
                          // The provider's copy is cleared alongside the
                          // local one: [build] syncs `inlineError` back to
                          // `provider.errorMessage`, so clearing only the
                          // local field would put the message straight back
                          // on the next frame.
                          inlineError = null;
                          provider.errorMessage = null;
                        });
                      },
                      onFieldSubmitted: (_) {
                        FocusScope.of(context).requestFocus(_passwordFocus);
                      },
                    ),
                    const SizedBox(height: 16),

                    LoginTextField(
                      autofillHints: const [AutofillHints.password],
                      controller: provider.passwordController,
                      hint: 'Password',
                      prefixIcon: HugeIcons.strokeRoundedLockPassword,
                      obscureText: provider.obscurePassword,
                      enabled: !provider.disableFields,
                      focusNode: _passwordFocus,
                      textInputAction: TextInputAction.done,
                      hasError: passwordHasError,
                      autovalidateMode: _shouldValidate
                          ? AutovalidateMode.onUserInteraction
                          : AutovalidateMode.disabled,
                      validator: (value) {
                        if (provider.isLoadingDatabases || !_shouldValidate) {
                          return null;
                        }
                        if (value == null || value.isEmpty) {
                          return 'Password is required';
                        }
                        return null;
                      },
                      suffixIcon: IconButton(
                        icon: Icon(
                          provider.obscurePassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          color: Colors.black54,
                          size: 20,
                        ),
                        onPressed: provider.togglePasswordVisibility,
                      ),
                      onChanged: (val) {
                        setState(() {
                          passwordHasError = val.isEmpty;
                          inlineError = null;
                          provider.errorMessage = null;
                        });
                      },
                      onFieldSubmitted: (_) async {
                        if (!(provider.isLoading ||
                            provider.isLoadingDatabases)) {
                          await _handleSubmit(provider);
                        }
                      },
                    ),
                    const SizedBox(height: 8),

                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            dynamicRoute(
                              context,
                              // Both are required by ResetPasswordService to
                              // address the right server: pushed without them,
                              // the reset request had nowhere to go.
                              ResetPasswordScreen(
                                url: widget.url,
                                database: widget.database,
                              ),
                            ),
                          );
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          'Forgot Password?',
                          style: GoogleFonts.manrope(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),

                    LoginErrorDisplay(error: inlineError),

                    LoginButton(
                      text: widget.isAddingAccount ? 'Add Account' : 'Sign In',
                      isLoading: provider.isLoading,
                      loadingWidget: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            widget.isAddingAccount
                                ? 'Adding Account'
                                : 'Signing In',
                            style: GoogleFonts.manrope(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          SizedBox(width: 12),
                          LoadingWidget(
                            color: Colors.white,
                            size: 24,
                            variant: LoadingVariant.staggeredDots,
                          ),
                        ],
                      ),
                      onPressed:
                          provider.isLoading || provider.isLoadingDatabases
                          ? null
                          : () async {
                              await _handleSubmit(provider);
                            },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
