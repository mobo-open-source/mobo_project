import '../services/odoo_session_manager.dart';

/// Helpers for reading/writing Odoo binary & image fields across versions.
///
/// Up to Odoo 19, `read` returns a binary field as a base64 `String`. In
/// Odoo 20 it returns a `Map` (`{filename?, content, size}`) and
/// `ir.attachment.datas` no longer exists (it was replaced by `raw`, and
/// `create` silently ignores `datas`). Writes still accept a base64 string.
class OdooBinaryUtil {
  OdooBinaryUtil._();

  /// Extracts the base64 payload from a value returned by an Odoo `read`.
  /// Returns null for `false`, empty values or unknown shapes.
  static String? toBase64(dynamic value) {
    if (value == null || value == false) return null;
    String? out;
    if (value is String) {
      out = value;
    } else if (value is Map) {
      final content = value['content'];
      if (content is String) out = content;
    }
    if (out == null || out.isEmpty || out == 'false') return null;
    return out;
  }

  static String? _cachedKey;
  static String? _cachedField;

  /// Name of the binary content field on `ir.attachment`: `raw` on Odoo 20+,
  /// `datas` before. Detected from the server (version strings are not
  /// reliable) and cached per server/database.
  static Future<String> attachmentContentField() async {
    final session = await OdooSessionManager.getCurrentSession();
    final key = '${session?.serverUrl}|${session?.database}';
    if (_cachedField != null && _cachedKey == key) return _cachedField!;
    try {
      final res = await OdooSessionManager.safeCallKw({
        'model': 'ir.attachment',
        'method': 'fields_get',
        'args': [
          ['datas'],
          ['type'],
        ],
        'kwargs': {},
      });
      final hasDatas = res is Map && res.containsKey('datas');
      _cachedField = hasDatas ? 'datas' : 'raw';
      _cachedKey = key;
    } catch (e) {
      return 'datas';
    }
    return _cachedField!;
  }
}
