import 'package:odoo_rpc/odoo_rpc.dart' show OdooException;
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/utils/odoo_binary_util.dart';
import '../../login/services/odoo_server_database.dart';

/// Holds the signed-in user's profile (`res.users` / partner data and avatar), loads it from Odoo with a local
/// cache, and applies profile edits. Edits made while offline are queued and pushed when connectivity returns.
class ProfileProvider extends ChangeNotifier {
  bool _isLoading = true;
  Map<String, dynamic>? _userData;
  Uint8List? _userAvatar;
  bool _isProjectManager = false;
  String? _error;
  bool _hasInternet = true;
  List<Map<String, dynamic>> _countries = [];
  List<Map<String, dynamic>> _states = [];
  bool _isLoadingCountries = false;
  bool _isLoadingStates = false;

  StreamSubscription<bool>? _connectivitySub;

  static const String _cacheKeyUser = 'user_profile';
  static const String _cacheKeyPendingUserUpdates =
      'user_profile_pending_users';
  static const String _cacheKeyPendingPartnerUpdates =
      'user_profile_pending_partner';

  /// Whether the profile is being loaded.
  bool get isLoading => _isLoading;
  /// Raw profile record for the current user, or null before it loads.
  Map<String, dynamic>? get userData => _userData;
  /// Decoded avatar image bytes, or null when the user has no picture.
  Uint8List? get userAvatar => _userAvatar;

  // Base64 text the current [_userAvatar] bytes were decoded from.
  String? _avatarBase64;

  /// Sets [_userAvatar] from base64 (null/invalid = no avatar). When the
  /// picture is unchanged the existing Uint8List instance is KEPT: widgets
  /// (Image.memory / MemoryImage) key on the bytes' identity, so decoding a
  /// fresh-but-identical array on every profile refresh made the avatar blink
  /// as the image was reloaded.
  void _setAvatarFromBase64(String? base64) {
    if (base64 == null || base64.isEmpty) {
      _userAvatar = null;
      _avatarBase64 = null;
      return;
    }
    if (base64 == _avatarBase64 && _userAvatar != null) return;
    try {
      _userAvatar = base64Decode(base64);
      _avatarBase64 = base64;
    } catch (_) {
      _userAvatar = null;
      _avatarBase64 = null;
    }
  }
  /// Message for the last failed operation, or null.
  String? get error => _error;
  /// Last known connectivity state; edits are queued while false.
  bool get hasInternet => _hasInternet;
  /// Countries loaded by [loadCountries].
  List<Map<String, dynamic>> get countries => _countries;
  /// States of the country last loaded by [loadStates].
  List<Map<String, dynamic>> get states => _states;
  /// Whether [loadCountries] is running.
  bool get isLoadingCountries => _isLoadingCountries;
  /// Whether [loadStates] is running.
  bool get isLoadingStates => _isLoadingStates;

  String? _mobileFieldName;

  String? _usersMobileFieldCache;

  /// Odoo 19 has no `res.partner.mobile`; hr keeps Mobile on
  /// `res.users.mobile_phone` instead. Returns null when neither exists.
  Future<String?> _getUsersMobileField() async {
    if (_usersMobileFieldCache != null) {
      return _usersMobileFieldCache!.isEmpty ? null : _usersMobileFieldCache;
    }
    try {
      final res = await OdooSessionManager.callKwWithCompany({
        'model': 'res.users',
        'method': 'fields_get',
        'args': [
          ['mobile_phone', 'x_studio_mobile_phone'],
        ],
        'kwargs': {
          'attributes': ['type'],
        },
      });
      if (res is Map) {
        _usersMobileFieldCache = res.containsKey('mobile_phone')
            ? 'mobile_phone'
            : res.containsKey('x_studio_mobile_phone')
            ? 'x_studio_mobile_phone'
            : '';
        return _usersMobileFieldCache!.isEmpty ? null : _usersMobileFieldCache;
      }
    } catch (_) {}
    return null;
  }

  /// Detects which `res.partner` field holds the mobile number (`mobile_phone` or `mobile`). Returns an empty
  /// string when the server has neither; the result is cached for the session.
  Future<String> getMobileFieldName() async {
    if (_mobileFieldName != null) return _mobileFieldName!;

    try {
      final fieldsRes = await OdooSessionManager.callKwWithCompany({
        'model': 'res.partner',
        'method': 'fields_get',
        'args': [['mobile', 'mobile_phone']],
        'kwargs': {'attributes': ['string', 'type']},
      });

      if (fieldsRes is Map) {
        if (fieldsRes.containsKey('mobile_phone')) {
          _mobileFieldName = 'mobile_phone';
          return _mobileFieldName!;
        }
        if (fieldsRes.containsKey('mobile')) {
          _mobileFieldName = 'mobile';
          return _mobileFieldName!;
        }
        // fields_get answered but neither exists (res.partner has no mobile
        // field in Odoo 19+): '' means "don't read or write it".
        _mobileFieldName = '';
        return _mobileFieldName!;
      }
    } catch (_) {
    }

    _mobileFieldName = 'mobile_phone';
    return _mobileFieldName!;
  }

  /// Key under which the mobile number is exposed to the UI.
  String get displayMobileField => 'mobile';


  /// Converts an Odoo value to editable text: null, `false` and blank values become an empty string.
  String normalizeForEdit(dynamic value) {
    if (value == null) return '';
    if (value is bool) return value ? 'true' : '';
    final s = value.toString().trim();
    return (s.toLowerCase() == 'false' || s.isEmpty) ? '' : s;
  }

  // Pending offline updates (merged per model)
  Map<String, dynamic> _pendingUserUpdates = {};
  Map<String, dynamic> _pendingPartnerUpdates = {};

  // Normalize partner update keys to match server schema
  // e.g., map legacy/mobile_phone to standard 'mobile'
  Map<String, dynamic> _normalizePartnerUpdates(Map<String, dynamic> updates) {
    final out = <String, dynamic>{};
    updates.forEach((key, value) {
      String k = key;
      if (k == 'mobile_phone') k = 'mobile';
      out[k] = value;
    });
    return out;
  }

  String? _partnerMobileFieldNameCache;
  Future<String?> _getPartnerMobileFieldName() async {
    if (_partnerMobileFieldNameCache != null) {
      return _partnerMobileFieldNameCache!.isEmpty
          ? null
          : _partnerMobileFieldNameCache;
    }
    try {
      // Regular users usually can't access ir.model.fields.
      // We will try to read the fields of res.partner directly if possible,
      // or just trust a prioritized list.
      _partnerMobileFieldNameCache = 'mobile'; // Default to Odoo standard
      
      // Attempt to verify if 'mobile' exists, if not try 'mobile_phone'
      // This is a lightweight call.
      final res = await OdooSessionManager.callKwWithCompany({
        'model': 'res.partner',
        'method': 'fields_get',
        'args': [
          ['mobile', 'mobile_phone', 'x_studio_mobile_phone'],
        ],
        'kwargs': {
          'attributes': ['name'],
        },
      });

      if (res is Map) {
        if (res.containsKey('mobile')) {
          _partnerMobileFieldNameCache = 'mobile';
        } else if (res.containsKey('mobile_phone')) {
          _partnerMobileFieldNameCache = 'mobile_phone';
        } else if (res.containsKey('x_studio_mobile_phone')) {
          _partnerMobileFieldNameCache = 'x_studio_mobile_phone';
        } else {
          // Odoo 19+: res.partner has no mobile field at all.
          _partnerMobileFieldNameCache = '';
        }
      }
      final cached = _partnerMobileFieldNameCache;
      return (cached == null || cached.isEmpty) ? null : cached;
    } catch (_) {
      // On failure (e.g. access error), default to the Odoo standard 'mobile'
      _partnerMobileFieldNameCache = 'mobile';
      return _partnerMobileFieldNameCache;
    }
  }

  Future<Map<String, dynamic>> _preparePartnerUpdatesForServer(
    Map<String, dynamic> normalized,
  ) async {
    // Map our internal 'mobile' to whichever field server supports
    if (!normalized.containsKey('mobile')) return normalized;
    final fieldName = await _getPartnerMobileFieldName();

    // No mobile field on this server (Odoo 19+): writing it would make the
    // whole partner write fail, so drop it.
    if (fieldName == null) {
      return Map<String, dynamic>.from(normalized)..remove('mobile');
    }
    if (fieldName == 'mobile') return normalized;

    final copy = Map<String, dynamic>.from(normalized);
    final value = copy.remove('mobile');
    copy[fieldName] = value;
    return copy;
  }

  /// Writes [updates] to the user's `res.partner` record and refreshes the profile. The `mobile` key is mapped
  /// to the server's real mobile field. Offline or on a non-Odoo failure the changes are queued and applied locally;
  /// Odoo errors are rethrown.
  Future<void> updatePartnerFields(Map<String, dynamic> updates) async {
    try {
      if (_userData == null) return;

      final partnerId = _userData!['partner_id'];
      if (partnerId == null || partnerId is! List || partnerId.isEmpty) {
        throw Exception('Partner ID not found');
      }

      // Ensure keys are normalized before any processing
      final normalized = <String, dynamic>{};
      updates.forEach((key, value) {
        if (key == 'mobile') {
          normalized['mobile'] = value;
        } else {
          normalized[key] = value;
        }
      });

      final realMobileField = await getMobileFieldName();
      Map<String, dynamic>? usersMobileUpdate;
      if (normalized.containsKey('mobile')) {
        final value = normalized.remove('mobile');
        if (realMobileField.isNotEmpty) {
          normalized[realMobileField] = value;
        } else if (_hasInternet) {
          final f = await _getUsersMobileField();
          if (f != null) usersMobileUpdate = {f: value};
        }
      }
      if (usersMobileUpdate != null) {
        await updateProfileFields(usersMobileUpdate);
        if (normalized.isEmpty) return;
      }

      // Offline-first: if no internet, queue changes and apply locally
      if (!_hasInternet) {
        _mergeInto(_pendingPartnerUpdates, normalized);
        await _savePendingUpdates();
        await _applyLocalUserUpdates(normalized);
        return;
      }

      final serverValues = await _preparePartnerUpdatesForServer(normalized);
      await OdooSessionManager.callKwWithCompany({
        'model': 'res.partner',
        'method': 'write',
        'args': [
          [partnerId[0]],
          serverValues,
        ],
        'kwargs': {},
      });

      await fetchUserProfile(forceRefresh: true);
    } catch (e) {
      // The server answered and refused: report it, don't queue it as offline.
      if (e is OdooException) rethrow;
      // Queue on error and update local cache for smooth UX
      final normalized = _normalizePartnerUpdates(updates);
      _mergeInto(_pendingPartnerUpdates, normalized);
      await _savePendingUpdates();
      await _applyLocalUserUpdates(normalized);

    }
  }

  /// Initializes the provider by loading cached user data and starting connectivity listeners.
  Future<void> initialize() async {
    _startConnectivityListener();
    await loadCachedUser();
    await _loadPendingUpdates();
    await fetchUserProfile();
    await loadCountries();
  }

  void _startConnectivityListener() {
    // Seed from a quick async probe.
    ConnectivityService.instance.hasInternetAccess().then((hasNet) {
      _hasInternet = hasNet;
      notifyListeners();
    });

    _connectivitySub = ConnectivityService.instance.onInternetChanged.listen((
      isOnline,
    ) async {
      _hasInternet = isOnline;
      notifyListeners();
      if (isOnline) {
        await _processPendingUpdates();
      }
    });
  }

  /// Loads the cached profile, avatar and project-manager flag from local storage.
  Future<void> loadCachedUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isProjectManager = prefs.getBool('is_project_manager') ?? false;
      final cached = prefs.getString(_cacheKeyUser);
      if (cached != null && cached.isNotEmpty) {
        final data = jsonDecode(cached) as Map<String, dynamic>;
        _userData = data;
        // A no-image account resolves to null here, so it can't inherit the
        // previous account's photo; an unchanged photo keeps its bytes.
        _setAvatarFromBase64(OdooBinaryUtil.toBase64(data['image_1920']));
        _isLoading = false;
        notifyListeners();
      } else {
        _userData = null;
        _isLoading = false;
        notifyListeners();
      }
    } catch (e) {

    }
  }

  /// Returns true if the current user is a Project Administrator.
  ///
  /// Tries multiple strategies because different Odoo versions and ACL
  /// configurations expose different methods. Falls through silently on
  /// failure and returns false; the UI should treat "unknown" as
  /// non-manager so admin-only surfaces stay hidden by default.
  Future<bool> _probeProjectManager(int userId) async {
    // 1) Preferred: user_has_groups is @api.model and uses env.user.
    try {
      final res = await OdooSessionManager.safeCallKw({
        'model': 'res.users',
        'method': 'user_has_groups',
        'args': ['project.group_project_manager'],
        'kwargs': {},
      });
      if (res is bool) return res;
    } catch (_) {
      // fall through to next strategy
    }

    // 2) has_group on the user record (works on most versions but some
    // Odoo 16 builds return TypeError over RPC).
    if (userId > 0) {
      try {
        final res = await OdooSessionManager.safeCallKw({
          'model': 'res.users',
          'method': 'has_group',
          'args': [
            [userId],
            'project.group_project_manager',
          ],
          'kwargs': {},
        });
        if (res is bool) return res;
      } catch (_) {
        // fall through to next strategy
      }
    }

    // 3) Last-ditch: resolve the group id via res.groups by full_name.
    // Avoids ir.model.data, which portal / restricted users often can't read.
    if (userId > 0) {
      try {
        final groupRes = await OdooSessionManager.safeCallKw({
          'model': 'res.groups',
          'method': 'search_read',
          'args': [],
          'kwargs': {
            'domain': [
              ['full_name', 'in', [
                'Project / Administrator',
                'Project / Project Manager',
              ]],
            ],
            'fields': ['id'],
            'limit': 1,
          },
        });
        if (groupRes is List && groupRes.isNotEmpty) {
          final groupId = groupRes.first['res_id'] ?? groupRes.first['id'];
          // `groups_id` was renamed to `group_ids` (and `all_group_ids`
          // includes implied groups) in Odoo 19+, so try each in turn.
          for (final field in ['all_group_ids', 'group_ids', 'groups_id']) {
            try {
              final userRes = await OdooSessionManager.safeCallKw({
                'model': 'res.users',
                'method': 'read',
                'args': [
                  [userId],
                  [field],
                ],
                'kwargs': {},
              });
              if (userRes is List && userRes.isNotEmpty) {
                final groupIds = userRes.first[field];
                return groupIds is List && groupIds.contains(groupId);
              }
            } catch (_) {
              // field doesn't exist on this version — try the next name
            }
          }
        }
      } catch (_) {
        // give up
      }
    }

    return false;
  }

  /// Fetches the user profile from Odoo. If [forceRefresh] is false, it prefers cached data.
  Future<void> fetchUserProfile({bool forceRefresh = false}) async {

    // Only show loading state if we have no cached data
    // This allows silent background refresh when data exists
    if (_userData == null) {
      _isLoading = true;
    }
    _error = null;
    notifyListeners();

    try {
      final session = await OdooSessionManager.getCurrentSession();
      if (session == null || session.userId == null) {
        _isLoading = false;
        notifyListeners();
        return;
      }
      final mobileField = await getMobileFieldName();

      // Note: `mobile` isn't a base field on `res.users` in some Odoo versions
      // (e.g. Odoo 19), so we only read it from `res.partner` below. Reading it
      // here would raise "Invalid field 'mobile' on 'res.users'".
      final res = await OdooSessionManager.callKwWithCompany({
        'model': 'res.users',
        'method': 'read',
        'args': [
          [session.userId],
          [
            'name',
            'login',
            'email',
            'website',
            'function',
            'image_1920',
            'company_id',
            'partner_id',
            'phone',
          ],
        ],
        'kwargs': {},
      });

      if (res is List && res.isNotEmpty) {
        final data = res.first as Map<String, dynamic>;

        // Check if user is a project manager. `user_has_groups` is an
        // @api.model method that uses `self.env.user` internally, so it works
        // reliably across Odoo versions and doesn't require ir.model.data
        // access (which portal-like users frequently lack). `has_group` is
        // left as a fallback for older versions where user_has_groups isn't
        // exposed over RPC.
        final userPrefs = await SharedPreferences.getInstance();
        final userId = userPrefs.getInt('userId') ?? 0;
        _isProjectManager = await _probeProjectManager(userId);
        await userPrefs.setBool('is_project_manager', _isProjectManager);

        // If partner is linked, fetch phone/mobile from res.partner and merge for UI compatibility
        final partner = data['partner_id'];
        if (partner != null && partner is List && partner.isNotEmpty) {
          try {
            // Determine which mobile field exists to avoid invalid field errors
            final mobileFieldName = await _getPartnerMobileFieldName();
            final fields = <String>[
              'phone',
              'street',
              'city',
              'zip',
              'state_id',
              'country_id',
            ];
            if (mobileFieldName != null) fields.add(mobileFieldName);

            final partnerRes = await OdooSessionManager.callKwWithCompany({
              'model': 'res.partner',
              'method': 'read',
              'args': [
                [partner[0]],
                fields,
              ],
              'kwargs': {},
            });

            if (partnerRes is List && partnerRes.isNotEmpty) {
              final partnerData = partnerRes.first as Map<String, dynamic>;
              // Merge phone/mobile (and a few address fields if needed by UI)
              data['phone'] = partnerData['phone'];
              // If server has no mobile field, keep empty so UI treats it as separate and editable
              data['mobile'] = normalizeForEdit(partnerData[mobileField]);
              data['street'] = partnerData['street'];
              data['city'] = partnerData['city'];
              data['zip'] = partnerData['zip'];
              data['state_id'] = partnerData['state_id'];
              data['country_id'] = partnerData['country_id'];
            }
          } catch (e) {

          }
        }

        if ((data['mobile'] ?? '').toString().isEmpty &&
            await _getPartnerMobileFieldName() == null) {
          final usersMobile = await _getUsersMobileField();
          if (usersMobile != null) {
            try {
              final r = await OdooSessionManager.callKwWithCompany({
                'model': 'res.users',
                'method': 'read',
                'args': [
                  [session.userId],
                  [usersMobile],
                ],
                'kwargs': {},
              });
              if (r is List && r.isNotEmpty) {
                data['mobile'] = normalizeForEdit((r.first as Map)[usersMobile]);
              }
            } catch (_) {}
          }
        }

        _userData = data;
        // Odoo 20 returns binary fields as {content, size}; keep a plain
        // base64 string in the cached data.
        final img = OdooBinaryUtil.toBase64(data['image_1920']);
        data['image_1920'] = img ?? false;
        // Resolves to null for a no-image account (never inherits another
        // account's photo) and keeps the same bytes when nothing changed.
        _setAvatarFromBase64(img);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_cacheKeyUser, jsonEncode(data));
      }
    } catch (e) {
      _error = 'Failed to fetch user profile: $e';

    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Whether the user is a project manager (always true for a system user); false while the profile is not loaded.
  bool get isProjectManager {
    if (_userData == null) return false;
    final session = OdooSessionManager.getCachedSessionSync();
    if (session?.odooSession.isSystem == true) return true;
    return _isProjectManager;
  }

  /// Loads the country list into [countries].
  Future<void> loadCountries() async {
    _isLoadingCountries = true;
    notifyListeners();

    try {
      _countries = await fetchCountries();
    } catch (e) {

    } finally {
      _isLoadingCountries = false;
      notifyListeners();
    }
  }

  /// Fetches `id`, `name` and `code` of all countries from Odoo, ordered by name.
  Future<List<Map<String, dynamic>>> fetchCountries() async {
    try {
      final result = await OdooSessionManager.callKwWithCompany({
        'model': 'res.country',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'fields': ['id', 'name', 'code'],
          'order': 'name ASC',
        },
      });
      return result is List ? result.cast<Map<String, dynamic>>() : [];
    } catch (e) {

      rethrow;
    }
  }

  /// Loads the states of [countryId] into [states].
  Future<void> loadStates(int countryId) async {
    _isLoadingStates = true;
    notifyListeners();

    try {
      _states = await fetchStates(countryId);
    } catch (e) {

    } finally {
      _isLoadingStates = false;
      notifyListeners();
    }
  }

  /// Fetches the states of [countryId] from Odoo.
  Future<List<Map<String, dynamic>>> fetchStates(int countryId) async {
    try {
      final result = await OdooSessionManager.callKwWithCompany({
        'model': 'res.country.state',
        'method': 'search_read',
        'args': [
          [
            ['country_id', '=', countryId],
          ],
        ],
        'kwargs': {
          'fields': ['id', 'name', 'code'],
          'order': 'name ASC',
        },
      });
      return result is List ? result.cast<Map<String, dynamic>>() : [];
    } catch (e) {

      rethrow;
    }
  }

  /// Uploads a new profile image to the Odoo server.
  Future<void> updateProfileImage(String base64Image) async {
    try {
      final session = await OdooSessionManager.getCurrentSession();
      if (session == null || session.userId == null) return;

      // Offline-first: queue and apply locally
      if (!_hasInternet) {
        _pendingUserUpdates['image_1920'] = base64Image;
        await _savePendingUpdates();
        // Apply locally for instant UI
        _setAvatarFromBase64(base64Image);
        _userData ??= {};
        _userData!['image_1920'] = base64Image;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_cacheKeyUser, jsonEncode(_userData));
        notifyListeners();
        return;
      }

      await OdooSessionManager.callKwWithCompany({
        'model': 'res.users',
        'method': 'write',
        'args': [
          [session.userId],
          {'image_1920': base64Image},
        ],
        'kwargs': {},
      });

      await fetchUserProfile(forceRefresh: true);
    } catch (e) {
      // Queue on failure too
      _pendingUserUpdates['image_1920'] = base64Image;
      await _savePendingUpdates();
      _setAvatarFromBase64(base64Image);
      _userData ??= {};
      _userData!['image_1920'] = base64Image;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKeyUser, jsonEncode(_userData));
      notifyListeners();

    }
  }

  /// Updates a single profile field, queuing it for later if the device is offline.
  Future<void> updateProfileField(String field, dynamic value) async {
    try {
      if (_userData == null) return;

      final partnerId = _userData!['partner_id'];
      if (partnerId == null || partnerId is! List || partnerId.isEmpty) {
        throw Exception('Partner ID not found');
      }

      await OdooSessionManager.callKwWithCompany({
        'model': 'res.partner',
        'method': 'write',
        'args': [
          [partnerId[0]],
          {field: value},
        ],
        'kwargs': {},
      });

      await fetchUserProfile(forceRefresh: true);
    } catch (e) {
      _error = 'Failed to update $field: $e';

      rethrow;
    }
  }

  /// Updates multiple address-related fields simultaneously.
  Future<void> updateAddressFields(Map<String, dynamic> addressData) async {
    try {
      if (_userData == null) return;

      final partnerId = _userData!['partner_id'];
      if (partnerId == null || partnerId is! List || partnerId.isEmpty) {
        throw Exception('Partner ID not found');
      }

      // Offline-first: queue and apply locally if no internet
      if (!_hasInternet) {
        _mergeInto(_pendingPartnerUpdates, addressData);
        await _savePendingUpdates();
        await _applyLocalUserUpdates(addressData);
        return;
      }

      await OdooSessionManager.callKwWithCompany({
        'model': 'res.partner',
        'method': 'write',
        'args': [
          [partnerId[0]],
          addressData,
        ],
        'kwargs': {},
      });

      await fetchUserProfile(forceRefresh: true);
    } catch (e) {
      // Queue on failure and update local cache
      _mergeInto(_pendingPartnerUpdates, addressData);
      await _savePendingUpdates();
      await _applyLocalUserUpdates(addressData);

    }
  }

  /// Updates multiple profile fields in one batch.
  Future<void> updateProfileFields(Map<String, dynamic> updates) async {
    try {
      final session = await OdooSessionManager.getCurrentSession();
      if (session == null || session.userId == null) {
        throw Exception('No active session');
      }

      if (!_hasInternet) {
        _mergeInto(_pendingUserUpdates, updates);
        await _savePendingUpdates();
        await _applyLocalUserUpdates(updates);
        return;
      }

      await OdooSessionManager.callKwWithCompany({
        'model': 'res.users',
        'method': 'write',
        'args': [
          [session.userId],
          updates,
        ],
        'kwargs': {},
      });

      await fetchUserProfile(forceRefresh: true);
    } catch (e) {
      if (e is OdooException) rethrow;
      // Queue on error and update local cache for smooth UX
      _mergeInto(_pendingUserUpdates, updates);
      await _savePendingUpdates();
      await _applyLocalUserUpdates(updates);

    }
  }

  /// Load the related company (parent_id) for the user's partner
  Future<Map<String, dynamic>?> loadRelatedCompany() async {
    try {
      if (_userData == null) return null;

      final partnerId = _userData!['partner_id'];
      if (partnerId == null || partnerId is! List || partnerId.isEmpty) {
        return null;
      }

      final res = await OdooSessionManager.callKwWithCompany({
        'model': 'res.partner',
        'method': 'read',
        'args': [
          [partnerId[0]],
        ],
        'kwargs': {
          'fields': ['parent_id'],
        },
      });

      if (res is List && res.isNotEmpty) {
        final row = res.first as Map<String, dynamic>;
        if (row['parent_id'] is List &&
            (row['parent_id'] as List).length >= 2 &&
            row['parent_id'][0] != null) {
          return {
            'id': row['parent_id'][0],
            'name': row['parent_id'][1]?.toString(),
          };
        }
      }
      return null;
    } catch (e) {

      return null;
    }
  }

  /// Update the related company (parent_id) for the user's partner
  Future<void> updateRelatedCompany(int? companyId) async {
    try {
      if (_userData == null) return;

      final partnerId = _userData!['partner_id'];
      if (partnerId == null || partnerId is! List || partnerId.isEmpty) {
        throw Exception('Partner ID not found');
      }

      await OdooSessionManager.callKwWithCompany({
        'model': 'res.partner',
        'method': 'write',
        'args': [
          [partnerId[0]],
          {'parent_id': companyId ?? false},
        ],
        'kwargs': {},
      });

      await fetchUserProfile(forceRefresh: true);
    } catch (e) {
      _error = 'Failed to update related company: $e';

      rethrow;
    }
  }

  /// Format address fields into a single display string
  String formatAddress(Map<String, dynamic> data) {
    final parts = [
      if (data['street'] != null &&
          data['street'].toString().isNotEmpty &&
          data['street'].toString().toLowerCase() != 'false')
        data['street'],
      if (data['street2'] != null &&
          data['street2'].toString().isNotEmpty &&
          data['street2'].toString().toLowerCase() != 'false')
        data['street2'],
      if (data['city'] != null &&
          data['city'].toString().isNotEmpty &&
          data['city'].toString().toLowerCase() != 'false')
        data['city'],
      if (data['state_id'] is List &&
          data['state_id'].length > 1 &&
          data['state_id'][1] != null &&
          data['state_id'][1].toString().isNotEmpty &&
          data['state_id'][1].toString().toLowerCase() != 'false')
        data['state_id'][1],
      if (data['zip'] != null &&
          data['zip'].toString().isNotEmpty &&
          data['zip'].toString().toLowerCase() != 'false')
        data['zip'],
      if (data['country_id'] is List &&
          data['country_id'].length > 1 &&
          data['country_id'][1] != null &&
          data['country_id'][1].toString().isNotEmpty &&
          data['country_id'][1].toString().toLowerCase() != 'false')
        data['country_id'][1],
    ];
    return parts.isNotEmpty ? parts.join(', ') : 'No address set';
  }

  /// Empties [states].
  void clearStates() {
    _states = [];
    notifyListeners();
  }

  /// Clears profile state and cached data during logout.
  Future<void> logout() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await OdooServerDatabase.clearPreferencesKeepingDatabases(prefs);
    } catch (e) {
      _error = 'Logout failed: $e';

      rethrow;
    }
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    super.dispose();
  }

  /// Reset provider state to initial values (called when cache is cleared)
  void resetState() {
    _isLoading = true;
    _userData = null;
    _userAvatar = null;
    _avatarBase64 = null;
    _error = null;
    _hasInternet = true;
    _countries = [];
    _states = [];
    _isLoadingCountries = false;
    _isLoadingStates = false;
    // Invalidate probed field-name caches — the next session may hit a
    // different Odoo instance (different version / custom modules) where
    // these fields live under different names or don't exist at all.
    _mobileFieldName = null;
    _partnerMobileFieldNameCache = null;
    _isProjectManager = false;
    SharedPreferences.getInstance().then((prefs) {
      prefs.remove('is_project_manager');
    });
    notifyListeners();
  }

  // Expose sync status and manual trigger for UI
  /// Whether offline edits are waiting to be pushed to Odoo.
  bool get hasPendingUpdates =>
      _pendingUserUpdates.isNotEmpty || _pendingPartnerUpdates.isNotEmpty;

  /// Pushes queued offline edits to Odoo now.
  Future<void> processPendingUpdates() => _processPendingUpdates();

  // ---------- Offline helpers ----------
  void _mergeInto(Map<String, dynamic> target, Map<String, dynamic> src) {
    for (final e in src.entries) {
      target[e.key] = e.value;
    }
  }

  Future<void> _loadPendingUpdates() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final u = prefs.getString(_cacheKeyPendingUserUpdates);
      final p = prefs.getString(_cacheKeyPendingPartnerUpdates);
      if (u != null && u.isNotEmpty) {
        _pendingUserUpdates = Map<String, dynamic>.from(jsonDecode(u));
      }
      if (p != null && p.isNotEmpty) {
        _pendingPartnerUpdates = Map<String, dynamic>.from(jsonDecode(p));
      }
    } catch (e) {

    }
  }

  Future<void> _savePendingUpdates() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cacheKeyPendingUserUpdates,
        jsonEncode(_pendingUserUpdates),
      );
      await prefs.setString(
        _cacheKeyPendingPartnerUpdates,
        jsonEncode(_pendingPartnerUpdates),
      );
    } catch (e) {

    }
  }

  /// Internal logic to push all pending offline updates to the Odoo server.
  Future<void> _processPendingUpdates() async {
    if (_pendingUserUpdates.isEmpty && _pendingPartnerUpdates.isEmpty) return;
    try {
      final session = await OdooSessionManager.getCurrentSession();
      if (session == null || session.userId == null) return;

      if (_pendingUserUpdates.isNotEmpty) {
        await OdooSessionManager.callKwWithCompany({
          'model': 'res.users',
          'method': 'write',
          'args': [
            [session.userId],
            _pendingUserUpdates,
          ],
          'kwargs': {},
        });
        _pendingUserUpdates.clear();
      }

      // Apply partner pending
      if (_userData != null && _pendingPartnerUpdates.isNotEmpty) {
        final partnerId = _userData!['partner_id'];
        if (partnerId is List && partnerId.isNotEmpty) {
          // Normalize any legacy keys before sending

          final realMobileField = await getMobileFieldName();
          final toSend = Map<String, dynamic>.from(_pendingPartnerUpdates);

          // If the queued update contains our internal 'mobile' key → remap it
          if (toSend.containsKey('mobile')) {
            final mobileValue = toSend.remove('mobile');
            if (realMobileField.isNotEmpty) toSend[realMobileField] = mobileValue;
          }

          // Also apply any other normalizations you might have
          final normalized = _normalizePartnerUpdates(toSend);
          await OdooSessionManager.callKwWithCompany({
            'model': 'res.partner',
            'method': 'write',
            'args': [
              [partnerId[0]],
              normalized,
            ],
            'kwargs': {},
          });
          _pendingPartnerUpdates.clear();
        }
      }

      await _savePendingUpdates();
      await fetchUserProfile(forceRefresh: true);
    } catch (e) {

    }
  }

  Future<void> _applyLocalUserUpdates(Map<String, dynamic> updates) async {
    try {
      if (_userData == null) return;
      updates.forEach((key, value) {
        _userData![key] = value;
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKeyUser, jsonEncode(_userData));
      notifyListeners();
    } catch (e) {

    }
  }
}
