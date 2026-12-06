import 'package:equatable/equatable.dart';

class HistoryItem extends Equatable {
  final String expression;
  final String result;
  final String displayResult; // pre-built, zero alloc during build()
  final String? errorMessage;

  const HistoryItem({
    required this.expression,
    required this.result,
    this.errorMessage,
  }) : displayResult = errorMessage ?? '= $result';

  @override
  List<Object?> get props => [expression, result];
}

class CalculatorState extends Equatable {
  final String expression;
  final String result;
  final String errorMessage;
  final List<HistoryItem> history;

  const CalculatorState({
    this.expression = '',
    this.result = '0',
    this.errorMessage = '',
    this.history = const [],
  });

  /// Nothing calculated since start or AC: the display shows the starting 0.
  bool get isInitial => expression.isEmpty;

  CalculatorState copyWith({
    String? expression,
    String? result,
    String? errorMessage,
    List<HistoryItem>? history,
  }) {
    return CalculatorState(
      expression: expression ?? this.expression,
      result: result ?? this.result,
      errorMessage: errorMessage ?? this.errorMessage,
      history: history ?? this.history,
    );
  }

  @override
  List<Object> get props => [
    expression,
    result,
    errorMessage,
    history,
  ];
}
