/// Interprets an Odoo server version string (for example `17.0` or `saas~18.2`)
/// and exposes the major version and compatibility checks.
class OdooVersionUtil {
  /// The raw version string as reported by the server.
  final String versionString;

  OdooVersionUtil(this.versionString);

  /// The major version number, or 0 if [versionString] can't be parsed.
  int get majorVersion {
    try {
      final cleaned = versionString.split('.').first.replaceAll(RegExp(r'[^0-9]'), '');
      return int.parse(cleaned);
    } catch (_) {
      return 0;
    }
  }

  /// Whether the major version is 18 or newer.
  bool get isOdoo18 => majorVersion >= 18;
  /// Whether the major version is exactly 17.
  bool get isOdoo17 => majorVersion == 17;
  /// Whether the major version is exactly 16.
  bool get isOdoo16 => majorVersion == 16;
  /// Version could not be determined (e.g. a session restored before the
  /// version was persisted).
  bool get isUnknown => majorVersion == 0;

  /// Odoo 16 or older. An unknown version is treated as modern (17+) — the
  /// version is refreshed from the server in the background, and field
  /// differences are probed separately where they matter.
  bool get isLegacy => !isUnknown && majorVersion < 17;

  @override
  String toString() => 'OdooVersion($versionString)';
}
