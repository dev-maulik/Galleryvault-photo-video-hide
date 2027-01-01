import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../authentication/presentation/auth_providers.dart';
import '../../intruder_detection/data/intruder_service.dart';
import '../domain/calculator_engine.dart';

/// Functional Calculator Disguise screen.
/// Entering the 6-digit primary or decoy PIN and pressing `=` unlocks the vault.
class CalculatorDisguiseScreen extends ConsumerStatefulWidget {
  const CalculatorDisguiseScreen({super.key});

  @override
  ConsumerState<CalculatorDisguiseScreen> createState() =>
      _CalculatorDisguiseScreenState();
}

class _CalculatorDisguiseScreenState
    extends ConsumerState<CalculatorDisguiseScreen> {
  final CalculatorEngine _engine = CalculatorEngine();

  void _onButton(String label) async {
    if (RegExp(r'^[0-9]$').hasMatch(label)) {
      setState(() => _engine.inputDigit(label));
      return;
    }
    switch (label) {
      case 'C':
        setState(() => _engine.clear());
      case '+/-':
        setState(() => _engine.toggleSign());
      case '%':
        setState(() => _engine.percentage());
      case '.':
        setState(() => _engine.inputDecimal());
      case '+':
      case '-':
      case '×':
      case '÷':
        setState(() => _engine.setOperator(label));
      case '=':
        final candidate = _engine.evaluate();
        setState(() {});
        if (candidate.length == AppConstants.pinLength) {
          final ok = await ref
              .read(authProvider.notifier)
              .verifyAndUnlock(candidate);
          if (!ok) {
            final attempts = ref.read(authProvider).failedAttempts;
            await ref
                .read(intruderServiceProvider)
                .captureIfTriggered(attempts);
          }
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final buttons = [
      ['C', '+/-', '%', '÷'],
      ['7', '8', '9', '×'],
      ['4', '5', '6', '-'],
      ['1', '2', '3', '+'],
      ['0', '.', '='],
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Calculator'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                alignment: Alignment.bottomRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.bottomRight,
                  child: Text(
                    _engine.display,
                    style: theme.textTheme.displayLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                      fontSize: 64,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
              child: Column(
                children: buttons.map((row) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: row.map((label) {
                        final isZero = label == '0';
                        final isOp = ['÷', '×', '-', '+', '='].contains(label);
                        final isTop = ['C', '+/-', '%'].contains(label);
                        return Expanded(
                          flex: isZero ? 2 : 1,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            child: SizedBox(
                              height: 68,
                              child: FilledButton(
                                onPressed: () => _onButton(label),
                                style: FilledButton.styleFrom(
                                  backgroundColor: isOp
                                      ? AppColors.primaryPurple
                                      : isTop
                                          ? theme.colorScheme
                                              .surfaceContainerHighest
                                          : theme.cardTheme.color,
                                  foregroundColor: isOp
                                      ? Colors.white
                                      : theme.colorScheme.onSurface,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                ),
                                child: Text(
                                  label,
                                  style: const TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
