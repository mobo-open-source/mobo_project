class OdooVersionUtil {
  final String versionString;

  OdooVersionUtil(this.versionString);

  int get majorVersion {
    try {
      final cleaned = versionString.split('.').first.replaceAll(RegExp(r'[^0-9]'), '');
      return int.parse(cleaned);
    } catch (_) {
      return 0;
    }
  }

  bool get isOdoo18 => majorVersion >= 18;
  bool get isOdoo17 => majorVersion == 17;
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
