/// Pure Dart calculator engine for Calculator Disguise Mode.
class CalculatorEngine {
  String _display = '0';
  double? _accumulator;
  String? _pendingOp;
  bool _shouldResetDisplay = false;
  String _rawDigitBuffer = '';

  String get display => _display;
  String get rawDigitBuffer => _rawDigitBuffer;

  void inputDigit(String digit) {
    _rawDigitBuffer += digit;
    if (_shouldResetDisplay || _display == '0') {
      _display = digit;
      _shouldResetDisplay = false;
    } else {
      _display += digit;
    }
  }

  void inputDecimal() {
    _rawDigitBuffer = '';
    if (_shouldResetDisplay) {
      _display = '0.';
      _shouldResetDisplay = false;
      return;
    }
    if (!_display.contains('.')) {
      _display += '.';
    }
  }

  void toggleSign() {
    _rawDigitBuffer = '';
    if (_display == '0' || _display == 'Error') return;
    if (_display.startsWith('-')) {
      _display = _display.substring(1);
    } else {
      _display = '-$_display';
    }
  }

  void percentage() {
    _rawDigitBuffer = '';
    final val = double.tryParse(_display);
    if (val == null) return;
    _display = _formatNumber(val / 100.0);
  }

  void setOperator(String op) {
    _rawDigitBuffer = '';
    final current = double.tryParse(_display);
    if (current == null) return;
    if (_accumulator != null && _pendingOp != null && !_shouldResetDisplay) {
      _accumulator = _apply(_accumulator!, current, _pendingOp!);
      _display = _accumulator == null ? 'Error' : _formatNumber(_accumulator!);
    } else {
      _accumulator = current;
    }
    _pendingOp = op;
    _shouldResetDisplay = true;
  }

  /// Evaluates pending operation and returns the candidate PIN buffer
  /// (if user typed a pure digit sequence before pressing `=`).
  String evaluate() {
    final pinCandidate = _rawDigitBuffer;
    _rawDigitBuffer = '';

    final current = double.tryParse(_display);
    if (_accumulator != null && _pendingOp != null && current != null) {
      final result = _apply(_accumulator!, current, _pendingOp!);
      _display = result == null ? 'Error' : _formatNumber(result);
      _accumulator = null;
      _pendingOp = null;
      _shouldResetDisplay = true;
    }
    return pinCandidate;
  }

  void clear() {
    _display = '0';
    _accumulator = null;
    _pendingOp = null;
    _shouldResetDisplay = false;
    _rawDigitBuffer = '';
  }

  double? _apply(double a, double b, String op) {
    return switch (op) {
      '+' => a + b,
      '-' => a - b,
      '×' => a * b,
      '÷' => b == 0 ? null : a / b,
      _ => b,
    };
  }

  String _formatNumber(double value) {
    if (value.isNaN || value.isInfinite) return 'Error';
    if (value == value.roundToDouble()) {
      return value.toInt().toString();
    }
    return value
        .toStringAsFixed(8)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }
}
