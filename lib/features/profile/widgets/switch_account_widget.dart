import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_project/app/app_entry.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:provider/provider.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/services/session_service.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/services/biometric_context_service.dart';
import '../../../core/utils/provider_utils.dart';
import '../../login/pages/credentials_screen.dart';
import '../../account/screens/switch_account_screen.dart';
import '../../../core/routing/page_transition.dart';

/// Expandable "Switch Accounts" tile listing the other stored accounts, to switch to one or open the add-account flow.
class SwitchAccountWidget extends StatelessWidget {
  const SwitchAccountWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Consumer<SessionService>(
      builder: (context, sessionService, child) {
        final otherAccounts = sessionService.storedAccounts
            .where((account) => !_isCurrentAccount(account, sessionService))
            .toList();

        return Theme(
          data: Theme.of(context).copyWith(
            dividerColor: Colors.transparent,
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
          ),
          child: ExpansionTile(
            iconColor: isDark ? Colors.white : Colors.black87,
            collapsedIconColor: isDark ? Colors.white : Colors.black87,
            leading: HugeIcon(
              icon: HugeIcons.strokeRoundedUserSwitch,
              color: isDark ? Colors.grey[400]! : Colors.black87,
              size: 24,
            ),
            title: Text(
              'Switch Accounts',
              style: GoogleFonts.manrope(
                color: isDark ? Colors.white : Colors.black87,
                fontWeight: FontWeight.w500,
                fontSize: 16,
              ),
            ),
            subtitle: Text(
              "Add multiple accounts to switch quickly",
              style: GoogleFonts.manrope(
                color: isDark ? Colors.grey[400]! : Colors.grey[600]!,
                fontSize: 13,
                fontWeight: FontWeight.w400,
              ),
            ),
            children: [
              if (otherAccounts.isEmpty)
                _buildEmptyState(context)
              else
                ...otherAccounts.map(
                  (account) =>
                      _buildAccountTile(context, account, sessionService),
                ),
              _buildAddAccountTile(context),
            ],
          ),
        );
      },
    );
  }

  bool _isCurrentAccount(
    Map<String, dynamic> account,
    SessionService sessionService,
  ) {
    final currentSession = sessionService.currentSession;
    if (currentSession == null) return false;

    // Helper to normalize URLs for reliable comparison
    String normalizeUrl(String? url) {
      if (url == null) return '';
      String normalized = url.trim().toLowerCase();
      // Remove trailing slashes
      while (normalized.endsWith('/')) {
        normalized = normalized.substring(0, normalized.length - 1);
      }
      return normalized;
    }

    // Compare User IDs (ensure string comparison)
    final accountUserId = (account['userId'] ?? account['id'])?.toString();
    final currentUserId = currentSession.userId.toString();

    if (accountUserId != currentUserId) return false;

    // Compare Server URLs normalized
    final accountUrl = normalizeUrl(
      account['serverUrl']?.toString() ?? account['url']?.toString(),
    );
    final currentUrl = normalizeUrl(currentSession.serverUrl);

    if (accountUrl != currentUrl) return false;

    // Compare Database names
    final accountDb = account['database']?.toString().trim().toLowerCase();
    final currentDb = currentSession.database.trim().toLowerCase();

    return accountDb == currentDb;
  }

  Widget _buildEmptyState(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppTheme.primaryColor.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: const Center(
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedUserAdd01,
                color: AppTheme.primaryColor,
                size: 30,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'No Other Accounts',
            style: GoogleFonts.manrope(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Add multiple accounts to switch between them quickly',
            textAlign: TextAlign.center,
            style: GoogleFonts.manrope(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountTile(
    BuildContext context,
    Map<String, dynamic> account,
    SessionService sessionService,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: CircleAvatar(
        radius: 20,
        backgroundColor: isDark ? Colors.grey[800] : Colors.grey[200],
        child: _buildUserAvatarContent(account, isDark),
      ),
      title: Builder(
        builder: (_) {
          final name = account['userName'] ?? account['name'] ?? 'Unknown User';
          final url = account['serverUrl'] ?? account['url'] ?? '';
          final db = account['database'] ?? '';

          String suffix = "";

          final currentSession = sessionService.currentSession;
          final currentUrl = currentSession?.serverUrl;
          final currentDb = currentSession?.database;

          if (url != currentUrl) {
            suffix = " ($url)";
          } else if (db != currentDb) {
            suffix = " ($db)";
          }

          return Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: name,
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 16,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                if (suffix.isNotEmpty)
                  TextSpan(
                    text: suffix,
                    style: TextStyle(
                      fontWeight: FontWeight.w400,
                      fontSize: 13,
                      color: Colors.blue[700],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
      subtitle: Text(
        account['email'] ?? account['username'] ?? '',
        style: GoogleFonts.manrope(
          color: isDark ? Colors.grey[400]! : Colors.grey[600]!,
          fontSize: 13,
          fontWeight: FontWeight.w400,
        ),
      ),
      trailing: TextButton(
        onPressed: () async {
          await _switchAccount(context, account, sessionService);
        },
        child: const Text(
          'Switch',
          style: TextStyle(
            color: AppTheme.primaryColor,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
      ),
      onTap: () async {
        await _switchAccount(context, account, sessionService);
      },
    );
  }

  Widget _buildAddAccountTile(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: SizedBox(
        width: double.infinity,
        height: 48,
        child: ElevatedButton(
          onPressed: () {
            Navigator.push(
              context,
              dynamicRoute(context, const SwitchAccountScreen()),
            );
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryColor,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const HugeIcon(
                icon: HugeIcons.strokeRoundedUserAdd01,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                "Add Account",
                style: GoogleFonts.manrope(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUserAvatarContent(Map<String, dynamic> account, bool isDark) {
    final imageBase64 = account['imageBase64'] as String?;
    if (imageBase64 != null && imageBase64.isNotEmpty) {
      try {
        final bytes = Base64Decoder().convert(imageBase64);
        // Detect SVG by inspecting the first 200 bytes of decoded content
        bool isSvg = false;
        try {
          final preview = utf8.decode(bytes.take(200).toList(), allowMalformed: true);
          isSvg = preview.toLowerCase().contains('<svg');
        } catch (_) {
          isSvg = false;
        }

        return ClipOval(
          child: isSvg
              ? SvgPicture.memory(
                  bytes,
                  fit: BoxFit.cover,
                  width: 40,
                  height: 40,
                )
              : Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  width: 40,
                  height: 40,
                  errorBuilder: (_, __, ___) => _buildInitials(account, isDark),
                ),
        );
      } catch (_) {
        // Fall through to initials on any decode / render error
      }
    }

    return _buildInitials(account, isDark);
  }

  Widget _buildInitials(Map<String, dynamic> account, bool isDark) {
    final userName =
        account['userName'] as String? ?? account['name'] as String? ?? 'U';
    final initials = userName.isNotEmpty ? userName[0].toUpperCase() : 'U';

    return Text(
      initials,
      style: GoogleFonts.manrope(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: isDark ? Colors.grey[300] : Colors.grey[700],
      ),
    );
  }

  Future<void> _switchAccount(
    BuildContext context,
    Map<String, dynamic> account,
    SessionService sessionService,
  ) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Check if account needs re-authentication
    final needsReauth = account['needsReauth']?.toString() == 'true';
    final hasEmptyPassword = account['password']?.toString().isEmpty == true;
    if (needsReauth || hasEmptyPassword) {
      Navigator.push(
        context,
        dynamicRoute(
          context,
          CredentialsScreen(
            url: account['serverUrl'] ?? '',
            database: account['database'] ?? '',
            prefilledUsername: account['username'] ?? account['userName'],
          ),
        ),
      );
      return;
    }

    // Show loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: isDark ? Colors.grey[900] : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: Theme.of(context).primaryColor),
              const SizedBox(height: 16),
              Text(
                'Switching Account...',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    try {
      await _performDirectAccountSwitch(context, account, sessionService);
    } catch (e) {
      if (context.mounted) {
        Navigator.pop(context); // Close loading dialog

        // Handle re-authentication case
        if (_needsSignIn(e)) {
          Navigator.push(
            context,
            dynamicRoute(
              context,
              CredentialsScreen(
                url: account['serverUrl'] ?? '',
                database: account['database'] ?? '',
                prefilledUsername: account['username'] ?? account['userName'],
              ),
            ),
          );
        } else {
          _showErrorDialog(
            context,
            'Switch Failed',
            _parseAccountSwitchError(e.toString()),
          );
        }
      }
    }
  }

  /// Whether [e] means the account has to sign in again: Odoo refused its
  /// password, or none is saved. A server that failed to answer is neither.
  bool _needsSignIn(Object e) {
    if (e is OdooException) {
      final error = e.error;
      final data = error is Map ? error['data'] : null;
      return error == 'Authentication failed' ||
          (data is Map && '${data['name']}'.endsWith('AccessDenied'));
    }
    if (e is FormatException) return false;
    final message = e.toString().toLowerCase();
    return message.contains('authentication') ||
        message.contains('password') ||
        message.contains('credentials');
  }

  Future<void> _performDirectAccountSwitch(
    BuildContext context,
    Map<String, dynamic> account,
    SessionService sessionService,
  ) async {
    final biometricContext = BiometricContextService();
    biometricContext.startAccountOperation('account_switch');

    try {
      String? password;

      final username =
          account['username']?.toString() ?? account['userName']?.toString();

      // Try to retrieve password
      password = await sessionService.retrievePasswordWithMultiplePatterns(
        account,
      );

      if (password == null || password.isEmpty) {
        throw Exception('No password found for account');
      }

      final newSession = await OdooSessionManager.authenticate(
        serverUrl: account['serverUrl'],
        database: account['database'],
        username: username ?? '',
        password: password,
      );

      if (newSession != null) {
        // Wipe outgoing account's in-memory + on-disk caches BEFORE the
        // session swap so Consumers never see stale profile/company data.
        if (context.mounted) {
          await resetAllAppProviders(context);
        }

        await sessionService.updateSessionDirectly(newSession);

        // Kick off a refresh for the new session so the dashboard header,
        // configuration screen, and profile details have data to render
        // as soon as they mount.
        if (context.mounted) {
          unawaited(refreshAllAppProviders(context));
        }

        if (context.mounted) {
          Navigator.pop(context); // Close loading dialog

          Navigator.pushAndRemoveUntil(
            context,
            dynamicRoute(context, AppEntry()),
            (route) => false,
          );

          biometricContext.endAccountOperation('account_switch');
        }
      } else {
        throw Exception('Authentication failed');
      }
    } catch (e) {
      biometricContext.endAccountOperation('account_switch');

      rethrow;
    }
  }

  String _parseAccountSwitchError(String error) {
    final errorLower = error.toLowerCase();

    if (errorLower.contains('access denied') ||
        errorLower.contains('invalid login') ||
        errorLower.contains('authentication failed') ||
        errorLower.contains('wrong login/password') ||
        errorLower.contains('invalid username or password') ||
        errorLower.contains('login failed')) {
      return 'Authentication failed. This account may need re-authentication.';
    }

    if (errorLower.contains('database') && errorLower.contains('not found')) {
      return 'Database not found. Please check your server configuration.';
    }

    if (errorLower.contains('connection') ||
        errorLower.contains('network') ||
        errorLower.contains('timeout') ||
        errorLower.contains('unreachable')) {
      return 'Unable to connect to server. Please check your internet connection.';
    }

    if (errorLower.contains('500') ||
        errorLower.contains('internal server error')) {
      return 'Server error occurred. Please try again later.';
    }

    if (errorLower.contains('permission') || errorLower.contains('access')) {
      return 'Access denied. Please check your user permissions.';
    }

    return 'Failed to switch account. Please try again or re-add this account.';
  }

  void _showErrorDialog(BuildContext context, String title, String message) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: isDark ? Colors.grey[900] : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.error_outline_rounded,
                size: 24,
                color: Colors.red.shade400,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 18,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          message,
          style: const TextStyle(fontSize: 15, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
