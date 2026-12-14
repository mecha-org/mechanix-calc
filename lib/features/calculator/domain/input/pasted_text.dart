import 'dart:convert';

/// Clipboard text in the calculator's spelling, ready for `TextTyper`.
///
/// Only spelling is changed here; what the text types is decided by the
/// input rules (`ExpressionEditor`) and the input limits.
abstract final class PastedText {
  static final _whitespace = RegExp(r'\s+');
  static final _times = RegExp('[xX·∗]');
  static final _equals = RegExp(r'^=+|=+$');
  static final _escapedBytes = RegExp(r'(?:\\[0-9A-Fa-f]{2})+');

  /// `2 x 3 =` -> `2×3`, `− 5` -> `-5`. Thousands separators (`1,024`) and
  /// `*` / `/` are left as they are; `TextTyper` accepts them.
  static String normalize(String text) => _decodeEscapedUtf8(text)
      .replaceAll(_whitespace, '')
      .replaceAll(_equals, '')
      .replaceAll('−', '-')
      .replaceAll(_times, '×');

  /// Workaround for the flutter-elinux clipboard, which passes non-ASCII
  /// text as escaped UTF-8 bytes: `10\C3\B7-3` -> `10÷-3`. Remove once the
  /// embedder passes UTF-8. Sequences that are not UTF-8 are left as they
  /// are (the paste is then rejected).
  static String _decodeEscapedUtf8(String text) =>
      text.replaceAllMapped(_escapedBytes, (match) {
        final bytes = [
          for (final hex in match[0]!.split(r'\').skip(1))
            int.parse(hex, radix: 16),
        ];
        try {
          return utf8.decode(bytes);
        } on FormatException {
          return match[0]!;
        }
      });
}
