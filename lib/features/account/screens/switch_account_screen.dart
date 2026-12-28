import 'dart:async';
import 'dart:convert';
import 'package:dropdown_button2/dropdown_button2.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_dropdown_option_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mobo_project/app/app_entry.dart';
import 'package:mobo_project/core/models/appsession.dart';
import 'package:mobo_project/core/routing/page_transition.dart';
import 'package:mobo_project/core/services/haptics_service.dart';
import 'package:mobo_project/core/services/odoo_session_manager.dart';
import 'package:mobo_project/core/services/session_service.dart';
import 'package:mobo_project/core/utils/provider_utils.dart';
import 'package:mobo_project/features/login/pages/two_factor_authentication.dart';
import 'package:mobo_project/features/login/services/odoo_server_database.dart';
import 'package:mobo_project/features/login/providers/login_provider.dart';
import 'package:mobo_project/core/shared/widgets/snackbars/custom_snackbar.dart';

/// Two-step "add account" flow (server URL and database, then credentials) used from the profile area.
/// Authenticates against Odoo (with a two-factor fallback), stores the new account, switches to it and restarts the app shell.
class SwitchAccountScreen extends StatefulWidget {
  const SwitchAccountScreen({super.key});

  @override
  State<SwitchAccountScreen> createState() => _SwitchAccountScreenState();
}

/// State for [SwitchAccountScreen]; handles step transitions, URL history suggestions and the add-account authentication.
class _SwitchAccountScreenState extends State<SwitchAccountScreen>
    with TickerProviderStateMixin {
  bool _isPasswordVisible = false;
  bool _isAddingAccount = false;
  String? _formError;
  final FocusNode _urlFocusNode = FocusNode();
  Timer? _urlDebounce;

  List<String> _urlSuggestions = [];
  final Map<String, Map<String, String>> _urlHistory = {};

  @override
  void initState() {
    super.initState();
    _loadUrlSuggestions();
  }

  @override
  void dispose() {
    _urlFocusNode.dispose();
    _urlDebounce?.cancel();
    super.dispose();
  }

  Future<void> _loadUrlSuggestions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final entries = prefs.getStringList('urlHistory') ?? [];
      final legacyUrls = prefs.getStringList('previous_server_urls') ?? [];

      _urlHistory.clear();
      final List<String> suggestions = [];

      for (final entry in entries) {
        try {
          final decoded = jsonDecode(entry) as Map<String, dynamic>;
          final protocol = (decoded['protocol'] ?? 'https://').toString();
          final url = (decoded['url'] ?? '').toString();
          if (url.isEmpty) continue;
          final fullUrl = protocol.endsWith('://') ? '$protocol$url' : '$protocol://$url';
          suggestions.add(fullUrl);
          _urlHistory[fullUrl] = {
            'db': (decoded['db'] ?? '').toString(),
            'username': (decoded['username'] ?? '').toString(),
          };
        } catch (_) {
          if (entry.isNotEmpty) suggestions.add(entry);
        }
      }

      for (final url in legacyUrls) {
        if (!suggestions.contains(url)) suggestions.add(url);
      }

      setState(() {
        _urlSuggestions = suggestions.toSet().toList();
      });
    } catch (_) {}
  }

  Future<void> _saveUrlHistory({
    required String protocol,
    required String url,
    required String database,
    required String username,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final history = prefs.getStringList('urlHistory') ?? [];

      var finalProtocol = protocol;
      var finalUrl = url.trim();
      if (finalUrl.startsWith('https://')) {
        finalProtocol = 'https://';
        finalUrl = finalUrl.replaceFirst('https://', '');
      } else if (finalUrl.startsWith('http://')) {
        finalProtocol = 'http://';
        finalUrl = finalUrl.replaceFirst('http://', '');
      }

      final entry = jsonEncode({
        'protocol': finalProtocol,
        'url': finalUrl,
        'db': database,
        'username': username,
      });

      history.removeWhere((e) {
        try {
          final d = jsonDecode(e) as Map<String, dynamic>;
          return d['url'] == finalUrl && d['protocol'] == finalProtocol;
        } catch (_) {
          return false;
        }
      });
      history.insert(0, entry);
      await prefs.setStringList('urlHistory', history.take(10).toList());
    } catch (_) {}
  }

  String _formatLoginError(dynamic error) {
    final s = error.toString().toLowerCase();
    if (s.contains('accessdenied') ||
        s.contains('wrong login/password') ||
        s.contains('invalid login')) {
      return 'Incorrect username or password. Please check your login credentials.';
    } else if (s.contains('html instead of json') || s.contains('formatexception')) {
      return 'Server configuration issue. This may not be an Odoo server or the URL is incorrect.';
    } else if (s.contains('user not found') || s.contains('no such user')) {
      return 'User account not found. Please check your email address or contact your administrator.';
    } else if (s.contains('database') && s.contains('not found')) {
      return 'Selected database is not available. Please choose a different database.';
    } else if (s.contains('network') || s.contains('socket')) {
      return 'Network connection failed. Please check your internet connection.';
    } else if (s.contains('timeout')) {
      return 'Connection timed out. The server may be slow or unreachable.';
    } else if (s.contains('unauthorized') || s.contains('403')) {
      return 'Access denied. Your account may not have permission to access this database.';
    } else if (s.contains('server') || s.contains('500')) {
      return 'Server error occurred. Please try again later or contact your administrator.';
    } else if (s.contains('ssl') || s.contains('certificate')) {
      return 'SSL connection failed. Try using HTTP instead of HTTPS.';
    } else if (s.contains('connection refused')) {
      return 'Server is not responding. Please verify the server URL and try again.';
    }
    return 'Login failed. Please check your credentials and server settings.';
  }

  Future<void> _handleStepTransition(LoginProvider provider) async {
    if (provider.currentStep == 0) {
      if (provider.urlController.text.trim().isEmpty) {
        setState(() => _formError = 'Server URL is required');
        await HapticsService.light();
        return;
      }
      if (!provider.serverPicksDatabase &&
          (provider.database == null || provider.database!.isEmpty)) {
        setState(() => _formError = 'Please select a database');
        await HapticsService.light();
        return;
      }
      setState(() => _formError = null);
      provider.setStep(1);
    } else {
      final formValid = provider.formKey.currentState?.validate() ?? false;
      if (!formValid) {
        await HapticsService.warning();
        return;
      }

      final serverUrl = provider.getFullUrl();
      // Learnt while signing in when the server picks its own database.
      var database = provider.serverPicksDatabase ? '' : provider.database!;
      final username = provider.emailController.text.trim();
      final password = provider.passwordController.text;

      setState(() {
        _isAddingAccount = true;
        _formError = null;
      });

      AppSessionData? newSession;
      try {
        try {
          // A server that hides its database list names the database it
          // picks only to a signed-in user, so the account signs in through
          // Odoo's login form and that session is kept as the sign-in. Its
          // two-factor prompt is handled below like any other.
          String? sessionId;
          if (provider.serverPicksDatabase) {
            final signIn = await provider.signInOnServerDatabase(
              serverUrl: serverUrl,
              login: username,
              password: password,
            );
            database = signIn.database;
            sessionId = signIn.sessionId;
          }
          newSession = await OdooSessionManager.authenticate(
            serverUrl: serverUrl,
            database: database,
            username: username,
            password: password,
            sessionId: sessionId,
          );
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
                builder: (_) => TotpPage(
                  serverUrl: serverUrl,
                  database: database,
                  username: username,
                  password: password,
                  protocol: provider.selectedProtocol,
                ),
              ),
            );
            if (result == true) {
              newSession = await OdooSessionManager.getCurrentSession();
            } else {
              setState(() => _isAddingAccount = false);
              return;
            }
          } else {
            rethrow;
          }
        }

        if (newSession == null) {
          setState(() => _formError =
              'Authentication failed. Please check your credentials.');
          await HapticsService.error();
          return;
        }

        final sessionService = SessionService.instance;
        await sessionService.storeAccount(newSession, password);

        if (mounted) {
          await resetAllAppProviders(context);
        }

        await sessionService.switchToAccount(newSession);

        await _saveUrlHistory(
          protocol: provider.selectedProtocol,
          url: provider.urlController.text.trim(),
          database: database.isNotEmpty ? database : newSession.database,
          username: username,
        );

        if (mounted) {
          unawaited(refreshAllAppProviders(context));
        }

        if (!mounted) return;

        Navigator.of(context).pushAndRemoveUntil(
          dynamicRoute(context, const AppEntry()),
          (route) => false,
        );

        CustomSnackbar.showSuccess(context, 'Account added successfully');
      } catch (e) {
        if (mounted) {
          setState(
            () => _formError = e is ServerDatabaseSignInException
                ? e.message
                : _formatLoginError(e),
          );
        }
        await HapticsService.error();
      } finally {
        if (mounted) setState(() => _isAddingAccount = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => LoginProvider(),
      child: Consumer<LoginProvider>(
        builder: (context, provider, child) {
          final busy = _isAddingAccount || provider.isLoadingDatabases;

          return Scaffold(
            body: Stack(
              children: [
                Positioned.fill(
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Color(0xFF030712),
                      image: DecorationImage(
                        image: AssetImage('assets/images/loginbg.png'),
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),

                Positioned(
                  top: 0,
                  left: 0,
                  child: SafeArea(
                    bottom: false,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: busy
                            ? null
                            : () {
                                if (provider.currentStep == 1) {
                                  provider.setStep(0);
                                } else {
                                  Navigator.of(context).pop();
                                }
                              },
                        borderRadius: BorderRadius.circular(32),
                        child: Container(
                          height: 64,
                          width: 64,
                          alignment: Alignment.center,
                          child: HugeIcon(
                            icon: HugeIcons.strokeRoundedArrowLeft01,
                            color: busy ? Colors.white54 : Colors.white,
                            size: 24,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SvgPicture.asset(
                          'assets/images/app-logo/project-icon.svg',
                          width: 30,
                          height: 30,
                          colorFilter: const ColorFilter.mode(
                            Colors.white,
                            BlendMode.srcIn,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          'Mobo Project',
                          style: TextStyle(
                            fontFamily: 'YaroRg',
                            fontWeight: FontWeight.w400,
                            color: Colors.white,
                            fontSize: 24,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: SafeArea(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 24.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const SizedBox(height: 60),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                provider.currentStep == 0
                                    ? 'Add New Account'
                                    : 'Login',
                                maxLines: 1,
                                style: GoogleFonts.montserrat(
                                  fontSize: 32,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              provider.currentStep == 0
                                  ? 'Enter your server details to continue'
                                  : 'Enter your credentials to continue',
                              style: GoogleFonts.manrope(
                                color: Colors.white70,
                                fontSize: 14,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                            const SizedBox(height: 32),
                            Form(
                              key: provider.formKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (provider.currentStep == 0) ...[
                                    _buildUrlInput(provider),
                                    if (!provider.databaseSettled) ...[
                                      const SizedBox(height: 20),
                                      _buildDatabaseDropdown(provider),
                                    ],
                                  ] else ...[
                                    _buildInputField(
                                      controller: provider.emailController,
                                      label: 'Username',
                                      icon: HugeIcons.strokeRoundedUser03,
                                      enabled: !_isAddingAccount,
                                    ),
                                    const SizedBox(height: 20),
                                    _buildInputField(
                                      controller: provider.passwordController,
                                      label: 'Password',
                                      obscure: true,
                                      icon: HugeIcons
                                          .strokeRoundedSquareLockPassword,
                                      isPasswordField: true,
                                      enabled: !_isAddingAccount,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (_formError != null ||
                                provider.errorMessage != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 12.0),
                                child: Text(
                                  _formError ?? provider.errorMessage!,
                                  style: GoogleFonts.manrope(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            const SizedBox(height: 24),
                            _buildPrimaryButton(provider),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildPrimaryButton(LoginProvider provider) {
    final isStepZero = provider.currentStep == 0;
    final loading = isStepZero ? provider.isLoadingDatabases : _isAddingAccount;
    final disabled = isStepZero
        ? (!provider.urlCheck ||
              (!provider.databaseSettled &&
                  (provider.dropdownItems.isEmpty ||
                      provider.database == null)))
        : false;

    return SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton(
        onPressed: (loading || disabled)
            ? null
            : () => _handleStepTransition(provider),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.black,
          disabledBackgroundColor: Colors.grey[800],
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        child: loading
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    isStepZero ? 'Checking' : 'Adding',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  LoadingAnimationWidget.staggeredDotsWave(
                    color: Colors.white,
                    size: 28,
                  ),
                ],
              )
            : Text(
                isStepZero ? 'Next' : 'Add Account',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
      ),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    required String label,
    bool obscure = false,
    dynamic icon,
    bool isPasswordField = false,
    bool enabled = true,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: isPasswordField ? !_isPasswordVisible : obscure,
      enabled: enabled,
      validator: (value) {
        if (value == null || value.isEmpty) return '$label is required';
        return null;
      },
      style: GoogleFonts.manrope(color: Colors.black, fontSize: 14),
      decoration: InputDecoration(
        hintText: label,
        hintStyle: GoogleFonts.manrope(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: Colors.black.withValues(alpha: .4),
        ),
        prefixIcon: icon != null
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: HugeIcon(icon: icon, color: Colors.black54, size: 18),
              )
            : null,
        suffixIcon: isPasswordField
            ? IconButton(
                icon: Icon(
                  _isPasswordVisible ? Icons.visibility : Icons.visibility_off,
                  color: _isPasswordVisible ? Colors.black26 : Colors.black54,
                  size: 20,
                ),
                onPressed: () =>
                    setState(() => _isPasswordVisible = !_isPasswordVisible),
              )
            : null,
        filled: true,
        fillColor: Colors.white,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        errorStyle: GoogleFonts.manrope(
          color: Colors.white,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  /// Drops the previous server's result, running lookup and error at once.
  void _onAddressEdited(LoginProvider provider) {
    _urlDebounce?.cancel();
    if (_formError != null) setState(() => _formError = null);
    provider.clearSettledDatabase();
  }

  Widget _buildUrlInput(LoginProvider provider) {
    return RawAutocomplete<String>(
      textEditingController: provider.urlController,
      focusNode: _urlFocusNode,
      optionsBuilder: (TextEditingValue value) {
        final input = value.text.toLowerCase().trim();
        if (input.isEmpty) return _urlSuggestions;
        return _urlSuggestions.where((u) {
          final stripped =
              u.replaceFirst(RegExp(r'^https?://'), '').toLowerCase();
          return stripped.contains(input) && stripped != input;
        });
      },
      onSelected: (String selection) {
        provider.setUrlFromFullUrl(selection);
        _onAddressEdited(provider);
        final entry = _urlHistory[selection];
        if (entry != null && (entry['db']?.isNotEmpty ?? false)) {
          provider.setDatabase(entry['db']);
        }
        provider.fetchDatabaseList();
      },
      fieldViewBuilder: (context, fieldController, focusNode, onSubmitted) {
        return TextFormField(
          controller: fieldController,
          focusNode: focusNode,
          enabled: !_isAddingAccount,
          style: GoogleFonts.manrope(
            color: Colors.black,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
          onChanged: (val) {
            _onAddressEdited(provider);
            final trimmed = val.trim();
            if (trimmed.isEmpty) return;
            _urlDebounce = Timer(const Duration(milliseconds: 700), () {
              if (!mounted) return;
              if (provider.isValidUrl(trimmed)) {
                provider.fetchDatabaseList();
              }
            });
          },
          decoration: InputDecoration(
            hintText: 'Enter Server Address',
            hintStyle: GoogleFonts.manrope(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: Colors.black.withValues(alpha: .4),
            ),
            prefixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(width: 12),
                const HugeIcon(
                  icon: HugeIcons.strokeRoundedServerStack01,
                  size: 18,
                  color: Colors.black54,
                ),
                const SizedBox(width: 8),
                DropdownButtonHideUnderline(
                  child: DropdownButton2<String>(
                    value: provider.selectedProtocol,
                    items: ['http://', 'https://']
                        .map(
                          (p) => DropdownMenuItem(
                            value: p,
                            child: Text(
                              p,
                              style: GoogleFonts.manrope(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Colors.black,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: _isAddingAccount
                        ? null
                        : (value) {
                            if (value != null) {
                              provider.setProtocol(value);
                              _onAddressEdited(provider);
                              if (provider.isValidUrl(
                                  provider.urlController.text)) {
                                provider.fetchDatabaseList();
                              }
                            }
                          },
                    buttonStyleData: const ButtonStyleData(
                      padding: EdgeInsets.zero,
                      height: 36,
                      width: 75,
                    ),
                    menuItemStyleData: MoboDropdownMenu.compactItemStyle,
                    dropdownStyleData: DropdownStyleData(
                      maxHeight: 350,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                Container(
                  height: 24,
                  width: 1,
                  color: Colors.black12,
                  margin: const EdgeInsets.only(right: 8),
                ),
              ],
            ),
            suffixIcon: provider.isLoadingDatabases
                ? const Padding(
                    padding: EdgeInsets.all(12.0),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          Colors.black54,
                        ),
                      ),
                    ),
                  )
                : null,
            filled: true,
            fillColor: Colors.white,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 0,
              minHeight: 0,
            ),
          ),
          validator: (value) {
            if (value == null || value.isEmpty) {
              return 'Server URL is required';
            }
            return null;
          },
        );
      },
      optionsViewBuilder: (context, onSelected, options) {
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            color: Colors.transparent,
            child: Container(
              width: MediaQuery.of(context).size.width - 96,
              margin: const EdgeInsets.only(top: 5),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.2),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ListView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                itemCount: options.length,
                itemBuilder: (context, index) {
                  final option = options.elementAt(index);
                  return InkWell(
                    onTap: () => onSelected(option),
                    child: Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: Text(
                        option,
                        style: GoogleFonts.manrope(
                          fontSize: 14,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDatabaseDropdown(LoginProvider provider) {
    return DropdownButtonHideUnderline(
      child: DropdownButtonFormField2<String>(
        value: provider.dropdownItems.contains(provider.database)
            ? provider.database
            : null,
        isExpanded: true,
        decoration: InputDecoration(
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          prefixIcon: const Padding(
            padding: EdgeInsets.only(left: 10, right: 0),
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedDatabase,
              size: 18,
              color: Colors.black54,
            ),
          ),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 14,
            minHeight: 20,
          ),
          errorStyle: GoogleFonts.manrope(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        hint: Text(
          provider.isLoadingDatabases
              ? 'Fetching databases...'
              : 'Select Database',
          style: GoogleFonts.manrope(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: Colors.black.withValues(alpha: .4),
          ),
        ),
        items: provider.dropdownItems
            .map(
              (item) => DropdownMenuItem<String>(
                value: item,
                child: Text(
                  item,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.manrope(
                    fontSize: 14,
                    color: Colors.black,
                  ),
                  maxLines: 1,
                ),
              ),
            )
            .toList(),
        validator: (value) {
          if (value == null) return 'Please select a database';
          return null;
        },
        onChanged: _isAddingAccount ? null : (value) => provider.setDatabase(value),
        buttonStyleData: const ButtonStyleData(padding: EdgeInsets.only(right: 8)),
        menuItemStyleData: MoboDropdownMenu.itemStyle,
        iconStyleData: const IconStyleData(
          icon: HugeIcon(icon: HugeIcons.strokeRoundedArrowDown01, size: 18, color: Colors.black45),
          iconSize: 18,
        ),
        dropdownStyleData: DropdownStyleData(
          maxHeight: 350,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
