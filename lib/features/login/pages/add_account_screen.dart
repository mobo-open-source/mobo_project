import 'dart:async';
import 'package:dropdown_button2/dropdown_button2.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_dropdown_option_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:mobo_project/core/services/haptics_service.dart';
import 'package:mobo_project/features/login/pages/two_factor_authentication.dart';
import 'package:mobo_project/core/models/appsession.dart';
import 'package:provider/provider.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/services/session_service.dart';
import '../../../core/utils/provider_utils.dart';
import '../../../core/shared/widgets/snackbars/custom_snackbar.dart';
import '../providers/login_provider.dart';
import '../../../app/app_entry.dart';
import '../../../core/routing/page_transition.dart';

/// Two-step screen for adding another Odoo account: server and database first,
/// then credentials (with a TOTP page if two-factor is required). On success the
/// account is stored and the app switches to it.
class AddAccountScreen extends StatefulWidget {
  const AddAccountScreen({super.key});

  @override
  State<AddAccountScreen> createState() => _AddAccountScreenState();
}

class _AddAccountScreenState extends State<AddAccountScreen>
    with TickerProviderStateMixin {
  // Control when to show validation messages
  bool _shouldValidate = false;
  bool _isPasswordVisible = false;

  // Track field-level errors
  bool urlHasError = false;
  bool dbHasError = false;

  // Debounce timer for auto-fetching databases on URL change
  Timer? _urlDebounce;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _urlDebounce?.cancel();
    super.dispose();
  }

  Future<void> _handleStepTransition(LoginProvider provider) async {
    setState(() {
      _shouldValidate = true;
    });

    if (provider.currentStep == 0) {
      // Step 0 validation: URL must be valid and DB must be selected
      final isUrlValid = provider.isValidUrl(provider.urlController.text.trim());
      final isDbSelected =
          provider.database != null && provider.database!.isNotEmpty;

      if (!isUrlValid) {
        setState(() {
          urlHasError = true;
        });
        await HapticsService.light();
        return;
      }

      if (!isDbSelected) {
        setState(() {
          dbHasError = true;
        });
        await HapticsService.light();
        return;
      }

      // If all good, move to step 1
      setState(() {
        _shouldValidate = false; // Reset for next step
      });
      provider.setStep(1);
    } else {
      // Step 1: Actually add the account
      final formValid = provider.formKey.currentState?.validate() ?? false;

      if (!formValid) {
        await HapticsService.warning();
        return;
      }

      try {
        final serverUrl = provider.getFullUrl();
        final database = provider.database!;
        final username = provider.emailController.text.trim();
        final password = provider.passwordController.text;

        provider.setLoading(true);

        // Authenticate with the new credentials
        AppSessionData? newSession;
        try {
          newSession = await OdooSessionManager.authenticate(
            serverUrl: serverUrl,
            database: database,
            username: username,
            password: password,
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
                builder: (context) => TotpPage(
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
              provider.setLoading(false);
              return;
            }
          } else {
            rethrow;
          }
        }

        if (newSession == null) {
          provider.errorMessage =
              'Authentication failed. Please check your credentials.';
          await HapticsService.error();
          provider.setLoading(false);
          return;
        }

        // Store the new account and switch to it
        final sessionService = SessionService.instance;
        await sessionService.storeAccount(newSession, password);

        // Clear previous account's cached provider data before the session
        // swap so the dashboard/profile/configuration screens don't render
        // stale data for the outgoing account.
        if (mounted) {
          await resetAllAppProviders(context);
        }

        await sessionService.switchToAccount(newSession);

        if (mounted) {
          unawaited(refreshAllAppProviders(context));
        }

        if (!mounted) return;

        Navigator.of(context).pushAndRemoveUntil(
          dynamicRoute(context, const AppEntry()),
          (route) => false,
        );

        CustomSnackbar.showSuccess(
          context,
          'Account added successfully',
        );
      } catch (e) {
        // Show the error inline — do NOT navigate away so the user
        // keeps their existing active session.
        provider.setLoading(false);
        provider.errorMessage = provider.formatError(e);
        await HapticsService.error();
        return;
      } finally {
        provider.setLoading(false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ChangeNotifierProvider(
      create: (_) => LoginProvider(),
      child: Consumer<LoginProvider>(
        builder: (context, provider, child) {
          return Scaffold(
            body: Stack(
              children: [
                // Background
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      image: const DecorationImage(
                        image: AssetImage('assets/images/loginbg.png'),
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),

                // Back Button
                Positioned(
                  top: 0,
                  left: 0,
                  child: SafeArea(
                    bottom: false,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: provider.isLoading
                            ? null
                            : () {
                                if (provider.currentStep == 1) {
                                  provider.setStep(0);
                                  setState(() {
                                    _shouldValidate = false;
                                  });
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
                            color: provider.isLoading
                                ? Colors.white54
                                : Colors.white,
                            size: 24,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // Logo/Header
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SvgPicture.asset(
                          "assets/images/app-logo/project-icon.svg",
                          width: 24,
                          height: 24,
                          fit: BoxFit.fitWidth,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'mobo project',
                          style: TextStyle(
                            fontWeight: FontWeight.w400,
                            color: Colors.white,
                            fontSize: 24,
                          ).copyWith(fontFamily: 'YaroRg'),
                        ),
                      ],
                    ),
                  ),
                ),

                // Main Content
                Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: SafeArea(
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 24.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const SizedBox(height: 65),
                            Align(
                              alignment: Alignment.center,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  "Add New Account",
                                  maxLines: 1,
                                  style: GoogleFonts.montserrat(
                                    fontSize: 32,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Enter your credentials to continue',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 14,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                            const SizedBox(height: 30),
                            Form(
                              key: provider.formKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (provider.currentStep == 0) ...[
                                    _buildUrlInput(provider),
                                    const SizedBox(height: 20),
                                    if (provider.dropdownItems.isNotEmpty ||
                                        provider.isLoadingDatabases) ...[
                                      _buildDatabaseDropdown(provider),
                                      const SizedBox(height: 20),
                                    ],
                                  ] else ...[
                                    _buildInputField(
                                      controller: provider.emailController,
                                      label: "Username",
                                      icon: HugeIcons.strokeRoundedUser03,
                                      enabled: !provider.isLoading,
                                    ),
                                    const SizedBox(height: 20),
                                    _buildInputField(
                                      controller: provider.passwordController,
                                      label: "Password",
                                      obscure: true,
                                      icon: HugeIcons
                                          .strokeRoundedSquareLockPassword,
                                      isPasswordField: true,
                                      enabled: !provider.isLoading,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (provider.errorMessage != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 8.0),
                                child: Text(
                                  provider.errorMessage!,
                                  style: TextStyle(
                                    color: Colors.red[300],
                                    fontSize: 12,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            const SizedBox(height: 16),
                            SizedBox(
                              width: double.infinity,
                              height: 48,
                              child: ElevatedButton(
                                onPressed:
                                    provider.isLoading ||
                                        (provider.currentStep == 0 &&
                                            (provider.isLoadingDatabases ||
                                                !provider.urlCheck))
                                    ? null
                                    : () => _handleStepTransition(provider),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.black,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  elevation: 0,
                                ),
                                child: provider.isLoading
                                    ? Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            'Adding',
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.white,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          LoadingAnimationWidget
                                              .staggeredDotsWave(
                                            color: Colors.white,
                                            size: 28,
                                          ),
                                        ],
                                      )
                                    : Text(
                                        provider.currentStep == 0
                                            ? 'Next'
                                            : 'Add Account',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                              ),
                            ),
                            const SizedBox(height: 16),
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
        if (!_shouldValidate) return null;
        if (value == null || value.isEmpty) {
          return '$label is required';
        }
        return null;
      },
      style: TextStyle(color: Colors.black, fontSize: 14),
      decoration: InputDecoration(
        hintText: label,
        hintStyle: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: Colors.black.withOpacity(.4),
        ),
        prefixIcon: icon != null
            ? Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: HugeIcon(icon: icon, color: Colors.black26, size: 18),
              )
            : null,
        suffixIcon: isPasswordField
            ? IconButton(
                icon: Icon(
                  _isPasswordVisible ? Icons.visibility : Icons.visibility_off,
                  color: _isPasswordVisible ? Colors.black26 : Colors.black54,
                  size: 20,
                ),
                onPressed: () {
                  setState(() {
                    _isPasswordVisible = !_isPasswordVisible;
                  });
                },
              )
            : null,
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        errorStyle: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildUrlInput(LoginProvider provider) {
    return TextFormField(
      controller: provider.urlController,
      style: TextStyle(
        color: Colors.black,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
      onChanged: (val) {
        _urlDebounce?.cancel();
        provider.clearSettledDatabase();
        final trimmed = val.trim();
        if (trimmed.isEmpty) {
          provider.fetchDatabaseList();
        } else {
          _urlDebounce = Timer(
            const Duration(milliseconds: 700),
            () {
              if (!mounted) return;
              if (provider.isValidUrl(trimmed)) {
                provider.fetchDatabaseList();
              }
            },
          );
        }
      },
      decoration: InputDecoration(
        hintText: " Enter Server Address",
        hintStyle: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: Colors.black.withOpacity(.4),
        ),
        prefixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 12),
            const HugeIcon(
              icon: HugeIcons.strokeRoundedServerStack01,
              size: 20,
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
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.black,
                          ),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    _urlDebounce?.cancel();
                    provider.setProtocol(value);
                    provider.clearSettledDatabase();
                    if (provider.isValidUrl(provider.urlController.text)) {
                      provider.fetchDatabaseList();
                    }
                  }
                },
                buttonStyleData: ButtonStyleData(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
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
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        errorStyle: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
        ),
      ),
      validator: (value) {
        if (!_shouldValidate) return null;
        if (value == null || value.isEmpty) {
          return 'Server URL is required';
        }
        return null;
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
          prefixIcon: const HugeIcon(
            icon: HugeIcons.strokeRoundedDatabase,
            color: Colors.black26,
            size: 20,
          ),
          errorStyle: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        hint: Text(
          provider.isLoadingDatabases ? 'Fetching databases...' : 'Select Database',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: Colors.black.withOpacity(.4),
          ),
        ),
        items: provider.dropdownItems
            .map((item) => DropdownMenuItem<String>(
                  value: item,
                  child: Text(
                    item,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      color: Colors.black,
                    ),
                    maxLines: 1,
                  ),
                ))
            .toList(),
        validator: (value) {
          if (!_shouldValidate) return null;
          if (value == null) {
            return 'Please select a database';
          }
          return null;
        },
        onChanged: (value) {
          provider.setDatabase(value);
        },
        buttonStyleData: const ButtonStyleData(
          padding: EdgeInsets.only(right: 8),
        ),
        menuItemStyleData: MoboDropdownMenu.itemStyle,
        iconStyleData: const IconStyleData(
          icon: HugeIcon(icon: HugeIcons.strokeRoundedArrowDown01, size: 18, color: Colors.black45),
          iconSize: 18,
        ),
        dropdownStyleData: DropdownStyleData(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
