import 'package:mechanix_calculator/features/calculator/domain/input/calc_operator.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/input_limits.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/input_renderer.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/input_token.dart';

export 'package:mechanix_calculator/features/calculator/domain/input/input_limits.dart';

/// Result of an edit: the new tokens, or the unchanged tokens plus the limit
/// that stopped the edit.
class EditResult {
  const EditResult(this.tokens, [this.error]) : dropped = false;

  /// The key was ignored, or replaced input instead of adding to it.
  const EditResult.dropped(this.tokens) : error = null, dropped = true;

  const EditResult._(this.tokens, this.error, {required this.dropped});

  final List<InputToken> tokens;
  final InputLimitError? error;

  /// Whether the key was ignored or replaced input (`5+` then `×` -> `5×`),
  /// so the input does not show what was typed. Paste rejects such keys.
  final bool dropped;

  EditResult get asDropped => EditResult._(tokens, error, dropped: true);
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
      RightParenthesisInput(hasPower: true) => EditResult.dropped(tokens),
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
        RightParenthesisInput(hasPower: true) => EditResult.dropped(tokens),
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
      null || LeftParenthesisInput() => EditResult.dropped(tokens),
      OperatorInput(operator: final previous)
          when minus && _takesNegativeOperand.contains(previous) =>
        _append(tokens, [const NumberInput.pendingSign()]),
      NumberInput(isPendingSign: true) => EditResult.dropped(
        _withOperator(_withoutLast(tokens), next),
      ),
      NumberInput(power: '-') ||
      RightParenthesisInput(power: '-') => EditResult.dropped(tokens),
      OperatorInput() => _replaceLastChecked(tokens, next).asDropped,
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
        null ||
        OperatorInput() ||
        LeftParenthesisInput() ||
        NumberInput(isPendingSign: true) => _append(tokens, [
          const LeftParenthesisInput(),
        ]),
        NumberInput(power: '-') ||
        RightParenthesisInput(power: '-') => EditResult.dropped(tokens),
        NumberInput() || RightParenthesisInput() || PercentInput() => _append(
          tokens,
          [_times, const LeftParenthesisInput()],
        ),
      };

  EditResult appendCloseBracket(List<InputToken> tokens) =>
      openBrackets(tokens) > 0 && _endsWithValue(tokens)
      ? _append(tokens, [const RightParenthesisInput()])
      : EditResult.dropped(tokens);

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
      return EditResult.dropped(tokens);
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
    PercentInput() => _toggleAt(
      tokens,
      tokens.lastIndexWhere((t) => t is! PercentInput),
    ),
    _ => _toggleAt(tokens, tokens.length - 1),
  };

  /// +/- on a previous result: `8` -> `(-8)`, `9.9×10¹⁷` -> `(-9.9)×10¹⁷`.
  EditResult negateResult(List<InputToken> result) => _toggleAt(result, 0);

  /// `%` applies to the finished value before it, including one with a
  /// power, as in GNOME Calculator: `5²%`, `9.9×10¹⁷%` (= 9.9×10¹⁵).
  /// Not while a power is unfinished (`5⁻`).
  EditResult appendPercent(List<InputToken> tokens) =>
      switch (tokens.lastOrNull) {
        NumberInput(isPendingSign: true) ||
        NumberInput(power: '-') ||
        RightParenthesisInput(power: '-') => EditResult.dropped(tokens),
        NumberInput() ||
        RightParenthesisInput() ||
        PercentInput() => _append(tokens, [const PercentInput()]),
        _ => EditResult.dropped(tokens),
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
  List<InputToken> closeBrackets(List<InputToken> tokens) =>
      _endsWithValue(tokens)
      ? [
          ...tokens,
          for (var i = 0; i < openBrackets(tokens); i++)
            const RightParenthesisInput(),
        ]
      : tokens;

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

  /// +/- on the value at [index]: `5` -> `(`, `-5`, `)`; `(-5)` or `-5` ->
  /// `5`. A bracket of anything else, a plain 0 or a lone sign is left alone.
  EditResult _toggleAt(List<InputToken> tokens, int index) {
    if (index < 0 || index >= tokens.length) return EditResult(tokens);
    final before = tokens.sublist(0, index);
    final after = tokens.sublist(index + 1);
    return switch (tokens[index]) {
      RightParenthesisInput(hasPower: false) when index >= 2 => switch ((
        tokens[index - 2],
        tokens[index - 1],
      )) {
        (LeftParenthesisInput(), final NumberInput n)
            when n.negative && !n.isPendingSign =>
          _checked(tokens, [
            ...tokens.sublist(0, index - 2),
            n.copyWith(negative: false),
            ...after,
          ]),
        _ => EditResult(tokens),
      },
      // A lone sign, a plain 0, or a power still being typed (`5⁻`).
      final NumberInput n
          when n.isPendingSign || _isPlainZero(n) || n.power == '-' =>
        EditResult(tokens),
      final NumberInput n when n.negative => _checked(tokens, [
        ...before,
        n.copyWith(negative: false),
        ...after,
      ]),
      final NumberInput n => _checked(tokens, [
        ...before,
        const LeftParenthesisInput(),
        n.copyWith(negative: true),
        const RightParenthesisInput(),
        ...after,
      ]),
      _ => EditResult(tokens),
    };
  }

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
