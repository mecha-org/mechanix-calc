import 'package:mechanix_calculator/features/calculator/domain/input/input_renderer.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/input_token.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/superscript.dart';

/// Renders [InputToken]s as display text: a typed sign bare (`2×-3`), a
/// +/- sign in brackets (`2×(-3)`). `ExpressionReader` reads it back.
class ExpressionRenderer implements InputRenderer {
  const ExpressionRenderer();

  @override
  String render(List<InputToken> tokens) => tokens.map(renderToken).join();

  String renderToken(InputToken token) => switch (token) {
    NumberInput(isPendingSign: true) => '-',
    final NumberInput number when number.bracketed => '(-${_number(number)})',
    final NumberInput number when number.negative => '-${_number(number)}',
    final NumberInput number => _number(number),
    OperatorInput(:final operator) => operator.displaySymbol,
    PercentInput() => '%',
    LeftParenthesisInput() => '(',
    RightParenthesisInput(:final power) => ')${Superscript.fromPlain(power)}',
  };

  static String _number(NumberInput number) =>
      '${number.mantissa}${Superscript.fromPlain(number.power)}';
}
