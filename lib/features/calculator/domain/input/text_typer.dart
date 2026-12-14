import 'package:mechanix_calculator/features/calculator/domain/input/calc_operator.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/expression_editor.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/input_token.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/superscript.dart';

/// Types pasted text key by key through the keypad rules: `5%` + `8` ->
/// `5%×8`. A paste gives the exact value or is rejected: a key the keypad
/// would ignore or replace (`5--3`, `5+×3`, `5..5`) is an error.
class TextTyper {
  const TextTyper(this.editor);

  final ExpressionEditor editor;

  static final _digit = RegExp('[0-9]');

  /// Types [text] after [tokens], skipping `,`. On a limit error returns
  /// [tokens] with the error; throws [FormatException] for a character no
  /// key types or a key that would change the value.
  EditResult type(List<InputToken> tokens, String text) {
    var current = tokens;
    for (final char in text.split('')) {
      if (char == ',') continue;
      final next = _key(char)(current);
      if (next.error != null) return EditResult(tokens, next.error);
      if (_changesValue(char, current, next.tokens)) {
        throw FormatException('"$char" would change the pasted value');
      }
      current = next.tokens;
    }
    return EditResult(current);
  }

  /// The key was ignored, or a key that does not extend a number replaced
  /// what was there (`5-` + `-` -> `5-`, `2×-` + `+` -> `2+`).
  static bool _changesValue(
    String char,
    List<InputToken> before,
    List<InputToken> after,
  ) {
    if (_same(before, after)) return true;
    final extendsNumber =
        _digit.hasMatch(char) ||
        char == '.' ||
        Superscript.chars.contains(char);
    return !extendsNumber && after.length <= before.length;
  }

  static bool _same(List<InputToken> a, List<InputToken> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// The key that types [char].
  EditResult Function(List<InputToken>) _key(String char) {
    if (_digit.hasMatch(char)) return (t) => editor.appendDigit(t, char);
    if (Superscript.chars.contains(char)) {
      return (t) => editor.appendSuperscript(t, Superscript.toPlain(char));
    }
    final operator = CalcOperator.fromSymbol(char);
    if (operator != null) return (t) => editor.appendOperator(t, operator);
    return switch (char) {
      '.' => editor.appendDecimalPoint,
      '%' => editor.appendPercent,
      '(' => editor.appendOpenBracket,
      ')' => editor.appendCloseBracket,
      _ => throw FormatException('No key types "$char"'),
    };
  }
}
