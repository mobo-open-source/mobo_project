import 'dart:convert';

/// Parses the Python-literal domain strings Odoo stores on window actions,
/// e.g. `[('is_template', '=', False), "|", ('a', 'in', [1, 2])]`, into a
/// JSON-RPC friendly list.
///
/// Only plain literals are supported (tuples/lists, strings, numbers, True,
/// False, None). A domain that uses expressions such as `uid`,
/// `context_today()` or `user.id` can't be evaluated client-side, so [parse]
/// returns null and the caller should fall back to its own domain.
class OdooDomainUtil {
  OdooDomainUtil._();

  /// Parses [source] into a domain list. A `List` is returned as-is, an empty
  /// string yields an empty domain, and a Python-literal string is converted.
  /// Returns null when [source] is of another type or can't be evaluated
  /// client-side.
  static List<dynamic>? parse(dynamic source) {
    if (source is List) return source;
    if (source is! String) return null;
    final text = source.trim();
    if (text.isEmpty) return const [];
    try {
      final json = _toJson(text);
      if (json == null) return null;
      final decoded = jsonDecode(json);
      return decoded is List ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static String? _toJson(String s) {
    final out = StringBuffer();
    var i = 0;
    while (i < s.length) {
      final c = s[i];
      if (c == "'" || c == '"') {
        // string literal -> JSON string
        final quote = c;
        final buf = StringBuffer();
        i++;
        while (i < s.length && s[i] != quote) {
          if (s[i] == r'\' && i + 1 < s.length) {
            buf.write(s[i]);
            buf.write(s[i + 1]);
            i += 2;
          } else {
            buf.write(s[i]);
            i++;
          }
        }
        if (i >= s.length) return null; // unterminated
        i++; // closing quote
        final raw = buf.toString();
        // Re-encode so quotes/backslashes are valid JSON.
        out.write(jsonEncode(quote == "'" ? raw.replaceAll(r"\'", "'") : raw));
      } else if (c == '(' || c == '[') {
        out.write('[');
        i++;
      } else if (c == ')' || c == ']') {
        out.write(']');
        i++;
      } else if (RegExp(r'[A-Za-z_]').hasMatch(c)) {
        final m = RegExp(r'[A-Za-z_][A-Za-z_0-9.]*').matchAsPrefix(s, i)!;
        final word = m.group(0)!;
        switch (word) {
          case 'True':
            out.write('true');
          case 'False':
            out.write('false');
          case 'None':
            out.write('null');
          default:
            return null; // uid, context_today(), user.id, ...
        }
        i = m.end;
      } else if (c == ',' ||
          c == ' ' ||
          c == '\n' ||
          c == '\t' ||
          c == '\r' ||
          RegExp(r'[0-9.\-+eE]').hasMatch(c)) {
        out.write(c);
        i++;
      } else {
        return null; // unsupported character (e.g. a call or operator)
      }
    }
    // A Python tuple like `(1,)` leaves a trailing comma that JSON rejects.
    return out.toString().replaceAll(RegExp(r',\s*\]'), ']');
  }
}
