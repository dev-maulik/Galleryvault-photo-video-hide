import 'package:flutter_test/flutter_test.dart';
import 'package:gallery_vault_hiddenbox/features/calculator_disguise/domain/calculator_engine.dart';

void main() {
  test('CalculatorEngine performs basic arithmetic accurately', () {
    final calc = CalculatorEngine();

    calc.inputDigit('1');
    calc.inputDigit('2');
    calc.setOperator('+');
    calc.inputDigit('8');
    calc.evaluate();
    expect(calc.display, '20');

    calc.setOperator('×');
    calc.inputDigit('3');
    calc.evaluate();
    expect(calc.display, '60');

    calc.setOperator('÷');
    calc.inputDigit('0');
    calc.evaluate();
    expect(calc.display, 'Error');
  });

  test('CalculatorEngine returns 6-digit PIN candidate on equals', () {
    final calc = CalculatorEngine();
    for (final d in ['4', '8', '1', '5', '1', '6']) {
      calc.inputDigit(d);
    }
    final candidate = calc.evaluate();
    expect(candidate, '481516');
  });
}
