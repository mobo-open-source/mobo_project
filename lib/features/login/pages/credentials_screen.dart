import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_project/core/services/haptics_service.dart';

import 'package:provider/provider.dart';
import '../../../core/shared/widgets/loaders/loading_widget.dart';
import '../../../app/app_entry.dart';
import '../../../core/routing/page_transition.dart';
import '../providers/login_provider.dart';
import '../services/odoo_server_database.dart';
import 'reset_password_screen.dart';
import 'login_layout.dart';
import '../../../core/services/session_service.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/services/biometric_context_service.dart';
import '../../../core/services/biometric_service.dart';
import '../../../core/utils/provider_utils.dart';
import '../../../core/exceptions/odoo_error_mapper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'two_factor_authentication.dart';

/// Screen for entering user credentials (email/password) as the second step of the login flow.
class CredentialsScreen extends StatefulWidget {
  /// Odoo server URL chosen on the previous step.
  final String url;
  /// Odoo database chosen on the previous step.
  final String database;
  /// When true, the screen adds an account to an existing session instead of signing in.
  final bool isAddingAccount;
  /// Username to prefill in the login field, if any.
  final String? prefilledUsername;

  /// The server hides its database list and picks its own database, so
  /// [database] is empty and the name is learnt while signing in.
  final bool serverPicksDatabase;

  const CredentialsScreen({
    super.key,
    required this.url,
    required this.database,
    this.isAddingAccount = false,
    this.prefilledUsername,
    this.serverPicksDatabase = false,
  });

  @override
  State<CredentialsScreen> createState() => _CredentialsScreenState();
}

class _CredentialsScreenState extends State<CredentialsScreen> {
  late LoginProvider _provider;

  // Control when to show validation messages
  bool _shouldValidate = false;

  // Track field-level errors
  bool emailHasError = false;
  bool passwordHasError = false;

  // General/inline error shown under fields
  String? inlineError;

  // Focus management
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _provider = LoginProvider();

    // Set the URL and database from the previous screen
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _provider.urlController.text = widget.url;
      _provider.serverPicksDatabase = widget.serverPicksDatabase;
      _provider.setDatabase(widget.database);

      // Set prefilled username if provided
      if (widget.prefilledUsername != null &&
          widget.prefilledUsername!.isNotEmpty) {
        _provider.emailController.text = widget.prefilledUsername!;
      }

      // Smart autofocus: if email is empty, focus email; otherwise focus password
      if (mounted) {
        if (_provider.emailController.text.isEmpty) {
          FocusScope.of(context).requestFocus(_emailFocus);
        } else {
          FocusScope.of(context).requestFocus(_passwordFocus);
        }
      }
    });
  }

  // Unified submit handler used by both the Sign In button and Enter key on password field
  /// Validates input and triggers the login process via the [LoginProvider].
  Future<void> _handleSubmit(LoginProvider provider) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _shouldValidate = true;
    });
    final formValid = provider.formKey.currentState?.validate() ?? false;
    setState(() {
      emailHasError = provider.emailController.text.isEmpty;
      final pwd = provider.passwordController.text;
      passwordHasError = pwd.isEmpty || pwd.isEmpty;
      inlineError = null;
    });

    if (!formValid) {
      await HapticsService.warning();
      return;
    }

    if (widget.isAddingAccount) {
      bool success = false;
      try {
        success = await _addNewAccount(provider);
      } catch (e) {
        final msg = e.toString().toLowerCase();
        if (msg.contains('two-factor') ||
            msg.contains('two factor') ||
            msg.contains('2fa') ||
            msg.contains('totp') ||
            msg.contains('token_expired') ||
            (msg.contains('null') && msg.contains('subtype'))) {
          if (!mounted) return;
          final result = await Navigator.push<bool>(
            context,
            MaterialPageRoute(
              builder: (context) => TotpPage(
                serverUrl: provider.getFullUrl(),
                database: widget.database,
                username: provider.emailController.text.trim(),
                password: provider.passwordController.text,
                protocol: provider.selectedProtocol,
              ),
            ),
          );
          if (result == true) {
            final session = await OdooSessionManager.getCurrentSession();
            if (session != null) {
              await SessionService.instance.storeAccount(
                session,
                provider.passwordController.text,
                markAsCurrent: true,
              );
            }
            success = true;
          }
        }
      }

      if (!mounted) return;
      if (success) {
        HapticsService.success();

        setState(() {
          inlineError = null;
        });
        if (mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => AppEntry()),
          );
        }
      } else {
        HapticsService.error();
        if (!mounted) return;
        setState(() {
          inlineError = provider.errorMessage ?? 'Failed to add account';
        });
      }
    } else {
      final biometricContext = BiometricContextService();
      biometricContext.startAccountOperation('login');

      bool ok = false;
      try {
        if (await BiometricService.shouldPromptBiometric()) {
          final authenticated = await BiometricService.authenticateWithBiometrics();
          if (authenticated) {
            ok = await provider.login(context);
          }
        } else {
          ok = await provider.login(context);
        }
      } catch (e) {
        final msg = e.toString().toLowerCase();
        if (msg.contains('two-factor') ||
            msg.contains('two factor') ||
            msg.contains('2fa') ||
            msg.contains('totp') ||
            msg.contains('token_expired') ||
            (msg.contains('null') && msg.contains('subtype'))) {
          if (!mounted) return;
          final result = await Navigator.push<bool>(
            context,
            MaterialPageRoute(
              builder: (context) => TotpPage(
                serverUrl: provider.getFullUrl(),
                database: widget.database,
                username: provider.emailController.text.trim(),
                password: provider.passwordController.text,
                protocol: provider.selectedProtocol,
              ),
            ),
          );
          if (result == true) {
            ok = true;
          }
        }
      }

      if (!mounted) return;
      if (ok) {
        HapticsService.success();
        setState(() {
          inlineError = null;
        });

        await Future.delayed(const Duration(milliseconds: 100));

        TextInput.finishAutofillContext(shouldSave: true);
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (context) => const AppEntry()),
          (route) => false,
        );
      }
    }
  }

  @override
  void dispose() {
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _provider.dispose();
    super.dispose();
  }

  Future<bool> _addNewAccount(LoginProvider provider) async {
    // Unlike `provider.login()` (the normal sign-in path, which manages
    // `isLoading` internally), this "add account" path never touched it at
    // all — the `LoginButton`'s spinner never showed for the whole
    // duration of the request. Mirror the same start/finally reset here.
    setState(() => provider.isLoading = true);
    try {
      // Mark as account operation to prevent biometric prompt
      final biometricContext = BiometricContextService();
      biometricContext.startAccountOperation('add_account');
      // Derive serverUrl and database from passed params or current session
      final sessionService = SessionService.instance;
      final current = sessionService.currentSession;
      String serverUrl = widget.url.isNotEmpty
          ? widget.url
          : (current?.serverUrl ?? '');
      // Learnt while signing in when the server picks its own database.
      String database = widget.serverPicksDatabase
          ? ''
          : widget.database.isNotEmpty
          ? widget.database
          : (current?.database ?? '');

      // Ensure URL has scheme to avoid: Bad state: Cannot use origin without a scheme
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
        try {
          final signIn = await provider.signInOnServerDatabase(
            serverUrl: serverUrl,
            login: provider.emailController.text.trim(),
            password: provider.passwordController.text,
          );
          database = signIn.database;
          sessionId = signIn.sessionId;
        } on ServerDatabaseSignInException catch (e) {
          provider.errorMessage = e.message;
          biometricContext.endAccountOperation('add_account');
          return false;
        }
      }
      // Authenticate with the new credentials
      final newSession = await OdooSessionManager.authenticate(
        serverUrl: serverUrl,
        database: database,
        username: provider.emailController.text.trim(),
        password: provider.passwordController.text,
        sessionId: sessionId,
      );

      if (newSession == null) {
        provider.errorMessage =
            'Authentication failed. Please check your credentials.';
        biometricContext.endAccountOperation('add_account');
        return false;
      }

      // Store the new account and mark as current
      await sessionService.storeAccount(
        newSession,
        provider.passwordController.text,
        markAsCurrent: true,
      );

      // Persist server URL history and server->database mapping for reuse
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
        // Save mapping: server -> database
        await prefs.setString('server_db_$serverUrl', database);
      } catch (_) {
        // Non-fatal: ignore persistence errors
      }

      // Clear outgoing account's provider/disk caches so nothing from the
      // previously active session bleeds into the new account's UI.
      if (mounted) {
        await resetAllAppProviders(context);
      }

      // Switch to the new account
      await sessionService.switchToAccount(newSession);

      // Prime providers for the new session in the background so the
      // dashboard / profile / configuration screens mount with fresh data.
      if (mounted) {
        unawaited(refreshAllAppProviders(context));
      }

      // Navigate to AppEntry so startup checks (including inventory module check)
      // can run and show MissingInventoryScreen if needed.
      if (mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          dynamicRoute(context, const AppEntry()),
          (route) => false,
        );
      }

      biometricContext.endAccountOperation('add_account');
      return true;
    } catch (e) {
      provider.errorMessage =
          'Failed to add account: ${OdooErrorMapper.toUserMessage(e)}';
      final biometricContext = BiometricContextService();
      biometricContext.endAccountOperation('add_account');
      return false;
    } finally {
      if (mounted) setState(() => provider.isLoading = false);
    }
  }

  // Ensures the URL has a scheme (http/https). Defaults to https if missing.
  /// Ensures the provided [url] has a valid protocol prefix (http/https).
  String _ensureScheme(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return trimmed;
    final hasScheme =
        trimmed.startsWith('http://') || trimmed.startsWith('https://');
    return hasScheme ? trimmed : 'https://$trimmed';
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: _provider,
      child: Consumer<LoginProvider>(
        builder: (context, provider, child) {
          // Sync inlineError with provider.errorMessage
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
                    // Email Field
                    LoginTextField(
                      autofillHints: const [
                        AutofillHints.username,
                        AutofillHints.email,
                      ],
                      controller: provider.emailController,
                      hint: 'Username',
                      prefixIcon: HugeIcon(
                        icon: HugeIcons.strokeRoundedUser03,
                        size: 20,
                      ),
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
                          if (inlineError != null) {
                            inlineError = null;
                          }
                        });
                      },
                      onFieldSubmitted: (_) {
                        FocusScope.of(context).requestFocus(_passwordFocus);
                      },
                    ),
                    const SizedBox(height: 16),

                    // Password Field
                    LoginTextField(
                      autofillHints: const [AutofillHints.password],
                      controller: provider.passwordController,
                      hint: 'Password',
                      prefixIcon: HugeIcon(
                        icon: HugeIcons.strokeRoundedLockPassword,
                        size: 20,
                      ),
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
                        if (value.isEmpty) {
                          return 'Password must be at least 1 characters';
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
                          passwordHasError = val.isEmpty || val.isEmpty;
                          if (inlineError != null) {
                            inlineError = null;
                          }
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

                    // Forgot Password Button
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () {
                          // FastNavigation.navigateTo(
                          //   context,
                          //   ResetPasswordScreen(
                          //     url: widget.url,
                          //     database: widget.database,
                          //   ),
                          //   fromLeft: false,
                          Navigator.push(
                            context,
                            dynamicRoute(
                              context,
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

                    // Error display
                    LoginErrorDisplay(error: inlineError),

                    // Sign In Button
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
                          const SizedBox(width: 12),
                          const LoadingWidget(
                            color: Colors.white,
                            size: 20,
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
