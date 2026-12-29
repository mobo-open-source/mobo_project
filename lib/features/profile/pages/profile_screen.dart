import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_project/core/widgets/mobo_back_button.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobo_project/features/profile/pages/profile_detail_screen.dart';
import 'package:mobo_project/core/shared/widgets/shimmer_loading.dart';
import 'package:provider/provider.dart';
import '../../../core/shared/widgets/snackbars/custom_snackbar.dart';
import '../../../core/providers/logout_view_model.dart';
import '../providers/profile_provider.dart';
import '../../settings/pages/settings_screen.dart';

import '../../../core/shared/widgets/action_tile.dart';
import '../../../core/shared/widgets/connection_status_widget.dart';
import '../widgets/profile_header_card.dart';
import '../widgets/switch_account_widget.dart';

/// Main profile screen displaying user information, quick actions, and account management options.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

/// State for [ProfileScreen]; initializes [ProfileProvider] and handles profile photo selection.
class _ProfileScreenState extends State<ProfileScreen> {
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ProfileProvider>().initialize();
    });
  }

  /// Opens the image picker for the specified [source] and updates the profile image.
  Future<void> _pickImageFromSource(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 600,
      );
      if (picked == null || !mounted) return;

      final bytes = await picked.readAsBytes();
      if (!mounted) return;

      final base64Image = base64Encode(bytes);
      await context.read<ProfileProvider>().updateProfileImage(base64Image);

      if (mounted) {
        CustomSnackbar.show(
          context: context,
          title: 'Success',
          message: 'Profile image updated successfully',
          type: SnackbarType.success,
        );
      }
    } catch (e) {
      if (mounted) {
        CustomSnackbar.show(
          context: context,
          title: 'Error',
          message: 'Failed to update image: $e',
          type: SnackbarType.error,
        );
      }
    }
  }

  /// Displays a bottom sheet allowing the user to select an image source (camera or gallery).
  void _showImageSourceActionSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      backgroundColor: isDark ? Colors.grey[900] : Colors.white,
      builder: (context) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: isDark ? Colors.grey[700] : Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            InkWell(
              onTap: () {
                Navigator.pop(context);
                _pickImageFromSource(ImageSource.camera);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    HugeIcon(
                      icon: HugeIcons.strokeRoundedCamera02,
                      size: 24,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    const SizedBox(width: 16),
                    const Text('Take Photo', style: TextStyle(fontSize: 16)),
                  ],
                ),
              ),
            ),
            Divider(
              height: 1,
              thickness: 1,
              color: isDark ? Colors.grey[800] : Colors.grey[200],
            ),
            InkWell(
              onTap: () {
                Navigator.pop(context);
                _pickImageFromSource(ImageSource.gallery);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    HugeIcon(
                      icon: HugeIcons.strokeRoundedImageCrop,
                      size: 24,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    const SizedBox(width: 16),
                    const Text(
                      'Choose from Gallery',
                      style: TextStyle(fontSize: 16),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        forceMaterialTransparency: true,
        title: Text(
          'Configuration',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black,
          ),
        ),
        leading: const MoboBackButton(),
        titleSpacing: 4,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
      ),
      body: Consumer<ProfileProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading &&
              provider.hasInternet &&
              provider.userData == null) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            return ShimmerLoading(
              isDark: isDark,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 12),
                    // Profile header card placeholder
                    Container(
                      margin: const EdgeInsets.all(20),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 20,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          ShimmerLoading.circle(size: 68),
                          const SizedBox(width: 18),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ShimmerLoading.box(height: 18),
                                const SizedBox(height: 4),
                                ShimmerLoading.box(width: 160, height: 13),
                              ],
                            ),
                          ),
                          ShimmerLoading.box(width: 20, height: 20),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Menu card: ONE white card, three rows (icon | title +
                    // subtitle | arrow) separated by hairline dividers.
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 20),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        children: [
                          for (var r = 0; r < 3; r++) ...[
                            if (r > 0)
                              Container(
                                height: 1,
                                color: const Color(0xFFEEEEEE),
                              ),
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 22),
                              child: Row(
                                children: [
                                  ShimmerLoading.box(
                                    width: 26,
                                    height: 26,
                                    radius: 7,
                                  ),
                                  const SizedBox(width: 18),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        ShimmerLoading.box(
                                          width: const [90.0, 130.0, 80.0][r],
                                          height: 16,
                                        ),
                                        const SizedBox(height: 8),
                                        ShimmerLoading.box(
                                          width: const [190.0, 210.0, 150.0][r],
                                          height: 12,
                                        ),
                                      ],
                                    ),
                                  ),
                                  ShimmerLoading.box(
                                    width: 12,
                                    height: 16,
                                    radius: 4,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            );
          }

          if (provider.userData == null) {
            return ConnectionStatusWidget(
              serverUnreachable: true,
              onRetry: () => provider.fetchUserProfile(forceRefresh: true),
            );
          }

          return RefreshIndicator(
            onRefresh: () => provider.fetchUserProfile(forceRefresh: true),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 12),
                  ProfileHeaderCard(
                    name:
                        provider.userData!['name']?.toString() ??
                        'Unknown User',
                    email: provider.normalizeForEdit(
                      provider.userData!['email'],
                    ),
                    jobFunction: provider.normalizeForEdit(
                      provider.userData!['function'],
                    ),
                    avatar: provider.userAvatar,
                    onCameraPressed: _showImageSourceActionSheet,
                    showCameraButton: false,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const ProfileDetailScreen(),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  _buildQuickActionsSection(context),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildQuickActionsSection(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? Colors.grey[850]! : Colors.white;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              blurRadius: 16,
              spreadRadius: 2,
              offset: const Offset(0, 6),
              color: Colors.black.withValues(alpha: 0.06),
            ),
        ],
      ),
      // Transparent Material so the tiles' ink paints above the card's
      // decoration instead of being hidden by it.
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            ActionTile(
              title: 'Settings',
              subtitle: 'App preferences and sync options',
              icon: HugeIcons.strokeRoundedSettings01,
              onTap: () async {
                try {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const SettingsScreen(),
                    ),
                  );
                } catch (_) {}
              },
            ),
            Divider(
              height: 1,
              color: isDark ? Colors.grey[800] : Colors.grey[200],
            ),
            const SwitchAccountWidget(),
            Divider(
              height: 1,
              color: isDark ? Colors.grey[800] : Colors.grey[200],
            ),
            ActionTile(
              title: 'Logout',
              subtitle: 'Sign out from this device',
              icon: HugeIcons.strokeRoundedLogout01,
              destructive: true,
              trailing: const SizedBox.shrink(),
              onTap: () =>
                  context.read<LogoutViewModel>().confirmLogout(context),
            ),
          ],
        ),
      ),
    );
  }
}
