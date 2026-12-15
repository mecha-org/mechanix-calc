import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mechanix_calculator/core/utils/constant.dart';
import 'package:mechanix_calculator/features/calculator/bloc/calculator_bloc.dart';
import 'package:mechanix_calculator/features/calculator/bloc/calculator_event.dart';
import 'package:mechanix_calculator/features/calculator/presentation/screens/calculator_screen.dart';
import 'package:mechanix_calculator/features/calculator/presentation/widgets/button_grid.dart';
import 'package:mechanix_calculator/features/calculator/presentation/widgets/display_panel.dart';
import 'package:widgets/widgets.dart';

void main() {
  group('CalculatorScreen', () {
    late CalculatorBloc bloc;

    setUp(() {
      bloc = CalculatorBloc();
    });

    tearDown(() async {
      await bloc.close();
    });

    Widget createScreen() {
      return MaterialApp(
        home: BlocProvider<CalculatorBloc>.value(
          value: bloc,
          child: const CalculatorScreen(),
        ),
      );
    }

    Future<void> performCalculation(
      WidgetTester tester, {
      required String firstNumber,
      required String operator,
      required String secondNumber,
    }) async {
      bloc.add(CalculateResult('$firstNumber$operator$secondNumber'));
      await tester.pumpAndSettle();
    }

    Finder getHistoryButton() {
      return find.byKey(const Key('history_button'));
    }

    // The bloc is created in setUp (outside the test's fake-async zone), so
    // a calculation result can land after pumpAndSettle returns, leaving the
    // history button disabled. Wait for history to exist, rebuild, then open.
    Future<void> openHistory(WidgetTester tester) async {
      await tester.runAsync(() async {
        for (var i = 0; i < 100 && bloc.state.history.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      expect(bloc.state.history, isNotEmpty);
      await tester.pumpAndSettle();

      final onPressed = tester
          .widget<MechanixIconButton>(getHistoryButton())
          .onPressed;
      expect(onPressed, isNotNull, reason: 'history button still disabled');
      onPressed!();
      await tester.pumpAndSettle();
      expect(find.byType(HistoryOverlay), findsOneWidget);
    }

    testWidgets('renders all initial UI components properly', (tester) async {
      await tester.pumpWidget(createScreen());

      expect(find.byType(Scaffold), findsOneWidget);
      expect(find.byType(MechanixAppBar), findsOneWidget);
      expect(find.byType(DisplayPanel), findsOneWidget);
      expect(find.byType(ButtonGrid), findsOneWidget);
      expect(find.byType(KeyboardListener), findsOneWidget);
      expect(find.byIcon(Icons.history), findsOneWidget);
    });

    testWidgets('History button is disabled when history is empty', (
      tester,
    ) async {
      await tester.pumpWidget(createScreen());

      expect(bloc.state.history, isEmpty);

      final historyButton = getHistoryButton();
      expect(historyButton, findsOneWidget);

      await tester.tap(historyButton);
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.close), findsNothing);
      expect(find.byType(HistoryOverlay), findsNothing);
    });

    testWidgets('History button open history', (tester) async {
      await tester.pumpWidget(createScreen());

      await performCalculation(
        tester,
        firstNumber: '5',
        operator: '+',
        secondNumber: '3',
      );

      expect(bloc.state.history, isNotEmpty);

      // Open history.
      await tester.tap(getHistoryButton());
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.history), findsOneWidget);
      expect(find.byIcon(Icons.close), findsNothing);
    });

    testWidgets('Tapping on DisplayPanel dismisses history when open', (
      tester,
    ) async {
      await tester.pumpWidget(createScreen());

      await performCalculation(
        tester,
        firstNumber: '10',
        operator: '×',
        secondNumber: '2',
      );

      // Open history
      await tester.tap(getHistoryButton());
      await tester.pumpAndSettle();

      // Tap on the DisplayPanel area
      final displayPanel = find.byType(DisplayPanel);
      await tester.tap(displayPanel);
      await tester.pumpAndSettle();

      // History should be dismissed
      expect(find.byType(HistoryOverlay), findsNothing);
      expect(find.byIcon(Icons.close), findsNothing);
    });

    testWidgets('PointerDown on ButtonGrid closes open history', (
      tester,
    ) async {
      await tester.pumpWidget(createScreen());

      await performCalculation(
        tester,
        firstNumber: '4',
        operator: '+',
        secondNumber: '6',
      );

      // Open history
      await tester.tap(getHistoryButton());
      await tester.pumpAndSettle();

      // Pointer down on ButtonGrid
      final buttonGrid = find.byType(ButtonGrid);
      await tester.tapAt(tester.getCenter(buttonGrid));
      await tester.pumpAndSettle();

      expect(find.byType(HistoryOverlay), findsNothing);
    });

    testWidgets(
      'ButtonGrid PointerDown when history is closed does not error',
      (tester) async {
        await tester.pumpWidget(createScreen());

        final buttonGrid = find.byType(ButtonGrid);
        await tester.tapAt(tester.getCenter(buttonGrid));
        await tester.pumpAndSettle();

        expect(find.byType(HistoryOverlay), findsNothing);
      },
    );

    testWidgets('toggle sign toggles previous calculation result', (
      tester,
    ) async {
      await tester.pumpWidget(createScreen());

      await performCalculation(
        tester,
        firstNumber: '5',
        operator: '+',
        secondNumber: '3',
      );

      expect(bloc.state.result, '8');

      await tester.tap(find.widgetWithText(MechanixButton, '+/-'));
      await tester.pumpAndSettle();

      expect(find.text('(-8)'), findsOneWidget);
    });

    testWidgets('toggle sign clears fatal error', (tester) async {
      await tester.pumpWidget(createScreen());

      await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit0);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(bloc.state.errorMessage, invalidOperationsErrorMessage);

      await tester.tap(find.widgetWithText(MechanixButton, '+/-'));
      await tester.pumpAndSettle();

      expect(find.text(invalidOperationsErrorMessage), findsNothing);
    });

    testWidgets('operator clears fatal error and starts new expression', (
      tester,
    ) async {
      await tester.pumpWidget(createScreen());

      await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit0);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(bloc.state.errorMessage, invalidOperationsErrorMessage);

      await tester.tap(find.widgetWithText(MechanixButton, '+'));
      await tester.pumpAndSettle();

      expect(find.text(invalidOperationsErrorMessage), findsNothing);
    });

    testWidgets('minus after fatal error clears it and starts a negative', (
      tester,
    ) async {
      await tester.pumpWidget(createScreen());

      await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit0);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(MechanixButton, '-'));
      await tester.pumpAndSettle();

      // Checked on screen, like 'toggle sign clears fatal error': the bloc
      // lives outside the test's fake-async zone, so its state lags here.
      expect(find.text(invalidOperationsErrorMessage), findsNothing);
      expect(
        find.descendant(
          of: find.byType(DisplayPanel),
          matching: find.text('-'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('an operator at start continues the 0: × 5 gives 0×5', (
      tester,
    ) async {
      await tester.pumpWidget(createScreen());

      await tester.tap(find.widgetWithText(MechanixButton, '×'));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
      await tester.pump();

      expect(
        find.descendant(
          of: find.byType(DisplayPanel),
          matching: find.text('0×5'),
        ),
        findsOneWidget,
      );
    });

    group('Keyboard shortcuts and events', () {
      testWidgets('handles KeyDown for digits and operators', (tester) async {
        await tester.pumpWidget(createScreen());

        // Press '5'
        await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
        await tester.pumpAndSettle();
        expect(find.text('5').first, findsOneWidget);

        // Press '+'
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.equal);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();
        expect(find.text('5+').first, findsOneWidget);

        // Press '3'
        await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
        await tester.pumpAndSettle();
        expect(find.text('5+3').first, findsOneWidget);

        // Press Enter
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(bloc.state.result, '8');
      });

      for (final calcKey in [
        LogicalKeyboardKey.equal,
        LogicalKeyboardKey.enter,
        LogicalKeyboardKey.numpadEnter,
        LogicalKeyboardKey.numpadEqual,
      ]) {
        testWidgets('${calcKey.keyLabel} key calculates the result', (
          tester,
        ) async {
          await tester.pumpWidget(createScreen());

          await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
          await tester.sendKeyEvent(LogicalKeyboardKey.numpadAdd);
          await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
          await tester.sendKeyEvent(calcKey);
          await tester.pumpAndSettle();

          expect(bloc.state.result, '5');
        });
      }

      testWidgets('handles backspace key', (tester) async {
        await tester.pumpWidget(createScreen());

        await tester.sendKeyEvent(LogicalKeyboardKey.digit9);
        await tester.sendKeyEvent(LogicalKeyboardKey.digit8);
        await tester.pumpAndSettle();
        expect(find.text('98').first, findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        await tester.pumpAndSettle();
        expect(find.text('9').first, findsOneWidget);
      });

      testWidgets('Escape key closes history when open', (tester) async {
        await tester.pumpWidget(createScreen());

        await performCalculation(
          tester,
          firstNumber: '2',
          operator: '+',
          secondNumber: '2',
        );

        // Open history
        await tester.tap(getHistoryButton());
        await tester.pumpAndSettle();

        // Send Escape key
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();

        expect(find.byType(HistoryOverlay), findsNothing);
        expect(find.byIcon(Icons.close), findsNothing);
      });

      for (final entry in {
        'digit': LogicalKeyboardKey.digit7,
        'operator': LogicalKeyboardKey.numpadAdd,
        'backspace': LogicalKeyboardKey.backspace,
      }.entries) {
        testWidgets('typing a ${entry.key} key closes history when open', (
          tester,
        ) async {
          await tester.pumpWidget(createScreen());

          await performCalculation(
            tester,
            firstNumber: '2',
            operator: '+',
            secondNumber: '2',
          );

          await openHistory(tester);

          await tester.sendKeyEvent(entry.value);
          await tester.pumpAndSettle();

          expect(find.byType(HistoryOverlay), findsNothing);
        });
      }

      testWidgets('digit typed with history open is also entered', (
        tester,
      ) async {
        await tester.pumpWidget(createScreen());

        await performCalculation(
          tester,
          firstNumber: '2',
          operator: '+',
          secondNumber: '2',
        );

        await openHistory(tester);

        await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
        await tester.pumpAndSettle();

        expect(find.byType(HistoryOverlay), findsNothing);
        expect(find.text('7').first, findsOneWidget);
      });

      testWidgets('backspacing a reused scientific result to empty shows 0', (
        tester,
      ) async {
        await tester.pumpWidget(createScreen());

        bloc.add(const CalculateResult('999999999×999999999'));
        await tester.runAsync(() async {
          for (var i = 0; i < 100 && bloc.state.history.isEmpty; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
        });
        await tester.pumpAndSettle();
        expect(bloc.state.result, '9.99999998×10¹⁷');

        // 9.99999998×10¹⁷+9, then backspace one character at a time.
        await tester.sendKeyEvent(LogicalKeyboardKey.numpadAdd);
        await tester.sendKeyEvent(LogicalKeyboardKey.digit9);
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace); // 9
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace); // +
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace); // ⁷
        await tester.pumpAndSettle();
        expect(
          find.textContaining('9.99999998×10', findRichText: true),
          findsOneWidget,
        );
        // "9.99999998×10¹" has 14 characters left.
        for (var i = 0; i < 14; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        }

        await tester.runAsync(() async {
          for (var i = 0; i < 100 && bloc.state.result != '0'; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
        });
        await tester.pumpAndSettle();

        expect(bloc.state.result, '0');
        expect(bloc.state.history, isNotEmpty);
        expect(
          find.textContaining('9.99999998×10', findRichText: true),
          findsNothing,
        );
      });

      testWidgets('Escape key clears calculation when history is closed', (
        tester,
      ) async {
        await tester.pumpWidget(createScreen());

        await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
        await tester.pumpAndSettle();
        expect(find.text('7').first, findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text('0').first, findsOneWidget);
      });

      testWidgets('Shift + Equal sends OperatorPressed(+)', (tester) async {
        await tester.pumpWidget(createScreen());

        await tester.sendKeyEvent(LogicalKeyboardKey.digit4);
        await tester.pumpAndSettle();
        expect(find.text('4').first, findsOneWidget);

        // Simulate Shift key down, Equal key down, then release
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.equal);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pumpAndSettle();

        expect(find.text('4+').first, findsOneWidget);
      });

      Future<String> resultAfterEnter(WidgetTester tester) async {
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.runAsync(() async {
          for (var i = 0; i < 100 && bloc.state.history.isEmpty; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
        });
        await tester.pumpAndSettle();
        return bloc.state.result;
      }

      Future<void> sendWith(
        WidgetTester tester,
        LogicalKeyboardKey modifier,
        LogicalKeyboardKey key,
      ) async {
        await tester.sendKeyDownEvent(modifier);
        await tester.sendKeyEvent(key);
        await tester.sendKeyUpEvent(modifier);
        await tester.pumpAndSettle();
      }

      testWidgets('Ctrl + digit adds a superscript power: 5² = 25', (
        tester,
      ) async {
        await tester.pumpWidget(createScreen());

        await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
        await sendWith(
          tester,
          LogicalKeyboardKey.controlLeft,
          LogicalKeyboardKey.digit2,
        );

        expect(await resultAfterEnter(tester), '25');
        expect(bloc.state.history.first.expression, '5²');
      });

      testWidgets('^ key: 2^10 = 1,024', (tester) async {
        await tester.pumpWidget(createScreen());

        await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
        await sendWith(
          tester,
          LogicalKeyboardKey.shiftLeft,
          LogicalKeyboardKey.digit6,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
        await tester.sendKeyEvent(LogicalKeyboardKey.digit0);

        expect(await resultAfterEnter(tester), '1,024');
      });

      testWidgets('negative power with ^ and +/-: 5^(-2) = 0.04', (
        tester,
      ) async {
        await tester.pumpWidget(createScreen());

        await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
        await sendWith(
          tester,
          LogicalKeyboardKey.shiftLeft,
          LogicalKeyboardKey.digit6,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
        await tester.tap(find.widgetWithText(MechanixButton, '+/-'));
        await tester.pumpAndSettle();

        expect(await resultAfterEnter(tester), '0.04');
        expect(bloc.state.history.first.expression, '5^(-2)');
      });

      testWidgets('negative superscript power: 5 Ctrl+- Ctrl+2 = 0.04', (
        tester,
      ) async {
        await tester.pumpWidget(createScreen());

        await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
        await sendWith(
          tester,
          LogicalKeyboardKey.controlLeft,
          LogicalKeyboardKey.minus,
        );
        await sendWith(
          tester,
          LogicalKeyboardKey.controlLeft,
          LogicalKeyboardKey.digit2,
        );

        expect(await resultAfterEnter(tester), '0.04');
        expect(bloc.state.history.first.expression, '5⁻²');
      });

      testWidgets('brackets: 2(3+4 = 2×(3+4) = 14', (tester) async {
        await tester.pumpWidget(createScreen());

        await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
        // The key simulator has no key code for the "(" or numpad "(" keys,
        // so "(" is typed as Shift+9 (all map to the same action, see
        // constant_test.dart).
        await sendWith(
          tester,
          LogicalKeyboardKey.shiftLeft,
          LogicalKeyboardKey.digit9,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
        await tester.sendKeyEvent(LogicalKeyboardKey.numpadAdd);
        await tester.sendKeyEvent(LogicalKeyboardKey.digit4);

        expect(await resultAfterEnter(tester), '14');
        expect(bloc.state.history.first.expression, '2×(3+4)');
      });

      testWidgets('Shift+9 and Shift+0 type brackets', (tester) async {
        await tester.pumpWidget(createScreen());

        await sendWith(
          tester,
          LogicalKeyboardKey.shiftLeft,
          LogicalKeyboardKey.digit9,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
        await tester.sendKeyEvent(LogicalKeyboardKey.numpadAdd);
        await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
        await sendWith(
          tester,
          LogicalKeyboardKey.shiftLeft,
          LogicalKeyboardKey.digit0,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.numpadMultiply);
        await tester.sendKeyEvent(LogicalKeyboardKey.digit3);

        expect(await resultAfterEnter(tester), '9');
        expect(bloc.state.history.first.expression, '(1+2)×3');
      });

      testWidgets('Ctrl, Alt and Meta with other keys type nothing', (
        tester,
      ) async {
        await tester.pumpWidget(createScreen());

        await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
        await sendWith(
          tester,
          LogicalKeyboardKey.controlLeft,
          LogicalKeyboardKey.numpadAdd,
        );
        await sendWith(
          tester,
          LogicalKeyboardKey.altLeft,
          LogicalKeyboardKey.digit5,
        );
        await sendWith(
          tester,
          LogicalKeyboardKey.metaLeft,
          LogicalKeyboardKey.digit5,
        );

        expect(await resultAfterEnter(tester), '7');
      });

      testWidgets('unmapped keys and non-KeyDown events are ignored safely', (
        tester,
      ) async {
        await tester.pumpWidget(createScreen());

        // Send KeyUpEvent directly
        await tester.sendKeyUpEvent(LogicalKeyboardKey.keyA);
        await tester.pumpAndSettle();
        expect(find.text('0').first, findsOneWidget);

        // Send unmapped KeyDownEvent (e.g. keyZ)
        await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
        await tester.pumpAndSettle();
        expect(find.text('0').first, findsOneWidget);
      });

      testWidgets(
        'tapping on-screen buttons updates UI and calculates result',
        (tester) async {
          await tester.pumpWidget(createScreen());

          // Tap '7'
          await tester.tap(find.widgetWithText(MechanixButton, '7'));
          await tester.pumpAndSettle();
          expect(find.text('7').first, findsOneWidget);

          // Tap '+'
          await tester.tap(find.widgetWithText(MechanixButton, '+'));
          await tester.pumpAndSettle();
          expect(find.text('7+').first, findsOneWidget);

          // Tap '8'
          await tester.tap(find.widgetWithText(MechanixButton, '8'));
          await tester.pumpAndSettle();
          expect(find.text('7+8').first, findsOneWidget);

          // Tap '='
          await tester.tap(find.widgetWithText(MechanixButton, '='));
          await tester.pumpAndSettle();

          expect(bloc.state.result, '15');
        },
      );

      testWidgets(
        'typing after error clears error message and starts a fresh expression',
        (tester) async {
          await tester.pumpWidget(createScreen());

          // Perform division by zero: 5 ÷ 0 =
          await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
          await tester.sendKeyEvent(LogicalKeyboardKey.slash);
          await tester.sendKeyEvent(LogicalKeyboardKey.digit0);
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();

          expect(bloc.state.errorMessage, invalidOperationsErrorMessage);

          // Type '9' after the error.
          await tester.sendKeyEvent(LogicalKeyboardKey.digit9);
          await tester.pumpAndSettle();

          expect(find.text(invalidOperationsErrorMessage), findsNothing);
          // Verify DisplayPanel shows '9' and not '0'
          expect(
            find.descendant(
              of: find.byType(DisplayPanel),
              matching: find.text('9'),
            ),
            findsOneWidget,
          );
          expect(
            find.descendant(
              of: find.byType(DisplayPanel),
              matching: find.text('0'),
            ),
            findsNothing,
          );

          // Type '8' to continue building the expression '98'
          await tester.sendKeyEvent(LogicalKeyboardKey.digit8);
          await tester.pumpAndSettle();
          expect(
            find.descendant(
              of: find.byType(DisplayPanel),
              matching: find.text('98'),
            ),
            findsOneWidget,
          );
        },
      );

      testWidgets('a 0 result is continued by -: 5-5=0, then 0-3 = -3', (
        tester,
      ) async {
        await tester.pumpWidget(createScreen());

        for (final key in ['5', '-', '5', '=', '-', '3']) {
          await tester.tap(find.widgetWithText(MechanixButton, key));
          await tester.pumpAndSettle();
        }
        expect(
          find.descendant(
            of: find.byType(DisplayPanel),
            matching: find.text('0-3'),
          ),
          findsOneWidget,
        );

        await tester.tap(find.widgetWithText(MechanixButton, '='));
        await tester.pumpAndSettle();
        expect(bloc.state.result, '-3');
      });

      testWidgets('- on the starting 0 starts a negative number: -3', (
        tester,
      ) async {
        await tester.pumpWidget(createScreen());

        for (final key in ['-', '3']) {
          await tester.tap(find.widgetWithText(MechanixButton, key));
          await tester.pumpAndSettle();
        }
        expect(
          find.descendant(
            of: find.byType(DisplayPanel),
            matching: find.text('-3'),
          ),
          findsOneWidget,
        );
      });

      testWidgets(
        'AC button clears 2-2=0 calculation and removes top expression from display',
        (tester) async {
          await tester.pumpWidget(createScreen());

          // 2 - 2 = 0
          await tester.tap(find.widgetWithText(MechanixButton, '2'));
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(MechanixButton, '-'));
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(MechanixButton, '2'));
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(MechanixButton, '='));
          await tester.pumpAndSettle();

          expect(bloc.state.result, '0');

          // Tap AC
          await tester.tap(find.widgetWithText(MechanixButton, 'AC'));
          await tester.pumpAndSettle();

          expect(find.text('2-2'), findsNothing);
          expect(
            find.descendant(
              of: find.byType(DisplayPanel),
              matching: find.text('0'),
            ),
            findsOneWidget,
          );
        },
      );

      testWidgets(
        'AC button clears active expression and resets display to 0',
        (tester) async {
          await tester.pumpWidget(createScreen());

          // Type 12.95 + 3
          await tester.tap(find.widgetWithText(MechanixButton, '1'));
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(MechanixButton, '+'));
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(MechanixButton, '3'));
          await tester.pumpAndSettle();

          expect(find.text('1+3'), findsOneWidget);

          // Tap AC
          await tester.tap(find.widgetWithText(MechanixButton, 'AC'));
          await tester.pumpAndSettle();

          expect(find.text('1+3'), findsNothing);
          expect(
            find.descendant(
              of: find.byType(DisplayPanel),
              matching: find.text('0'),
            ),
            findsOneWidget,
          );
        },
      );
    });

    group('Copy and paste', () {
      String? clipboard;

      // Stands in for the system clipboard.
      void mockClipboard(WidgetTester tester, [String? text]) {
        clipboard = text;
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          switch (call.method) {
            case 'Clipboard.setData':
              clipboard = (call.arguments as Map)['text'] as String?;
              return null;
            case 'Clipboard.getData':
              return clipboard == null ? null : {'text': clipboard};
            case 'Clipboard.hasStrings':
              return {'value': clipboard != null};
          }
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
      }

      Future<void> ctrl(WidgetTester tester, LogicalKeyboardKey key) async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(key);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
      }

      Finder onDisplay(String text) => find.descendant(
        of: find.byType(DisplayPanel),
        matching: find.text(text),
      );

      testWidgets('Ctrl+V pastes the clipboard as typed input', (tester) async {
        await tester.pumpWidget(createScreen());
        mockClipboard(tester, '12 * 3');

        await ctrl(tester, LogicalKeyboardKey.keyV);

        expect(onDisplay('12×3'), findsOneWidget);
      });

      testWidgets('Ctrl+V appends to the input being typed', (tester) async {
        await tester.pumpWidget(createScreen());
        mockClipboard(tester, '34');

        await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
        await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
        await ctrl(tester, LogicalKeyboardKey.keyV);

        expect(onDisplay('1234'), findsOneWidget);
      });

      testWidgets('pasting text that is not input leaves the input as is', (
        tester,
      ) async {
        await tester.pumpWidget(createScreen());
        mockClipboard(tester, 'abc');

        await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
        await ctrl(tester, LogicalKeyboardKey.keyV);

        expect(onDisplay('5'), findsOneWidget);
      });

      testWidgets('Ctrl+C copies the input being typed', (tester) async {
        await tester.pumpWidget(createScreen());
        mockClipboard(tester);

        await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
        await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
        await ctrl(tester, LogicalKeyboardKey.keyC);

        expect(clipboard, '12');
        expect(onDisplay('12'), findsOneWidget);
      });

      testWidgets('Ctrl+C copies × and ÷ as ASCII * and /', (tester) async {
        await tester.pumpWidget(createScreen());
        mockClipboard(tester, '8888*979999/2');

        await ctrl(tester, LogicalKeyboardKey.keyV);
        expect(onDisplay('8888×979999÷2'), findsOneWidget);

        await ctrl(tester, LogicalKeyboardKey.keyC);
        expect(clipboard, '8888*979999/2');
      });

      testWidgets('Ctrl+C on the start screen copies 0', (tester) async {
        await tester.pumpWidget(createScreen());
        mockClipboard(tester);

        await ctrl(tester, LogicalKeyboardKey.keyC);

        expect(clipboard, '0');
      });

      testWidgets('Ctrl+X does nothing (no cut)', (tester) async {
        await tester.pumpWidget(createScreen());
        mockClipboard(tester);

        await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
        await ctrl(tester, LogicalKeyboardKey.keyX);

        expect(clipboard, isNull);
        expect(onDisplay('7'), findsOneWidget);
      });

      testWidgets('long-press on the display shows Copy and Paste only', (
        tester,
      ) async {
        await tester.pumpWidget(createScreen());
        mockClipboard(tester);

        await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
        await tester.pump(); // show the typed "5" before looking for it
        await tester.longPress(onDisplay('5'));
        await tester.pumpAndSettle();

        expect(find.text('Cut'), findsNothing);
        expect(find.text('Copy'), findsOneWidget);
        expect(find.text('Paste'), findsOneWidget);

        await tester.tap(find.text('Copy'));
        await tester.pumpAndSettle();

        expect(clipboard, '5');
        expect(find.text('Copy'), findsNothing); // the menu closes
      });

      testWidgets('nothing typed: the menu has Copy and Paste', (tester) async {
        await tester.pumpWidget(createScreen());
        mockClipboard(tester);

        await tester.longPress(onDisplay('0'));
        await tester.pumpAndSettle();

        expect(find.text('Cut'), findsNothing);
        expect(find.text('Copy'), findsOneWidget);
        expect(find.text('Paste'), findsOneWidget);
      });

      testWidgets('long-press outside the main line shows no menu', (
        tester,
      ) async {
        await tester.pumpWidget(createScreen());
        mockClipboard(tester);

        // Top-left of the display: empty space, away from the "0".
        await tester.longPressAt(
          tester.getTopLeft(find.byType(DisplayPanel)) + const Offset(8, 8),
        );
        await tester.pumpAndSettle();

        expect(find.text('Copy'), findsNothing);
        expect(find.text('Paste'), findsNothing);
      });

      testWidgets('long-press anywhere on the main line opens the menu', (
        tester,
      ) async {
        await tester.pumpWidget(createScreen());
        mockClipboard(tester);

        // Far left of the line that shows "0", away from the "0" itself.
        final left = tester.getTopLeft(find.byType(DisplayPanel)).dx + 40;
        final line = tester.getCenter(onDisplay('0')).dy;
        await tester.longPressAt(Offset(left, line));
        await tester.pumpAndSettle();

        expect(find.text('Copy'), findsOneWidget);
        expect(find.text('Paste'), findsOneWidget);
      });

      testWidgets('right-click opens the menu; Paste pastes', (tester) async {
        await tester.pumpWidget(createScreen());
        mockClipboard(tester, '42');

        await tester.tap(onDisplay('0'), buttons: kSecondaryMouseButton);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Paste'));
        await tester.pumpAndSettle();

        expect(onDisplay('42'), findsOneWidget);
        expect(find.text('Paste'), findsNothing);
      });

      testWidgets('pressing a key closes the menu', (tester) async {
        await tester.pumpWidget(createScreen());
        mockClipboard(tester);

        await tester.longPress(onDisplay('0'));
        await tester.pumpAndSettle();
        expect(find.text('Paste'), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
        await tester.pumpAndSettle();

        expect(find.text('Paste'), findsNothing);
      });

      testWidgets('while Error is shown the menu offers only Paste', (
        tester,
      ) async {
        await tester.pumpWidget(createScreen());
        mockClipboard(tester);

        await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
        await tester.sendKeyEvent(LogicalKeyboardKey.slash);
        await tester.sendKeyEvent(LogicalKeyboardKey.digit0);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        // The bloc lives outside the test's fake-async zone (see
        // openHistory): wait for its Error, then rebuild.
        await tester.runAsync(() async {
          for (var i = 0;
              i < 100 &&
                  bloc.state.errorMessage != invalidOperationsErrorMessage;
              i++) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
        });
        await tester.pumpAndSettle();
        expect(onDisplay(invalidOperationsErrorMessage), findsOneWidget);

        await tester.longPress(onDisplay(invalidOperationsErrorMessage));
        await tester.pumpAndSettle();

        expect(find.text('Copy'), findsNothing);
        expect(find.text('Paste'), findsOneWidget);
      });
    });
  });
}
