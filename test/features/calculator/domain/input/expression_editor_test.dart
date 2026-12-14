import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_calculator/features/calculator/domain/engine/calc_engine.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/calc_operator.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/expression_editor.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/expression_reader.dart';
import 'package:mechanix_calculator/features/calculator/domain/input/input_token.dart';
import 'package:mechanix_calculator/features/calculator/presentation/formatting/expression_renderer.dart';

/// Cases are written as display text for readability: the start text is read
/// into tokens, one edit is applied, and the tokens are rendered back.
void main() {
  const editor = ExpressionEditor(renderer: ExpressionRenderer());
  const reader = ExpressionReader();
  const renderer = ExpressionRenderer();

  String render(List<InputToken> tokens) => renderer.render(tokens);
  List<InputToken> read(String text) => reader.read(text);

  void table(
    String description,
    Map<String, String> cases,
    EditResult Function(List<InputToken>) edit,
  ) {
    group(description, () {
      cases.forEach((start, expected) {
        test('"$start" -> "$expected"', () {
          final result = edit(read(start));
          expect(result.error, isNull);
          expect(render(result.tokens), expected);
        });
      });
    });
  }

  table('digit 5', {
    '': '5',
    '0': '5',
    '1': '15',
    '10': '105',
    '0.': '0.5',
    '0.0': '0.05',
    '5+': '5+5',
    '5+0': '5+5',
    '2^': '2^5',
    '5^-': '5^-5',
    '(': '(5',
    '2×(': '2×(5',
    '-': '-5',
    '-0': '-5',
    '-1': '-15',
    '-1.': '-1.5',
    '2×-': '2×-5',
    '(-': '(-5',
    // ignored straight after a superscript power
    '5²': '5²',
    '9.9×10¹⁷': '9.9×10¹⁷',
    '-5²': '-5²',
    '(2+3)²': '(2+3)²',
    // after % or ) a new number is multiplied (as Google's calculator)
    '50%': '50%×5',
    '2+50%%': '2+50%%×5',
    '15×10%': '15×10%×5',
    '(2+3)': '(2+3)×5',
  }, (tokens) => editor.appendDigit(tokens, '5'));

  table('digit 0', {
    '': '0',
    '0': '0',
    '0.': '0.0',
    '5': '50',
  }, (tokens) => editor.appendDigit(tokens, '0'));

  table('decimal point', {
    '': '0.',
    '0': '0.',
    '5': '5.',
    '5.': '5.',
    '5.5': '5.5',
    '5.5+2': '5.5+2.',
    '5+': '5+0.',
    '(': '(0.',
    '-': '-0.',
    '-5': '-5.',
    '-5.': '-5.',
    '5²': '5²',
    '9.9×10¹⁷': '9.9×10¹⁷',
    '50%': '50%×0.',
    '(2)': '(2)×0.',
  }, editor.appendDecimalPoint);

  group('operator', () {
    table('+', {
      '': '',
      '5': '5+',
      '5.': '5.+',
      '-5': '-5+',
      '5-': '5+',
      '5×': '5+',
      '5^': '5+',
      '50%': '50%+',
      '200+10%': '200+10%+',
      '9.9×10¹⁷': '9.9×10¹⁷+',
      '5²': '5²+',
      '(2+3)': '(2+3)+',
      '(2+3': '(2+3+',
      // nothing to apply it to after (
      '(': '(',
      '2×(': '2×(',
      // cancels a pending sign, then replaces the operator before it
      '-': '',
      '5×-': '5+',
      '(-': '(',
    }, (tokens) => editor.appendOperator(tokens, CalcOperator.add));

    table('-', {
      // where a number is expected it starts a negative number
      '': '-',
      '(': '(-',
      '2×(': '2×(-',
      '5×': '5×-',
      '5÷': '5÷-',
      '5^': '5^-',
      '(2+3)^': '(2+3)^-',
      // after a value it subtracts
      '5': '5-',
      '(2+3)': '(2+3)-',
      '50%': '50%-',
      // after + or - it replaces
      '5+': '5-',
      '5-': '5-',
      // cancels a pending sign, then replaces the operator before it
      '-': '',
      '5×-': '5-',
    }, (tokens) => editor.appendOperator(tokens, CalcOperator.subtract));

    table('operators wait for an unfinished power (only ⁻)', {
      '5⁻': '5⁻',
      '(2+3)⁻': '(2+3)⁻',
    }, (tokens) => editor.appendOperator(tokens, CalcOperator.add));

    table('^', {
      '': '',
      '2': '2^',
      '2+': '2^',
      '(2+3)': '(2+3)^',
      '5²': '5²^',
      '50%': '50%^',
      '(': '(',
    }, (tokens) => editor.appendOperator(tokens, CalcOperator.power));

    table('× and ÷ replace each other', {
      '9×': '9÷',
      '9-': '9÷',
    }, (tokens) => editor.appendOperator(tokens, CalcOperator.divide));
  });

  table('open bracket', {
    '': '(',
    '(': '((',
    '5+': '5+(',
    '2^': '2^(',
    // after a value the multiplication is written out
    '2': '2×(',
    '-5': '-5×(',
    '(2+3)': '(2+3)×(',
    '5²': '5²×(',
    '50%': '50%×(',
    // a sign before a bracket negates it
    '-': '-(',
    '2×-': '2×-(',
  }, editor.appendOpenBracket);

  table('close bracket', {
    '(5': '(5)',
    '(2+3': '(2+3)',
    '((2+3)': '((2+3))',
    '(5%': '(5%)',
    '(5²': '(5²)',
    '(-5': '(-5)',
    '2×(3+(4': '2×(3+(4)',
    // nothing to close, or the bracket would be empty or end in an operator
    '': '',
    '5': '5',
    '(5)': '(5)',
    '(': '(',
    '(5+': '(5+',
    '(-': '(-',
  }, editor.appendCloseBracket);

  group('+/- then a power squares the bracket: (-5)² = 25', () {
    List<InputToken> press(List<EditResult Function(List<InputToken>)> keys) {
      var tokens = <InputToken>[];
      for (final key in keys) {
        tokens = key(tokens).tokens;
      }
      return tokens;
    }

    EditResult digit(List<InputToken> t, String d) => editor.appendDigit(t, d);
    EditResult square(List<InputToken> t) => editor.appendSuperscript(t, '2');

    test('( - 5 ) Ctrl+2', () {
      final tokens = press([
        editor.appendOpenBracket,
        (t) => editor.appendOperator(t, CalcOperator.subtract),
        (t) => digit(t, '5'),
        editor.appendCloseBracket,
        square,
      ]);
      expect(render(tokens), '(-5)²');
    });

    test('5 +/- Ctrl+2', () {
      final tokens = press([(t) => digit(t, '5'), editor.toggleSign, square]);
      expect(render(tokens), '(-5)²');
    });

    test('a digit after a +/- number gets ×', () {
      final tokens = press([(t) => digit(t, '5'), editor.toggleSign]);
      expect(render(editor.appendDigit(tokens, '6').tokens), '(-5)×6');
    });
  });

  group('superscript (Ctrl+digit)', () {
    table('2', {
      '5': '5²',
      '5²': '5²²',
      '5.': '5.²',
      '10': '10²',
      '-5': '-5²',
      '(2+3)': '(2+3)²',
      '(2+3)²': '(2+3)²²',
      '9.9×10¹': '9.9×10¹²',
      '2+5': '2+5²',
      // no number or ) to raise
      '': '',
      '5+': '5+',
      '(': '(',
      '-': '-',
      '50%': '50%',
    }, (tokens) => editor.appendSuperscript(tokens, '2'));

    table('-', {
      '5': '5⁻',
      '(2+3)': '(2+3)⁻',
      '-5': '-5⁻',
      // only as the first character of the power
      '5²': '5²',
      '5⁻': '5⁻',
      '5⁻²': '5⁻²',
      // no number or ) to raise
      '': '',
      '5+': '5+',
      '-': '-',
    }, (tokens) => editor.appendSuperscript(tokens, '-'));

    table('2 after ⁻', {
      '5⁻': '5⁻²',
      '(2+3)⁻': '(2+3)⁻²',
    }, (tokens) => editor.appendSuperscript(tokens, '2'));

    group('an unfinished power (only ⁻) takes nothing else', () {
      for (final (name, edit)
          in <(String, EditResult Function(List<InputToken>))>[
            ('digit', (t) => editor.appendDigit(t, '5')),
            ('.', editor.appendDecimalPoint),
            ('(', editor.appendOpenBracket),
            (')', editor.appendCloseBracket),
            ('%', editor.appendPercent),
            ('×', (t) => editor.appendOperator(t, CalcOperator.multiply)),
          ]) {
        test(name, () {
          for (final start in ['5⁻', '(5⁻', '(2+3)⁻']) {
            expect(render(edit(read(start)).tokens), start, reason: start);
          }
        });
      }

      test('backspace removes the ⁻', () {
        expect(render(editor.backspace(read('5⁻'))), '5');
      });

      test('= leaves it for the engine to report', () {
        expect(render(editor.closeBrackets(read('(5⁻'))), '(5⁻');
        expect(editor.endsWithValue(read('5⁻')), isFalse);
      });
    });

    test('Ctrl+0 then digits builds a multi-digit power', () {
      var tokens = read('2');
      for (final digit in ['1', '0']) {
        tokens = editor.appendSuperscript(tokens, digit).tokens;
      }
      expect(render(tokens), '2¹⁰');
    });
  });

  table('toggle sign', {
    // 0 stays 0: no "-" on the empty display, no "-0"
    '': '',
    '0': '0',
    '5+0': '5+0',
    // +/- adds its sign in brackets and removes either form
    '42': '(-42)',
    '(-42)': '42',
    '-42': '42',
    '5.25': '(-5.25)',
    '(-5.25)': '5.25',
    '0.': '(-0.)',
    '2×2': '2×(-2)',
    '2×(-2)': '2×2',
    '2×-2': '2×2',
    '(-2)×2': '(-2)×(-2)',
    '-2×2': '-2×(-2)',
    '5+3': '5+(-3)',
    '5-3': '5-(-3)',
    '5-(-3)': '5-3',
    '5--3': '5-3',
    '5²': '(-5²)',
    // not while a power is still being typed
    '5⁻': '5⁻',
    '2×5⁻': '2×5⁻',
    '9.9×10¹⁷': '9.9×(-10¹⁷)',
    // ignored with no number to flip (iPhone); a typed "-" is removed
    '2×': '2×',
    '(': '(',
    '2×(': '2×(',
    '2^': '2^',
    '-': '',
    '2×-': '2×',
    '2×(-': '2×(',
    // flips the number the percent applies to
    '50%': '(-50)%',
    '(-50)%': '50%',
    '-50%': '50%',
    '2+50%%': '2+(-50)%%',
    // a bracket's sign is not toggled
    '(2+3)': '(2+3)',
    '(2+3)%': '(2+3)%',
  }, editor.toggleSign);

  group('negate a previous result', () {
    for (final (result, expected) in [
      ('8', '(-8)'),
      ('-8', '8'),
      ('9.9×10¹⁷', '(-9.9)×10¹⁷'),
      ('-9.9×10¹⁷', '9.9×10¹⁷'),
      ('1.2×10⁻⁷', '(-1.2)×10⁻⁷'),
      ('0', '0'),
    ]) {
      test('"$result" -> "$expected"', () {
        final edit = editor.negateResult(reader.readResult(result)!);
        expect(render(edit.tokens), expected);
      });
    }
  });

  group('continue a previous result (a key on empty input)', () {
    EditResult continueWith(
      String result,
      EditResult Function(List<InputToken>) key,
    ) => editor.continueResult(reader.readResult(result)!, key);

    test('an operator appends to the result', () {
      for (final (result, expected) in [
        ('42', '42+'),
        ('-42', '-42+'),
        ('9.99999998×10¹⁷', '9.99999998×10¹⁷+'),
        ('-1.2×10⁻⁷', '-1.2×10⁻⁷+'),
        ('0', '0+'),
      ]) {
        final edit = continueWith(
          result,
          (t) => editor.appendOperator(t, CalcOperator.add),
        );
        expect(render(edit.tokens), expected, reason: result);
      }
      final minus = continueWith(
        '42',
        (t) => editor.appendOperator(t, CalcOperator.subtract),
      );
      expect(render(minus.tokens), '42-');
    });

    test('% follows the typing rule on the result', () {
      for (final (result, expected) in [
        ('8', '8%'),
        ('-8', '-8%'),
        ('1,234.5', '1234.5%'),
        ('9.9×10¹⁷', '9.9×10¹⁷%'),
      ]) {
        final edit = continueWith(result, editor.appendPercent);
        expect(render(edit.tokens), expected, reason: result);
      }
    });

    test('+/- negates the whole result; 0 stays (input empty)', () {
      expect(render(continueWith('8', editor.negateResult).tokens), '(-8)');
      expect(render(continueWith('0', editor.negateResult).tokens), '');
    });

    test('a key that does nothing to the result leaves the input empty', () {
      // ")" with nothing open does nothing, so the result is not taken.
      expect(render(continueWith('5', editor.appendCloseBracket).tokens), '');
    });
  });

  table('percent', {
    '': '',
    '50': '50%',
    '50.': '50.%',
    '-5': '-5%',
    '50%': '50%%',
    '(2+3)': '(2+3)%',
    // after a power too, as in GNOME Calculator
    '5²': '5²%',
    '9.9×10¹⁷': '9.9×10¹⁷%',
    '(2+3)²': '(2+3)²%',
    // not while the power is unfinished
    '5⁻': '5⁻',
    '(2+3)⁻': '(2+3)⁻',
    // no value to apply to
    '5+': '5+',
    '(': '(',
    '-': '-',
    '5×-': '5×-',
  }, editor.appendPercent);

  group('backspace', () {
    final cases = {
      '': '',
      '123': '12',
      '5+12': '5+1',
      '5+': '5',
      '50%': '50',
      '50%%': '50%',
      '5.': '5',
      '0.': '0',
      '-56': '-5',
      '-5.': '-5',
      '-5': '',
      '2×-5': '2×',
      '-': '',
      '5×-': '5×',
      '(': '',
      '2×(': '2×',
      '(2+3)': '(2+3',
      // power digits first
      '5²³': '5²',
      '5²': '5',
      '-5²': '-5',
      '(2+3)²': '(2+3)',
      '1.2×10⁻⁷': '1.2×10',
      '1.2×10⁻¹⁷': '1.2×10⁻¹',
    };
    cases.forEach((start, expected) {
      test('"$start" -> "$expected"', () {
        expect(render(editor.backspace(read(start))), expected);
      });
    });

    List<String> steps(String start) {
      final result = [start];
      var tokens = read(start);
      while (tokens.isNotEmpty) {
        tokens = editor.backspace(tokens);
        result.add(render(tokens));
      }
      return result;
    }

    test('a scientific result to empty, one character at a time', () {
      expect(steps('9.9×10¹⁷'), [
        '9.9×10¹⁷',
        '9.9×10¹',
        '9.9×10',
        '9.9×1',
        '9.9×',
        '9.9',
        '9.',
        '9',
        '',
      ]);
    });

    test('a negated power goes back one character at a time', () {
      expect(steps('2×-10¹⁷'), [
        '2×-10¹⁷',
        '2×-10¹',
        '2×-10',
        '2×-1',
        '2×',
        '2',
        '',
      ]);
    });
  });

  group('close brackets on =', () {
    final cases = {
      '': '',
      '5': '5',
      '(5': '(5)',
      '2×(3+(4': '2×(3+(4))',
      '(5)%': '(5)%',
      '(-5': '(-5)',
      '(5²': '(5²)',
      // unfinished input is left for the engine to report
      '(5+': '(5+',
      '(': '(',
      '(-': '(-',
    };
    cases.forEach((start, expected) {
      test('"$start" -> "$expected"', () {
        expect(render(editor.closeBrackets(read(start))), expected);
      });
    });
  });

  test('reports keys it ignores or that replace input (dropped)', () {
    expect(editor.appendDigit(read('5'), '3').dropped, isFalse);
    expect(editor.appendOperator(read('5'), CalcOperator.add).dropped, isFalse);
    expect(
      editor.appendOperator(read('5+'), CalcOperator.multiply).dropped,
      isTrue,
    );
    expect(
      editor.appendOperator(read('5×-'), CalcOperator.add).dropped,
      isTrue,
    );
    expect(editor.appendCloseBracket(read('7')).dropped, isTrue);
    expect(editor.appendDecimalPoint(read('5.5')).dropped, isTrue);
    expect(editor.appendDigit(read('5²'), '3').dropped, isTrue);
  });

  group('limits', () {
    test('15 digits are allowed, the 16th is refused', () {
      final fifteen = editor.appendDigit(read('1' * 14), '1');
      expect(fifteen.error, isNull);
      expect(render(fifteen.tokens), '1' * 15);

      final sixteen = editor.appendDigit(fifteen.tokens, '1');
      expect(sixteen.error, InputLimitError.maxDigits);
      expect(sixteen.tokens, fifteen.tokens);
    });

    test('the decimal point and the power do not count as digits', () {
      expect(editor.appendDecimalPoint(read('1' * 15)).error, isNull);
      expect(editor.appendSuperscript(read('1' * 15), '9').error, isNull);
    });

    test('digit limit applies per number', () {
      expect(editor.appendDigit(read('${'1' * 15}+'), '1').error, isNull);
      expect(
        editor.appendDigit(read('2×-${'1' * 15}'), '1').error,
        InputLimitError.maxDigits,
      );
      // after a closed bracket a digit starts a new number: (-111…)×1
      expect(editor.appendDigit(read('(-${'1' * 15})'), '1').error, isNull);
    });

    test('20 operations are allowed, the 21st is refused', () {
      var tokens = <InputToken>[];
      for (var i = 0; i < 20; i++) {
        tokens = editor.appendDigit(tokens, '1').tokens;
        tokens = editor.appendOperator(tokens, CalcOperator.add).tokens;
      }
      expect(editor.countOperations(tokens), 20);

      tokens = editor.appendDigit(tokens, '1').tokens;
      for (final over in [
        editor.appendOperator(tokens, CalcOperator.add),
        editor.appendPercent(tokens),
        editor.appendSuperscript(tokens, '2'),
        editor.appendOpenBracket(tokens), // adds ×
      ]) {
        expect(over.error, InputLimitError.maxOperations);
        expect(over.tokens, tokens);
      }
    });

    test('replacing an operator does not count as a new operation', () {
      final tokens = read('${'1+' * 19}1×');
      expect(editor.countOperations(tokens), 20);
      expect(editor.appendOperator(tokens, CalcOperator.add).error, isNull);
    });

    test('a number started after % or ) counts the × it adds', () {
      final tokens = read('${'1+' * 19}50%');
      expect(editor.countOperations(tokens), 20);
      expect(
        editor.appendDigit(tokens, '5').error,
        InputLimitError.maxOperations,
      );
    });

    test('operations: operators, percents and powers count', () {
      expect(editor.countOperations(read('')), 0);
      expect(editor.countOperations(read('-5')), 0);
      expect(editor.countOperations(read('(5)')), 0);
      expect(editor.countOperations(read('5²')), 1);
      expect(editor.countOperations(read('5²³')), 1);
      expect(editor.countOperations(read('(2+3)²')), 2);
      expect(editor.countOperations(read('2^3')), 1);
      expect(editor.countOperations(read('9.9×10¹⁷')), 2);
      expect(editor.countOperations(read('5×10')), 1);
      expect(editor.countOperations(read('5--3')), 1);
      expect(editor.countOperations(read('200+10%%')), 3);
    });

    test('more than 100 characters is refused', () {
      const custom = ExpressionEditor(
        renderer: ExpressionRenderer(),
        limits: InputLimits(maxDigits: 200),
      );
      final tokens = read('1' * 100);
      final over = custom.appendDigit(tokens, '2');
      expect(over.error, InputLimitError.maxCharacters);
      expect(over.tokens, tokens);
    });

    test('characters are checked before operations and digits', () {
      expect(
        editor.appendDigit(read('1' * 100), '2').error,
        InputLimitError.maxCharacters,
      );
    });

    test('toggling a sign can hit the character limit', () {
      const custom = ExpressionEditor(
        renderer: ExpressionRenderer(),
        limits: InputLimits(maxCharacters: 5),
      );
      expect(custom.toggleSign(read('12')).error, isNull); // "(-12)": 5
      expect(
        custom.toggleSign(read('123')).error,
        InputLimitError.maxCharacters,
      );
    });
  });

  group('any key sequence (seeded random walk)', () {
    final engine = CalcEngine();
    final previousResult = reader.readResult('9.9×10¹⁷');
    final actions = <String, EditResult Function(List<InputToken>)>{
      for (final digit in '0123456789'.split(''))
        digit: (t) => editor.appendDigit(t, digit),
      '.': editor.appendDecimalPoint,
      for (final operator in CalcOperator.values)
        operator.displaySymbol: (t) => t.isEmpty
            ? editor.continueResult(
                previousResult!,
                (r) => editor.appendOperator(r, operator),
              )
            : editor.appendOperator(t, operator),
      '(': editor.appendOpenBracket,
      ')': editor.appendCloseBracket,
      for (final char in ['0', '2', '7', '-'])
        'Ctrl+$char': (t) => editor.appendSuperscript(t, char),
      '±': editor.toggleSign,
      '%': editor.appendPercent,
      '⌫': (t) => EditResult(editor.backspace(t)),
    };
    final keys = actions.keys.toList();

    for (var seed = 0; seed < 50; seed++) {
      test('seed $seed', () {
        final random = Random(seed);
        var tokens = <InputToken>[];
        final pressed = <String>[];

        for (var step = 0; step < 200; step++) {
          final key = keys[random.nextInt(keys.length)];
          pressed.add(key);
          tokens = actions[key]!(tokens).tokens;
          final text = render(tokens);
          final reason = 'keys: ${pressed.join(' ')} -> "$text"';

          // The display text reads back into the same tokens.
          expect(read(text), tokens, reason: reason);
          // Limits are never exceeded.
          expect(editor.checkLimits(tokens), isNull, reason: reason);
          // Input ending in a value always evaluates once its brackets are
          // closed (the result may be NaN or infinite).
          if (editor.endsWithValue(tokens)) {
            final closed = editor.closeBrackets(tokens);
            expect(
              () => engine.evaluate(closed),
              returnsNormally,
              reason: '$reason, evaluated "${render(closed)}"',
            );
          }
        }
      });
    }
  });
}
