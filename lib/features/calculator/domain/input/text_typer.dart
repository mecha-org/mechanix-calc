import 'package:mechanix_calculator/features/calculator/domain/input/calc_operator.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/expression_editor.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/input_token.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/superscript.dart';

/// Types pasted text key by key through the keypad rules, so a paste gives
/// what typing the same keys gives: `5%` + `8` -> `5%×8`.
class TextTyper {
  const TextTyper(this.editor);

  final ExpressionEditor editor;

  static final _digit = RegExp('[0-9]');

  /// Types [text] after [tokens], skipping `,`. On a limit error returns
  /// [tokens] with the error; throws [FormatException] for an unknown key.
  EditResult type(List<InputToken> tokens, String text) {
    var result = EditResult(tokens);
    for (final char in text.split('')) {
      if (char == ',') continue;
      final next = _key(char)(result.tokens);
      if (next.error != null) return EditResult(tokens, next.error);
      result = next;
    }
    return result;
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
