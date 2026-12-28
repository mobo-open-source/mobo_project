import '../../../core/utils/color_constants.dart';
import 'package:odoo_rpc/odoo_rpc.dart' show OdooException;
import '../../../core/widgets/mobo_button.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_project/core/widgets/mobo_back_button.dart';
import 'package:image_picker/image_picker.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:provider/provider.dart';
import '../providers/profile_provider.dart';
import '../../../core/shared/widgets/snackbars/custom_snackbar.dart';
import '../../../core/shared/widgets/forms/custom_text_field.dart';
import '../../../core/shared/widgets/forms/custom_dropdown_field.dart';
import '../../../core/shared/widgets/dialogs/data_loss_warning_dialog.dart';
import '../../../core/shared/widgets/images/full_image_screen.dart';
import 'package:mobo_project/core/shared/widgets/shimmer_loading.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/services/haptics_service.dart';
import '../../../core/widgets/odoo_avatar_widget.dart';

/// Comprehensive screen for viewing and editing detailed user profile information.
class ProfileDetailScreen extends StatefulWidget {
  const ProfileDetailScreen({super.key});

  @override
  State<ProfileDetailScreen> createState() => _ProfileDetailScreenState();
}

/// State for [ProfileDetailScreen]; manages the edit-mode form controllers, photo selection, related company and saving.
class _ProfileDetailScreenState extends State<ProfileDetailScreen> {
  bool _isEditMode = false;
  bool _isSaving = false;
  bool _isShowingLoadingDialog = false;
  bool _saveSuccess = false;
  File? _pickedImageFile;
  String? _pickedImageBase64;
  final ImagePicker _picker = ImagePicker();

  // Listens to ProfileProvider so controllers refresh the instant the
  // provider publishes data for a new account (e.g. after Switch Account).
  // didChangeDependencies alone is not enough — Provider.notifyListeners
  // doesn't create an InheritedWidget dependency unless the widget calls
  // context.watch / Consumer.
  ProfileProvider? _profileProvider;
  VoidCallback? _profileListener;
  // Removed local connectivity tracking; we rely on ProfileProvider.hasInternet

  // Form key for validation
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  // Text controllers for editable fields
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _mobileController = TextEditingController();
  final TextEditingController _websiteController = TextEditingController();
  final TextEditingController _functionController = TextEditingController();

  // Related company state
  int? _relatedCompanyId;
  String? _relatedCompanyName;

  // Responsive scaler: baseline iPhone 12 width (390)
  double _rs(BuildContext context, double size) {
    final w = MediaQuery.of(context).size.width;
    final scale = (w / 390.0).clamp(0.85, 1.2);
    return size * scale;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _updateControllers();
      _loadRelatedCompany();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Update controllers whenever the provider data changes
    if (mounted) {
      _updateControllers();
    }

    // Re-subscribe to the current ProfileProvider. didChangeDependencies
    // fires when an InheritedWidget above us changes (e.g. the Provider
    // scope), so this also handles swap cases.
    final provider = context.read<ProfileProvider>();
    if (!identical(provider, _profileProvider)) {
      if (_profileProvider != null && _profileListener != null) {
        _profileProvider!.removeListener(_profileListener!);
      }
      _profileProvider = provider;
      _profileListener = () {
        if (!mounted) return;
        _updateControllers();
        _loadRelatedCompany();
      };
      _profileProvider!.addListener(_profileListener!);
    }
  }

  @override
  void dispose() {
    if (_profileProvider != null && _profileListener != null) {
      _profileProvider!.removeListener(_profileListener!);
    }
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _mobileController.dispose();
    _websiteController.dispose();
    _functionController.dispose();
    super.dispose();
  }

  // Connectivity is managed by ProfileProvider.hasInternet

  String _normalizeForEdit(dynamic value) {
    if (value == null) return '';
    if (value is bool) return value ? 'true' : '';
    final s = value.toString().trim();
    if (s.isEmpty) return '';
    if (s.toLowerCase() == 'false') return '';
    return s;
  }

  /// Synchronizes text controllers with the latest data from [ProfileProvider].
  void _updateControllers({bool force = false}) {
    // Never overwrite what the user is typing with a background refresh.
    if (_isEditMode && !force) return;
    final provider = context.read<ProfileProvider>();
    final userData = provider.userData;
    if (userData != null) {
      _nameController.text = _normalizeForEdit(userData['name']);
      _emailController.text = _normalizeForEdit(userData['email']);
      _phoneController.text = _normalizeForEdit(userData['phone']);
      _mobileController.text = _normalizeForEdit(userData['mobile']);
      _websiteController.text = _normalizeForEdit(userData['website']);
      _functionController.text = _normalizeForEdit(userData['function']);
    }
  }

  Future<void> _loadRelatedCompany() async {
    final provider = context.read<ProfileProvider>();
    final company = await provider.loadRelatedCompany();
    if (mounted && company != null) {
      setState(() {
        // Type-safe extraction to prevent crashes if Odoo returns boolean false
        final idValue = company['id'];
        _relatedCompanyId = idValue is int ? idValue : null;

        final nameValue = company['name'];
        _relatedCompanyName = nameValue is String ? nameValue : null;
      });
    }
  }

  void _cancelEdit() {
    setState(() {
      _isEditMode = false;
      _pickedImageFile = null;
      _pickedImageBase64 = null;
    });
    _updateControllers(force: true);
  }

  Future<void> _pickImageFromSource(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 600,
      );
      if (picked == null || !mounted) return;

      setState(() => _pickedImageFile = File(picked.path));
      final bytes = await picked.readAsBytes();
      if (!mounted) return;

      setState(() => _pickedImageBase64 = base64Encode(bytes));
    } catch (e) {
      if (mounted) {
        CustomSnackbar.showError(context, 'Failed to update image: $e');
      }
    }
  }

  void _showImageSourceActionSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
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

  /// Submits all modified profile fields to the [ProfileProvider] for persistence.
  Future<void> _saveAllChanges() async {
    if (!_formKey.currentState!.validate()) {
      CustomSnackbar.showError(
        context,
        'Please fix the validation errors before saving',
      );
      return;
    }

    setState(() => _isSaving = true);
    _showLoadingDialog(context, 'Saving Changes');

    bool isSuccess = false;
    String? saveError;

    try {
      final provider = context.read<ProfileProvider>();
      final userData = provider.userData!;

      final userUpdates = <String, dynamic>{};
      final partnerUpdates = <String, dynamic>{};

      if (_nameController.text.trim() != _normalizeForEdit(userData['name'])) {
        userUpdates['name'] = _nameController.text.trim();
      }
      if (_emailController.text.trim() !=
          _normalizeForEdit(userData['email'])) {
        userUpdates['email'] = _emailController.text.trim();
      }
      if (_phoneController.text.trim() !=
          _normalizeForEdit(userData['phone'])) {
        partnerUpdates['phone'] = _phoneController.text.trim();
      }
      if (_mobileController.text.trim() !=
          _normalizeForEdit(userData['mobile'])) {
        // Correct mapping: Work Mobile -> res.partner.mobile
        partnerUpdates['mobile'] = _mobileController.text.trim();
      }
      if (_websiteController.text.trim() !=
          _normalizeForEdit(userData['website'])) {
        partnerUpdates['website'] = _websiteController.text.trim();
      }
      if (_functionController.text.trim() !=
          _normalizeForEdit(userData['function'])) {
        partnerUpdates['function'] = _functionController.text.trim();
      }

      if (_pickedImageBase64 != null) {
        await provider.updateProfileImage(_pickedImageBase64!);
      }
      if (userUpdates.isNotEmpty) {
        await provider.updateProfileFields(userUpdates);
      }
      if (partnerUpdates.isNotEmpty) {
        await provider.updatePartnerFields(partnerUpdates);
      }

      isSuccess = true;
      _saveSuccess = true;
      _pickedImageFile = null;
      _pickedImageBase64 = null;
      setState(() => _isEditMode = false);
      _updateControllers(force: true);
    } catch (e) {
      isSuccess = false;
      saveError = e is OdooException
          ? (e.message.toString().split('\n').first)
          : null;
    } finally {
      if (!mounted) return;

      // FIRST close loading dialog
      if (_isShowingLoadingDialog) {
        _isShowingLoadingDialog = false;
        Navigator.of(context).pop();
      }

      // THEN show snackbar
      if (isSuccess) {
        if (HapticsService.isSupported) {
          await HapticsService.success();
        }
        CustomSnackbar.showSuccess(context, 'Profile updated successfully');
      } else {
        if (HapticsService.isSupported) {
          await HapticsService.error();
        }
        CustomSnackbar.showError(
          context,
          saveError == null
              ? 'Failed to save changes'
              : 'Failed to save changes: $saveError',
        );
      }

      setState(() => _isSaving = false);
    }
  }

  Future<void> _handleBack() async {
    if (_isEditMode && _hasUnsavedChanges()) {
      final shouldPop = await _showUnsavedChangesDialog();
      if (shouldPop && mounted) {
        Navigator.of(context).pop(_saveSuccess);
      }
      return;
    }
    if (mounted) {
      Navigator.of(context).pop(_saveSuccess);
    }
  }

  bool _hasUnsavedChanges() {
    final provider = context.read<ProfileProvider>();
    final userData = provider.userData;
    if (userData == null) return false;

    return _pickedImageBase64 != null ||
        _nameController.text.trim() != _normalizeForEdit(userData['name']) ||
        _emailController.text.trim() != _normalizeForEdit(userData['email']) ||
        _phoneController.text.trim() != _normalizeForEdit(userData['phone']) ||
        _mobileController.text.trim() !=
            _normalizeForEdit(userData['mobile']) ||
        _websiteController.text.trim() !=
            _normalizeForEdit(userData['website']) ||
        _functionController.text.trim() !=
            _normalizeForEdit(userData['function']);
  }

  /// Save is offered only once something differs from the loaded profile and
  /// the name/email/website pass validation.
  bool _canSave() {
    if (!_hasUnsavedChanges()) return false;
    if (_nameController.text.trim().isEmpty) return false;
    final email = _emailController.text.trim();
    if (email.isNotEmpty &&
        !RegExp(r'^[\w.+\-]+@([\w\-]+\.)+[\w\-]{2,}$').hasMatch(email)) {
      return false;
    }
    final site = _websiteController.text.trim();
    if (site.isNotEmpty &&
        !RegExp(
          r'^(https?:\/\/)?(www\.)?[a-zA-Z0-9-]+(\.[a-zA-Z]{2,})+(\/.*)?$',
        ).hasMatch(site)) {
      return false;
    }
    return true;
  }

  Future<bool> _showUnsavedChangesDialog() async {
    final result = await DataLossWarningDialog.show(
      context: context,
      title: 'Discard Changes?',
      message:
          'You have unsaved changes that will be lost if you leave this page. Are you sure you want to discard these changes?',
      confirmText: 'Discard',
      cancelText: 'Keep Editing',
    );
    return result ?? false;
  }

  void _showLoadingDialog(BuildContext context, String message) {
    if (_isShowingLoadingDialog || !mounted) return;
    _isShowingLoadingDialog = true;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: isDark ? const Color(0xFF212121) : Colors.white,
        elevation: 8,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : ColorConstants.primaryRed.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: LoadingAnimationWidget.fourRotatingDots(
                  color: isDark ? Colors.white : ColorConstants.primaryRed,
                  size: 30,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                message,
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : Colors.grey[900],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Please wait while we process your request',
                style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showEditAddressDialog() {
    final provider = context.read<ProfileProvider>();
    final userData = provider.userData;
    if (userData == null) return;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final theme = Theme.of(context);

    final streetController = TextEditingController(
      text: _normalizeForEdit(userData['street']),
    );
    final street2Controller = TextEditingController(
      text: _normalizeForEdit(userData['street2']),
    );
    final cityController = TextEditingController(
      text: _normalizeForEdit(userData['city']),
    );
    final zipController = TextEditingController(
      text: _normalizeForEdit(userData['zip']),
    );

    int? selectedCountryId =
        userData['country_id'] is List &&
            userData['country_id'].isNotEmpty &&
            userData['country_id'][0] != null
        ? userData['country_id'][0] as int
        : null;
    int? selectedStateId =
        userData['state_id'] is List &&
            userData['state_id'].isNotEmpty &&
            userData['state_id'][0] != null
        ? userData['state_id'][0] as int
        : null;

    bool statesRequested = false;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          if (!statesRequested &&
              selectedCountryId != null &&
              provider.states.isEmpty &&
              !provider.isLoadingStates) {
            statesRequested = true;
            final countryId = selectedCountryId!;
            // Never notify listeners while building.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              provider.loadStates(countryId);
            });
          }

          return AlertDialog(
            backgroundColor: isDark ? Colors.grey[850] : Colors.white,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(
              'Edit Address',
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black87,
                fontWeight: FontWeight.w600,
              ),
            ),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 400,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CustomTextField(
                      controller: streetController,
                      labelText: 'Street Address',
                      hintText: 'Enter street address',
                      isDark: isDark,
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'This field is required'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    CustomTextField(
                      controller: street2Controller,
                      labelText: 'Street Address 2',
                      hintText: 'Apartment, suite, etc. (optional)',
                      isDark: isDark,
                    ),
                    const SizedBox(height: 16),
                    CustomTextField(
                      controller: cityController,
                      labelText: 'City',
                      hintText: 'Enter city',
                      isDark: isDark,
                    ),
                    const SizedBox(height: 16),
                    CustomTextField(
                      controller: zipController,
                      labelText: 'ZIP Code',
                      hintText: 'Enter ZIP code',
                      isDark: isDark,
                      keyboardType: TextInputType.number,
                    ),
                    const SizedBox(height: 16),
                    _buildCountryDropdown(
                      selectedCountryId: selectedCountryId,
                      countries: provider.countries,
                      isLoading: provider.isLoadingCountries,
                      isDark: isDark,
                      theme: theme,
                      onChanged: (countryId) {
                        setDialogState(() {
                          selectedCountryId = countryId;
                          selectedStateId = null;
                        });
                        if (countryId != null) {
                          provider.loadStates(countryId);
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    _buildStateDropdown(
                      selectedStateId: selectedStateId,
                      states: provider.states,
                      isLoading: provider.isLoadingStates,
                      isDark: isDark,
                      theme: theme,
                      enabled: selectedCountryId != null,
                      onChanged: (stateId) {
                        setDialogState(() => selectedStateId = stateId);
                      },
                    ),
                  ],
                ),
              ),
            ),
            actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            actions: [
              Row(
                children: [
                  Expanded(
                    child: MoboButton.secondary(
                      label: 'Cancel',
                      onPressed: () {
                        Navigator.pop(context);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: MoboButton.primary(
                      label: 'Save',
                      onPressed: () async {
                        if (streetController.text.trim().isEmpty) {
                          CustomSnackbar.showError(
                            context,
                            'Street address is required',
                          );
                          return;
                        }
                        final addressData = {
                          'street': streetController.text.trim(),
                          'street2': street2Controller.text.trim().isEmpty
                              ? false
                              : street2Controller.text.trim(),
                          'city': cityController.text.trim().isEmpty
                              ? false
                              : cityController.text.trim(),
                          'zip': zipController.text.trim().isEmpty
                              ? false
                              : zipController.text.trim(),
                          'country_id': selectedCountryId ?? false,
                          'state_id': selectedStateId ?? false,
                        };

                        final navigator = Navigator.of(context);
                        navigator.pop();


                        _showLoadingDialog(context, 'Updating Address');
                        try {
                          await provider.updateAddressFields(addressData);
                          if (mounted) {
                            _isShowingLoadingDialog = false;
                            navigator.pop();
                            CustomSnackbar.showSuccess(
                              context,
                              'Address updated successfully',
                            );
                          }
                        } catch (e) {
                          if (mounted) {
                            _isShowingLoadingDialog = false;
                            navigator.pop();
                            CustomSnackbar.showError(
                              context,
                              'Failed to update address: $e',
                            );
                          }
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    ).whenComplete(() {
      // The route's future completes while the dialog is still animating out
      // and rebuilding, so dispose only once it is fully gone.
      Future.delayed(const Duration(milliseconds: 600), () {
        streetController.dispose();
        street2Controller.dispose();
        cityController.dispose();
        zipController.dispose();
      });
    });
  }

  Widget _buildCountryDropdown({
    required int? selectedCountryId,
    required List<Map<String, dynamic>> countries,
    required bool isLoading,
    required bool isDark,
    required ThemeData theme,
    required Function(int?) onChanged,
  }) {
    final validCountryIds = countries.map((c) => c['id']).toSet();
    final safeSelectedCountryId =
        selectedCountryId != null && validCountryIds.contains(selectedCountryId)
        ? selectedCountryId
        : null;

    final stringItems = isLoading
        ? [
            const DropdownMenuItem<String>(
              value: null,
              child: Text('Loading...'),
            ),
          ]
        : [
            const DropdownMenuItem<String>(
              value: null,
              child: Text(
                'Select Country',
                style: TextStyle(fontStyle: FontStyle.italic),
              ),
            ),
            ...countries.map(
              (country) => DropdownMenuItem<String>(
                value: country['id'].toString(),
                child: Text(
                  country['name'],
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
            ),
          ];

    return CustomDropdownField(
      value: safeSelectedCountryId?.toString(),
      labelText: 'Country',
      hintText: 'Select Country',
      isDark: isDark,
      items: stringItems,
      onChanged: isLoading
          ? null
          : (value) => onChanged(value != null ? int.tryParse(value) : null),
      validator: (value) => value == null ? 'Please select a country' : null,
    );
  }

  Widget _buildStateDropdown({
    required int? selectedStateId,
    required List<Map<String, dynamic>> states,
    required bool isLoading,
    required bool isDark,
    required ThemeData theme,
    required bool enabled,
    required Function(int?) onChanged,
  }) {
    final validStateIds = states.map((s) => s['id']).toSet();
    final safeSelectedStateId =
        selectedStateId != null && validStateIds.contains(selectedStateId)
        ? selectedStateId
        : null;

    final stringItems = !enabled
        ? [
            const DropdownMenuItem<String>(
              value: null,
              child: Text(
                'Select country first',
                style: TextStyle(fontStyle: FontStyle.italic),
              ),
            ),
          ]
        : isLoading
        ? [
            const DropdownMenuItem<String>(
              value: null,
              child: Text('Loading...'),
            ),
          ]
        : [
            const DropdownMenuItem<String>(
              value: null,
              child: Text(
                'Select State/Province',
                style: TextStyle(fontStyle: FontStyle.italic),
              ),
            ),
            ...states.map(
              (state) => DropdownMenuItem<String>(
                value: state['id'].toString(),
                child: Text(
                  state['name'],
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
            ),
          ];

    return CustomDropdownField(
      value: safeSelectedStateId?.toString(),
      labelText: 'State/Province',
      hintText: enabled
          ? (isLoading ? 'Loading...' : 'Select State/Province')
          : 'Select country first',
      isDark: isDark,
      items: stringItems,
      onChanged: (!enabled || isLoading)
          ? null
          : (value) => onChanged(value != null ? int.tryParse(value) : null),
    );
  }

  Future<void> _showRelatedCompanyPicker() async {
    final provider = context.read<ProfileProvider>();
    final userData = provider.userData;
    if (userData == null) return;

    final partnerId = userData['partner_id'];
    if (partnerId == null || partnerId is! List || partnerId.isEmpty) {
      CustomSnackbar.showError(
        context,
        'Partner record not found for this user',
      );
      return;
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final TextEditingController searchCtrl = TextEditingController();
    List<Map<String, dynamic>> companies = [];
    bool loading = true;

    Future<void> loadCompanies([String q = '']) async {
      try {
        final domain = [
          ['is_company', '=', true],
        ];
        if (q.trim().isNotEmpty) {
          domain.add(['name', 'ilike', q.trim()]);
        }
        final res = await OdooSessionManager.callKwWithCompany({
          'model': 'res.partner',
          'method': 'search_read',
          'args': [domain],
          'kwargs': {
            'fields': ['id', 'name'],
            'limit': 20,
            'order': 'name asc',
          },
        });
        companies = (res as List).cast<Map<String, dynamic>>();
      } catch (e) {
        companies = [];
      } finally {
        loading = false;
      }
    }

    await loadCompanies();
    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDlg) {
            return AlertDialog(
              backgroundColor: isDark ? Colors.grey[850] : Colors.white,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              title: Text(
                'Select Related Company',
                style: TextStyle(color: isDark ? Colors.white : Colors.black87),
              ),
              content: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: searchCtrl,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Search companies...',
                        isDense: true,
                      ),
                      onChanged: (val) async {
                        setDlg(() => loading = true);
                        await loadCompanies(val);
                        if (ctx.mounted) setDlg(() {});
                      },
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 320,
                      width: double.infinity,
                      child: loading
                          ? Center(
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  theme.primaryColor,
                                ),
                              ),
                            )
                          : companies.isEmpty
                          ? Center(
                              child: Text(
                                'No companies found',
                                style: TextStyle(
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600],
                                ),
                              ),
                            )
                          : ListView.separated(
                              itemCount: companies.length,
                              separatorBuilder: (_, __) => Divider(
                                height: .01,
                                thickness: .01,
                                color: isDark
                                    ? Colors.grey[800]
                                    : Colors.grey[200],
                              ),
                              itemBuilder: (ctx, i) {
                                final c = companies[i];
                                final selected = c['id'] == _relatedCompanyId;
                                return ListTile(
                                  dense: true,
                                  title: Text(c['name'] ?? ''),
                                  trailing: selected
                                      ? Icon(
                                          Icons.check,
                                          color: theme.primaryColor,
                                          size: 18,
                                        )
                                      : null,
                                  onTap: () async {
                                    Navigator.of(ctx).pop(c);
                                  },
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
              actions: [
                MoboButton.secondary(
                  label: 'Cancel',
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            );
          },
        );
      },
    ).then((selected) async {
      if (selected is Map<String, dynamic>) {
        try {
          _showLoadingDialog(context, 'Updating Related Company');
          await provider.updateRelatedCompany(selected['id'] as int?);
          if (!mounted) return;
          _isShowingLoadingDialog = false;
          Navigator.of(context).pop();
          setState(() {
            _relatedCompanyId = selected['id'] as int?;
            _relatedCompanyName = selected['name']?.toString();
          });
          CustomSnackbar.showSuccess(context, 'Related Company updated');
        } catch (e) {
          if (mounted) {
            _isShowingLoadingDialog = false;
            Navigator.of(context).pop();
            CustomSnackbar.showError(
              context,
              'Failed to update related company: $e',
            );
          }
        }
      }
    });
  }

  Widget _buildCustomTextField(
    BuildContext context,
    String labelText,
    String? value,
    List<List<dynamic>> icon, {
    VoidCallback? onEdit,
    bool disabled = false,
    TextEditingController? controller,
    TextInputType? keyboardType,
    bool showNonEditableMessage = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final displayValue =
        (value == null ||
            value.trim().isEmpty ||
            value.trim().toLowerCase() == 'false')
        ? 'Not set'
        : value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          labelText,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: isDark ? Colors.grey[400] : const Color(0xFF8A94A6),
          ),
        ),
        const SizedBox(height: 8),
        _isEditMode && controller != null && !disabled
            ? _buildEditableField(
                context,
                controller,
                keyboardType,
                labelText,
                isDark,
              )
            : _buildDisplayField(
                context,
                displayValue,
                icon,
                isDark,
                onEdit: onEdit,
                labelText: labelText,
                showNonEditableMessage: showNonEditableMessage,
              ),
      ],
    );
  }

  Widget _buildDisplayField(
    BuildContext context,
    String displayValue,
    icon,
    bool isDark, {
    VoidCallback? onEdit,
    String? labelText,
    bool showNonEditableMessage = false,
  }) {
    return GestureDetector(
      onTap:
          onEdit ??
          (showNonEditableMessage && labelText != null
              ? () {
                  if (mounted) {
                    CustomSnackbar.showInfo(
                      context,
                      '$labelText cannot be modified from this screen',
                    );
                  }
                }
              : null),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: isDark ? const Color(0xFF2A2A2A) : const Color(0xFFF6F8FA),
          border: Border.all(color: Colors.transparent, width: 1),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              HugeIcon(
                icon: icon,
                color: isDark ? Colors.white70 : const Color(0xFF1F2937),
                size: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  displayValue,
                  style: TextStyle(
                    color: displayValue == 'Not set'
                        ? Colors.grey[500]
                        : (isDark ? Colors.white70 : const Color(0xFF1F2937)),
                    fontStyle: displayValue == 'Not set'
                        ? FontStyle.italic
                        : FontStyle.normal,
                    fontWeight: displayValue == 'Not set'
                        ? FontWeight.normal
                        : FontWeight.w600,
                    fontSize: 14,
                    height: 1.2,
                    letterSpacing: 0.0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEditableField(
    BuildContext context,
    TextEditingController controller,
    TextInputType? keyboardType,
    String labelText,
    bool isDark,
  ) {
    return Focus(
      child: Builder(
        builder: (context) {
          final hasFocus = Focus.of(context).hasFocus;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: isDark
                      ? const Color(0xFF2A2A2A)
                      : const Color(0xFFF6F8FA),
                  border: Border.all(
                    color: hasFocus
                        ? Theme.of(context).primaryColor
                        : Colors.transparent,
                    width: 1,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      HugeIcon(
                        icon: _getIconForField(labelText),
                        color: isDark
                            ? Colors.white70
                            : const Color(0xFF1F2937),
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: controller,
                          keyboardType: keyboardType,
                          validator: _getValidatorForField(labelText),
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          style: TextStyle(
                            color: isDark
                                ? Colors.white70
                                : const Color(0xFF1F2937),
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            height: 1.2,
                            letterSpacing: 0.0,
                          ),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            hintText: controller.text.isEmpty
                                ? 'Enter $labelText'
                                : null,
                            hintStyle: TextStyle(
                              color: isDark
                                  ? Colors.grey[500]
                                  : Colors.grey[500],
                              fontStyle: FontStyle.italic,
                              fontSize: 14,
                              height: 1.2,
                              letterSpacing: 0.0,
                            ),
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                            errorStyle: const TextStyle(height: 0, fontSize: 0),
                          ),
                          cursorColor: isDark ? Colors.white70 : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_getValidatorForField(labelText) != null)
                _buildErrorMessage(controller, labelText, isDark),
            ],
          );
        },
      ),
    );
  }

  List<List<dynamic>> _getIconForField(String labelText) {
    switch (labelText.toLowerCase()) {
      case 'full name':
        return HugeIcons.strokeRoundedUserAccount;
      case 'email':
        return HugeIcons.strokeRoundedMail01;
      case 'phone':
        return HugeIcons.strokeRoundedCall02;
      case 'mobile':
        return HugeIcons.strokeRoundedSmartPhone01;
      case 'website':
        return HugeIcons.strokeRoundedWebDesign02;
      case 'job title':
        return HugeIcons.strokeRoundedWorkHistory;
      default:
        return HugeIcons.strokeRoundedUserAccount;
    }
  }

  String? Function(String?)? _getValidatorForField(String labelText) {
    switch (labelText.toLowerCase()) {
      case 'email':
        return (value) {
          if (value == null || value.trim().isEmpty) return null;
          final emailRegex = RegExp(r'^[\w.+\-]+@([\w\-]+\.)+[\w\-]{2,}$');
          if (!emailRegex.hasMatch(value.trim())) {
            return 'Please enter a valid email address';
          }
          return null;
        };
      case 'website':
        return (value) {
          if (value == null || value.trim().isEmpty) return null;
          final urlRegex = RegExp(
            r'^(https?:\/\/)?(www\.)?[a-zA-Z0-9-]+(\.[a-zA-Z]{2,})+(\/.*)?$',
          );
          if (!urlRegex.hasMatch(value.trim())) {
            return 'Please enter a valid website URL';
          }
          return null;
        };
      default:
        return null;
    }
  }

  Widget _buildErrorMessage(
    TextEditingController controller,
    String labelText,
    bool isDark,
  ) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, child) {
        final validator = _getValidatorForField(labelText);
        final errorMessage = validator?.call(value.text);
        if (errorMessage == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 4, left: 4),
          child: Text(
            errorMessage,
            style: TextStyle(
              color: Colors.red[400],
              fontSize: 12,
              fontWeight: FontWeight.w400,
            ),
          ),
        );
      },
    );
  }

  Widget _buildProfileImageSection(
    BuildContext context,
    bool isDark,
    bool isEditingDisabled,
    Uint8List? userAvatar,
  ) {
    const double avatarSize = 100.0;

    Widget photoWidget;
    if (_pickedImageFile != null) {
      photoWidget = ClipOval(
        child: Image.file(
          _pickedImageFile!,
          width: avatarSize,
          height: avatarSize,
          fit: BoxFit.cover,
        ),
      );
    } else if (userAvatar != null) {
      photoWidget = OdooAvatarWidget(
        imageBytes: userAvatar,
        radius: avatarSize / 2,
      );
    } else {
      photoWidget = Container(
        width: avatarSize,
        height: avatarSize,
        decoration: BoxDecoration(
          color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
          shape: BoxShape.circle,
        ),
        child: HugeIcon(
          icon: HugeIcons.strokeRoundedUserCircle,
          size: 48,
          color: isDark ? Colors.grey[500] : Colors.grey[400],
        ),
      );
    }

    return Center(
      child: GestureDetector(
        onTap: (!_isEditMode && userAvatar != null)
            ? () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => FullImageScreen(
                      title: 'Profile Photo',
                      imageBytes: userAvatar,
                    ),
                  ),
                );
              }
            : null,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomRight,
          children: [
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDark ? Colors.grey[900] : Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 16,
                    spreadRadius: 2,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              padding: const EdgeInsets.all(4.0),
              child: photoWidget,
            ),
            if (_isEditMode && !isEditingDisabled)
              Positioned(
                bottom: -2,
                right: -2,
                child: GestureDetector(
                  onTap: _showImageSourceActionSheet,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Theme.of(context).primaryColor,
                          Theme.of(
                            context,
                          ).primaryColor.withValues(alpha: 0.75),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark ? Colors.grey[900]! : Colors.white,
                        width: 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.2),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const HugeIcon(
                      icon: HugeIcons.strokeRoundedCamera02,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Allow editing while offline; provider will queue updates for sync
    final bool isEditingDisabled = false;

    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) async {
        if (!didPop) {
          await _handleBack();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          centerTitle: false,
          title: Text(
            'Profile Details',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black,
              fontSize: _rs(context, 18),
            ),
          ),
          leading: MoboBackButton(
            onPressed: () async {
              await _handleBack();
            },
          ),
          titleSpacing: 4,
          actions: [
            // Pending sync action (visible when there are queued updates)
            Consumer<ProfileProvider>(
              builder: (context, provider, _) {
                if (!provider.hasPendingUpdates) return const SizedBox.shrink();
                final enabled = provider.hasInternet;
                return TextButton(
                  onPressed: enabled
                      ? () async {
                          await provider.processPendingUpdates();
                          if (mounted) {
                            CustomSnackbar.showSuccess(
                              context,
                              'Synced pending changes',
                            );
                          }
                        }
                      : null,
                  child: Text(
                    'Sync',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.2,
                      color: enabled
                          ? (isDark
                                ? Colors.white
                                : Theme.of(context).primaryColor)
                          : (isDark ? Colors.white24 : Colors.black26),
                    ),
                  ),
                );
              },
            ),
            if (_isEditMode)
              Padding(
                padding: const EdgeInsets.only(right: 8.0),
                child: TextButton(
                  onPressed: _isSaving ? null : _cancelEdit,
                  child: Text(
                    'Cancel',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.2,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: ListenableBuilder(
                listenable: Listenable.merge([
                  _nameController,
                  _emailController,
                  _phoneController,
                  _mobileController,
                  _websiteController,
                  _functionController,
                ]),
                builder: (context, _) {
                  final enabled =
                      !isEditingDisabled &&
                      !_isSaving &&
                      (!_isEditMode || _canSave());
                  return TextButton(
                    onPressed: !enabled
                        ? null
                        : () {
                            if (_isEditMode) {
                              _saveAllChanges();
                            } else {
                              setState(() => _isEditMode = true);
                            }
                          },
                    child: Text(
                      _isEditMode ? 'Save' : 'Edit',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.2,
                        color: enabled
                            ? Theme.of(context).primaryColor
                            : (isDark ? Colors.grey[600] : Colors.grey[400]),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          backgroundColor: isDark ? Colors.grey[900]! : Colors.white,
        ),
        backgroundColor: isDark ? Colors.grey[900]! : Colors.white,
        body: Consumer<ProfileProvider>(
          builder: (context, provider, child) {
            // Prefer cached data; avoid shimmer when offline
            if (provider.userData == null) {
              if (!provider.hasInternet) {
                // Offline: no shimmer, show friendly offline placeholder
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24.0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.wifi_off_rounded,
                          size: 40,
                          color: Colors.grey,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'You are offline. Profile will appear when data is available.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: _rs(context, 13)),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () =>
                              provider.fetchUserProfile(forceRefresh: true),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                );
              }
              if (provider.isLoading) {
                final isDark = Theme.of(context).brightness == Brightness.dark;
                return ShimmerLoading(
                  isDark: isDark,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(child: ShimmerLoading.circle(size: 100)),
                        const SizedBox(height: 12),
                        Center(
                          child: ShimmerLoading.box(width: 140, height: 18),
                        ),
                        const SizedBox(height: 32),
                        ShimmerLoading.box(width: 180, height: 20),
                        const SizedBox(height: 20),
                        ...List.generate(
                          9,
                          (_) => Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ShimmerLoading.box(width: 100, height: 13),
                              const SizedBox(height: 8),
                              ShimmerLoading.box(height: 50, radius: 12),
                              const SizedBox(height: 16),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }
              return const Center(child: Text('No profile data available'));
            }

            final userData = provider.userData!;
            return RefreshIndicator(
              onRefresh: () => provider.fetchUserProfile(forceRefresh: true),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (!provider.hasInternet)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF2A2A2A)
                                : const Color(0xFFFFF3CD),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: isDark
                                  ? Colors.white12
                                  : const Color(0xFFFFEEBA),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.wifi_off_rounded,
                                size: 18,
                                color: isDark
                                    ? Colors.white70
                                    : const Color(0xFF856404),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'You are offline. Changes will be saved locally and auto-synced when you reconnect.',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: isDark
                                        ? Colors.white70
                                        : const Color(0xFF856404),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.all(20),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildProfileImageSection(
                              context,
                              isDark,
                              isEditingDisabled,
                              provider.userAvatar,
                            ),
                            const SizedBox(height: 12),
                            Center(
                              child: Text(
                                userData['name']?.toString() ?? '',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? Colors.white70
                                      : Colors.black87,
                                ),
                              ),
                            ),
                            const SizedBox(height: 32),
                            const Text(
                              'Personal Information',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 20),
                            _buildCustomTextField(
                              context,
                              'Full Name',
                              userData['name']?.toString(),
                              HugeIcons.strokeRoundedUserAccount,
                              disabled: isEditingDisabled,
                              controller: _nameController,
                            ),
                            const SizedBox(height: 16),
                            _buildCustomTextField(
                              context,
                              'Email',
                              (userData['email'] ?? userData['email'])
                                  ?.toString(),
                              HugeIcons.strokeRoundedMail01,
                              disabled: isEditingDisabled,
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              showNonEditableMessage: false,
                            ),
                            const SizedBox(height: 16),
                            _buildCustomTextField(
                              context,
                              'Phone',
                              userData['phone']?.toString(),
                              HugeIcons.strokeRoundedCall02,
                              disabled: isEditingDisabled,
                              controller: _phoneController,
                              keyboardType: TextInputType.phone,
                            ),
                            const SizedBox(height: 16),
                            _buildCustomTextField(
                              context,
                              'Mobile',
                              userData['mobile']?.toString(),
                              HugeIcons.strokeRoundedSmartPhone01,
                              disabled: isEditingDisabled,
                              controller: _mobileController,
                              keyboardType: TextInputType.phone,
                            ),
                            const SizedBox(height: 16),
                            _buildCustomTextField(
                              context,
                              'Website',
                              userData['website']?.toString(),
                              HugeIcons.strokeRoundedWebDesign02,
                              disabled: isEditingDisabled,
                              controller: _websiteController,
                              keyboardType: TextInputType.url,
                            ),
                            const SizedBox(height: 16),
                            _buildCustomTextField(
                              context,
                              'Job Title',
                              userData['function']?.toString(),
                              HugeIcons.strokeRoundedWorkHistory,
                              disabled: isEditingDisabled,
                              controller: _functionController,
                            ),
                            const SizedBox(height: 16),
                            _buildCustomTextField(
                              context,
                              'Company',
                              userData['company_id'] is List &&
                                      userData['company_id'].length > 1
                                  ? (userData['company_id'][1]?.toString() ??
                                        '')
                                  : '',
                              HugeIcons.strokeRoundedBuilding05,
                              disabled: isEditingDisabled,
                              showNonEditableMessage: true,
                            ),
                            const SizedBox(height: 16),
                            _buildCustomTextField(
                              context,
                              'Related Company',
                              (_relatedCompanyName ?? ''),
                              HugeIcons.strokeRoundedBuilding01,
                              disabled: isEditingDisabled,
                              onEdit: _isEditMode && !isEditingDisabled
                                  ? _showRelatedCompanyPicker
                                  : null,
                              showNonEditableMessage: false,
                            ),
                            const SizedBox(height: 20),
                            _buildCustomTextField(
                              context,
                              'Address',
                              provider.formatAddress(userData),
                              HugeIcons.strokeRoundedLocation05,
                              onEdit: _isEditMode && !isEditingDisabled
                                  ? _showEditAddressDialog
                                  : null,
                              disabled: isEditingDisabled,
                            ),
                            const SizedBox(height: 32),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
