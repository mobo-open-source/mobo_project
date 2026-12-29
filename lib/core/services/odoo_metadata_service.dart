import 'odoo_session_manager.dart';

/// Lightweight metadata helper to probe Odoo capabilities and cache results.
class OdooMetadataService {
  static final Map<String, bool> _modelCache = {};

  /// Returns true if the given model exists in the current DB and is accessible.
  ///
  /// Counts matching `ir.model` records; if that call fails (for example the
  /// user cannot read `ir.model`), it falls back to `fields_get` on the model
  /// itself. Results are cached per model for the lifetime of the app or until
  /// [reset] is called, so a failed lookup is also remembered as `false`.
  static Future<bool> hasModel(String model) async {
    if (_modelCache.containsKey(model)) return _modelCache[model] ?? false;
    try {
      final client = await OdooSessionManager.getClientEnsured();
      final res = await client.callKw({
        'model': 'ir.model',
        'method': 'search_count',
        'args': [
          [
            ['model', '=', model]
          ]
        ],
        'kwargs': const {},
      });
      final ok = (res is int ? res : 0) > 0;
      _modelCache[model] = ok;

      return ok;
    } catch (e) {

      try {
        final res = await OdooSessionManager.callKwWithCompany({
          'model': model,
          'method': 'fields_get',
          'args': [],
          'kwargs': {
            'attributes': ['string'],
          },
        });
        final ok = res is Map<String, dynamic> && res.isNotEmpty;
        _modelCache[model] = ok;

        return ok;
      } catch (e2) {

        _modelCache[model] = false;
        return false;
      }
    }
  }

  /// Clears the cached model lookups (call on logout or account switch).
  static void reset() {
    _modelCache.clear();
  }
}
