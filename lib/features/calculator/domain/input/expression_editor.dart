import 'package:mechanix_calculator/features/calculator/domain/input/calc_operator.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/input_limits.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/input_renderer.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/input_token.dart';

export 'package:mechanix_calculator/features/calculator/domain/input/input_limits.dart';

/// Result of an edit: the new tokens, or the unchanged tokens plus the limit
/// that stopped the edit.
class EditResult {
  const EditResult(this.tokens, [this.error]);

  final List<InputToken> tokens;
  final InputLimitError? error;
}

/// Handles key input based on the last token.
class ExpressionEditor {
  const ExpressionEditor({
    required this.renderer,
    this.limits = const InputLimits(),
  });

  /// Renders the tokens for the character limit.
  final InputRenderer renderer;
  final InputLimits limits;

  static const _times = OperatorInput(CalcOperator.multiply);

  EditResult appendDigit(List<InputToken> tokens, String digit) {
    assert(_isDigit(digit), 'Not a digit: $digit');
    return switch (tokens.lastOrNull) {
      null ||
      OperatorInput() ||
      LeftParenthesisInput() => _append(tokens, [NumberInput(digit)]),
      NumberInput(hasPower: true) ||
      RightParenthesisInput(hasPower: true) => EditResult(tokens),
      RightParenthesisInput() ||
      PercentInput() => _append(tokens, [_times, NumberInput(digit)]),
      final NumberInput number => _replaceLastChecked(
        tokens,
        number.copyWith(
          mantissa: number.mantissa == '0' ? digit : number.mantissa + digit,
        ),
      ),
    };
  }

  EditResult appendDecimalPoint(List<InputToken> tokens) =>
      switch (tokens.lastOrNull) {
        null ||
        OperatorInput() ||
        LeftParenthesisInput() => _append(tokens, [const NumberInput('0.')]),
        NumberInput(isPendingSign: true) => _replaceLastChecked(
          tokens,
          const NumberInput('0.', negative: true),
        ),
        NumberInput(hasPower: true) ||
        NumberInput(hasDecimalPoint: true) ||
        RightParenthesisInput(hasPower: true) => EditResult(tokens),
        RightParenthesisInput() ||
        PercentInput() => _append(tokens, [_times, const NumberInput('0.')]),
        final NumberInput number => _replaceLastChecked(
          tokens,
          number.copyWith(mantissa: '${number.mantissa}.'),
        ),
      };

  /// `-` starts a negative number where one is expected (empty, after `(`,
  /// `×`, `÷`, `^`); other operators are ignored there. Otherwise an
  /// operator replaces the last one or follows a value.
  EditResult appendOperator(List<InputToken> tokens, CalcOperator operator) {
    final next = OperatorInput(operator);
    final minus = operator == CalcOperator.subtract;

    return switch (tokens.lastOrNull) {
      null || LeftParenthesisInput() when minus => _append(tokens, [
        const NumberInput.pendingSign(),
      ]),
      null || LeftParenthesisInput() => EditResult(tokens),
      OperatorInput(operator: final previous)
          when minus && _takesNegativeOperand.contains(previous) =>
        _append(tokens, [const NumberInput.pendingSign()]),
      NumberInput(isPendingSign: true) => EditResult(
        _withOperator(_withoutLast(tokens), next),
      ),
      NumberInput(power: '-') ||
      RightParenthesisInput(power: '-') => EditResult(tokens),
      OperatorInput() => _replaceLastChecked(tokens, next),
      NumberInput() ||
      RightParenthesisInput() ||
      PercentInput() => _append(tokens, [next]),
    };
  }

  /// Applies a key to the previous result when input is empty.
  /// Unchanged results keep input empty; errors are preserved.
  EditResult continueResult(
    List<InputToken> result,
    EditResult Function(List<InputToken>) key,
  ) {
    final edit = key(result);
    if (edit.error != null) return EditResult(const [], edit.error);
    return _tokensMatch(edit.tokens, result) ? const EditResult([]) : edit;
  }

  EditResult appendOpenBracket(List<InputToken> tokens) =>
      switch (tokens.lastOrNull) {
        null || OperatorInput() || LeftParenthesisInput() => _append(tokens, [
          const LeftParenthesisInput(),
        ]),
        NumberInput(isPendingSign: true) ||
        NumberInput(power: '-') ||
        RightParenthesisInput(power: '-') => EditResult(tokens),
        NumberInput() || RightParenthesisInput() || PercentInput() => _append(
          tokens,
          [_times, const LeftParenthesisInput()],
        ),
      };

  EditResult appendCloseBracket(List<InputToken> tokens) =>
      openBrackets(tokens) > 0 && _endsWithValue(tokens)
      ? _checked(tokens, _closed(tokens))
      : EditResult(tokens);

  /// Ctrl+digit or Ctrl+`-`: extends the superscript power of the last
  /// number or `)`: `5` -> `5²` -> `5²³`; `5` -> `5⁻` -> `5⁻²`.
  /// A `-` is only taken as the first character of a power.
  EditResult appendSuperscript(List<InputToken> tokens, String char) {
    assert(_isDigit(char) || char == '-', 'Not a digit or "-": $char');
    final power = switch (tokens.lastOrNull) {
      final NumberInput number when !number.isPendingSign => number.power,
      final RightParenthesisInput bracket => bracket.power,
      _ => null,
    };
    if (power == null || (char == '-' && power.isNotEmpty)) {
      return EditResult(tokens);
    }
    return _replaceLastChecked(tokens, switch (tokens.last) {
      final NumberInput number => number.copyWith(power: power + char),
      _ => RightParenthesisInput(power: power + char),
    });
  }

  /// +/-: `5` -> `(-5)` -> `5`. Ignored with no number to flip (`8×`, as on
  /// iPhone); a lone typed `-` is removed.
  EditResult toggleSign(List<InputToken> tokens) => switch (tokens.lastOrNull) {
    null || OperatorInput() || LeftParenthesisInput() => EditResult(tokens),
    NumberInput(isPendingSign: true) => EditResult(_withoutLast(tokens)),
    final NumberInput number when _isPlainZero(number) => EditResult(tokens),
    final NumberInput number => _replaceLastChecked(tokens, _toggled(number)),
    RightParenthesisInput() => EditResult(tokens),
    PercentInput() => _toggleNumberBeforePercent(tokens),
  };

  /// +/- on a previous result: `8` -> `(-8)`, `9.9×10¹⁷` -> `(-9.9)×10¹⁷`.
  EditResult negateResult(List<InputToken> result) =>
      switch (result.firstOrNull) {
        final NumberInput number when _isPlainZero(number) => EditResult(
          result,
        ),
        final NumberInput number => _checked(result, [
          _toggled(number),
          ...result.skip(1),
        ]),
        _ => EditResult(result),
      };

  /// `%` applies to the finished value before it, including one with a
  /// power, as in GNOME Calculator: `5²%`, `9.9×10¹⁷%` (= 9.9×10¹⁵).
  /// Not while a power is unfinished (`5⁻`).
  EditResult appendPercent(List<InputToken> tokens) =>
      switch (tokens.lastOrNull) {
        NumberInput(isPendingSign: true) ||
        NumberInput(power: '-') ||
        RightParenthesisInput(power: '-') => EditResult(tokens),
        NumberInput() ||
        RightParenthesisInput() ||
        PercentInput() => _append(tokens, [const PercentInput()]),
        _ => EditResult(tokens),
      };

  List<InputToken> backspace(List<InputToken> tokens) {
    final rest = _withoutLast(tokens);
    return switch (tokens.lastOrNull) {
      null => tokens,
      final NumberInput number when number.hasPower => [
        ...rest,
        number.copyWith(power: _dropLastPowerChar(number.power)),
      ],
      final RightParenthesisInput bracket when bracket.hasPower => [
        ...rest,
        RightParenthesisInput(power: _dropLastPowerChar(bracket.power)),
      ],
      final NumberInput number when number.mantissa.length > 1 => [
        ...rest,
        number.copyWith(
          mantissa: number.mantissa.substring(0, number.mantissa.length - 1),
        ),
      ],
      _ => rest,
    };
  }

  /// Whether [tokens] end with a finished value, so `)` or `=` can follow.
  bool endsWithValue(List<InputToken> tokens) => _endsWithValue(tokens);

  /// Closes every open bracket, for `=`: `2×(3+4` -> `2×(3+4)`. Input that
  /// does not end with a value is returned unchanged.
  List<InputToken> closeBrackets(List<InputToken> tokens) {
    if (!_endsWithValue(tokens)) return tokens;
    var closed = tokens;
    for (var open = openBrackets(tokens); open > 0; open--) {
      closed = _closed(closed);
    }
    return closed;
  }

  int openBrackets(List<InputToken> tokens) =>
      tokens.whereType<LeftParenthesisInput>().length -
      tokens.whereType<RightParenthesisInput>().length;

  /// Operators (including the `×` added before a value), percents and
  /// powers count; brackets and the sign of a negative number do not.
  int countOperations(List<InputToken> tokens) => tokens
      .where(
        (t) => switch (t) {
          OperatorInput() || PercentInput() => true,
          NumberInput(:final hasPower) ||
          RightParenthesisInput(:final hasPower) => hasPower,
          LeftParenthesisInput() => false,
        },
      )
      .length;

  /// The first limit [tokens] break, checked in display order.
  InputLimitError? checkLimits(List<InputToken> tokens) {
    if (renderer.render(tokens).length > limits.maxCharacters) {
      return InputLimitError.maxCharacters;
    }
    if (countOperations(tokens) > limits.maxOperations) {
      return InputLimitError.maxOperations;
    }
    if (tokens.any(
      (t) => t is NumberInput && t.digitCount > limits.maxDigits,
    )) {
      return InputLimitError.maxDigits;
    }
    return null;
  }

  EditResult _checked(List<InputToken> before, List<InputToken> after) {
    final error = checkLimits(after);
    return error == null ? EditResult(after) : EditResult(before, error);
  }

  EditResult _append(List<InputToken> tokens, List<InputToken> added) =>
      _checked(tokens, [...tokens, ...added]);

  EditResult _replaceLastChecked(List<InputToken> tokens, InputToken token) =>
      _checked(tokens, [..._withoutLast(tokens), token]);

  EditResult _toggleNumberBeforePercent(List<InputToken> tokens) {
    final index = tokens.lastIndexWhere((t) => t is! PercentInput);
    if (index < 0 || tokens[index] is! NumberInput) return EditResult(tokens);
    final number = tokens[index] as NumberInput;
    return _checked(tokens, [
      ...tokens.sublist(0, index),
      _toggled(number),
      ...tokens.sublist(index + 1),
    ]);
  }

  /// [tokens] with one more `)`; `(`, `-5`, `)` becomes the +/- number
  /// `(-5)`, which is what its text reads back as.
  static List<InputToken> _closed(List<InputToken> tokens) {
    final last = tokens.lastOrNull;
    final opensSign =
        last is NumberInput &&
        last.negative &&
        !last.bracketed &&
        tokens.length >= 2 &&
        tokens[tokens.length - 2] is LeftParenthesisInput;
    return opensSign
        ? [
            ...tokens.sublist(0, tokens.length - 2),
            last.copyWith(bracketed: true),
          ]
        : [...tokens, const RightParenthesisInput()];
  }

  /// The +/- sign: added in brackets, removed in either form.
  static NumberInput _toggled(NumberInput number) =>
      number.copyWith(negative: !number.negative, bracketed: !number.negative);



  /// After a pending sign is cancelled: the new operator replaces the one
  /// before it; after `(` or on empty input nothing is added.
  static List<InputToken> _withOperator(
    List<InputToken> tokens,
    OperatorInput operator,
  ) => switch (tokens.lastOrNull) {
    null || LeftParenthesisInput() => tokens,
    OperatorInput() => [..._withoutLast(tokens), operator],
    _ => [...tokens, operator],
  };

  static bool _endsWithValue(List<InputToken> tokens) =>
      switch (tokens.lastOrNull) {
        NumberInput(power: '-') || RightParenthesisInput(power: '-') => false,
        NumberInput(isPendingSign: false) ||
        RightParenthesisInput() ||
        PercentInput() => true,
        _ => false,
      };

  /// A whole `0` with no power: +/- leaves it alone. `0.` is still being
  /// typed (it may become `-0.5`), so its sign can be toggled.
  static bool _isPlainZero(NumberInput number) =>
      number.mantissa == '0' && !number.negative && !number.hasPower;

  /// `17` -> `1`, `-7` -> `` (a lone minus is not a power).
  static String _dropLastPowerChar(String power) {
    final shorter = power.substring(0, power.length - 1);
    return shorter == '-' ? '' : shorter;
  }

  /// Operators after which `-` starts a negative operand instead of
  /// replacing them: `5×-3`, `6÷-2`, `5^-2`.
  static const _takesNegativeOperand = {
    CalcOperator.multiply,
    CalcOperator.divide,
    CalcOperator.power,
  };

  /// Same tokens by value (tokens compare by value).
  static bool _tokensMatch(List<InputToken> a, List<InputToken> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static List<InputToken> _withoutLast(List<InputToken> tokens) =>
      tokens.isEmpty ? tokens : tokens.sublist(0, tokens.length - 1);

  static final _digit = RegExp(r'^[0-9]$');

  static bool _isDigit(String text) => _digit.hasMatch(text);
}
