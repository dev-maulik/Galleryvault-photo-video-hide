import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/native_bridge_service.dart';
import '../../../core/theme/app_colors.dart';
import '../data/auth_repository.dart';
import 'auth_providers.dart';

enum PinScreenMode {
  unlock,
  create,
  confirm,
}

/// 6-digit PIN entry & creation keypad with biometric unlock,
/// progressive lockout countdown, and zero-backdoor recovery notice.
class PinLockScreen extends ConsumerStatefulWidget {
  const PinLockScreen({
    super.key,
    this.mode = PinScreenMode.unlock,
    this.onSuccess,
    this.onCancel,
    this.onTriggerIntruderCheck,
  });

  final PinScreenMode mode;
  final VoidCallback? onSuccess;
  final VoidCallback? onCancel;
  final ValueChanged<int>? onTriggerIntruderCheck;

  @override
  ConsumerState<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends ConsumerState<PinLockScreen> {
  String _pin = '';
  String? _firstPin;
  late PinScreenMode _mode;
  String? _errorText;
  bool _isBusy = false;
  Timer? _lockoutTimer;

  @override
  void initState() {
    super.initState();
    _mode = widget.mode;
    _startLockoutTicker();
    Future<void>.microtask(() {
      if (!mounted) return;
      final protect = ref.read(authProvider).config.screenshotProtection;
      if (protect) {
        ref.read(nativeBridgeServiceProvider).setSecureFlag(true);
      }
    });
  }

  @override
  void dispose() {
    _lockoutTimer?.cancel();
    super.dispose();
  }

  void _startLockoutTicker() {
    _lockoutTimer?.cancel();
    _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final auth = ref.read(authProvider);
      if (auth.isLockedOut) {
        setState(() {});
      }
    });
  }

  Future<void> _onDigit(String digit) async {
    if (_isBusy) return;
    final auth = ref.read(authProvider);
    if (_mode == PinScreenMode.unlock && auth.isLockedOut) return;

    if (_pin.length >= AppConstants.pinLength) return;
    setState(() {
      _pin += digit;
      _errorText = null;
    });

    if (_pin.length == AppConstants.pinLength) {
      await _submitPin();
    }
  }

  void _onBackspace() {
    if (_isBusy || _pin.isEmpty) return;
    setState(() {
      _pin = _pin.substring(0, _pin.length - 1);
      _errorText = null;
    });
  }

  Future<void> _submitPin() async {
    if (_mode == PinScreenMode.create) {
      setState(() {
        _firstPin = _pin;
        _pin = '';
        _mode = PinScreenMode.confirm;
      });
      return;
    }

    if (_mode == PinScreenMode.confirm) {
      if (_pin != _firstPin) {
        setState(() {
          _pin = '';
          _firstPin = null;
          _mode = PinScreenMode.create;
          _errorText = 'PINs did not match. Please try again.';
        });
        return;
      }
      setState(() => _isBusy = true);
      await ref.read(authProvider.notifier).setupPrimaryPin(_pin);
      if (!mounted) return;
      setState(() => _isBusy = false);
      widget.onSuccess?.call();
      return;
    }

    // Unlock mode
    setState(() => _isBusy = true);
    final ok = await ref.read(authProvider.notifier).verifyAndUnlock(_pin);
    if (!mounted) return;
    setState(() => _isBusy = false);

    if (ok) {
      widget.onSuccess?.call();
    } else {
      final attempts = ref.read(authProvider).failedAttempts;
      widget.onTriggerIntruderCheck?.call(attempts);
      setState(() {
        _pin = '';
        _errorText = 'Incorrect PIN ($attempts failed attempt${attempts == 1 ? '' : 's'})';
      });
    }
  }

  Future<void> _tryBiometrics() async {
    final ok = await ref.read(authProvider.notifier).unlockWithBiometrics();
    if (ok && mounted) {
      widget.onSuccess?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auth = ref.watch(authProvider);
    final isLockedOut = _mode == PinScreenMode.unlock && auth.isLockedOut;
    final remaining = auth.remainingLockout.inSeconds;

    final title = switch (_mode) {
      PinScreenMode.create => 'Create 6-Digit PIN',
      PinScreenMode.confirm => 'Confirm Your PIN',
      PinScreenMode.unlock => 'Enter Vault PIN',
    };

    final subtitle = switch (_mode) {
      PinScreenMode.create =>
        'Used to derive your AES-256 encryption key. Never stored in plaintext.',
      PinScreenMode.confirm => 'Re-enter your 6-digit PIN to confirm.',
      PinScreenMode.unlock => 'Unlock your encrypted private vault.',
    };

    return Scaffold(
      appBar: widget.onCancel != null
          ? AppBar(
              leading: IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: widget.onCancel,
              ),
            )
          : null,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            children: [
              const Spacer(),
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  gradient: AppColors.brandGradient,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(
                  Icons.lock_rounded,
                  color: Colors.white,
                  size: 30,
                ),
              ),
              const SizedBox(height: 18),
              Text(title, style: theme.textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: theme.textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),

              // 6-dot PIN indicator
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(AppConstants.pinLength, (i) {
                  final filled = i < _pin.length;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    width: filled ? 16 : 14,
                    height: filled ? 16 : 14,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: filled
                          ? AppColors.primaryPurple
                          : Colors.transparent,
                      border: Border.all(
                        color: filled
                            ? AppColors.primaryPurple
                            : theme.colorScheme.outline,
                        width: 2,
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 16),

              if (isLockedOut)
                Text(
                  'Too many failed attempts. Try again in ${remaining}s',
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                )
              else if (_errorText != null)
                Text(
                  _errorText!,
                  style: TextStyle(
                    color: theme.colorScheme.error,
                    fontWeight: FontWeight.w500,
                  ),
                )
              else if (_isBusy)
                const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                const SizedBox(height: 20),

              const Spacer(),

              // Numeric Keypad
              _PinKeypad(
                onDigit: _onDigit,
                onBackspace: _onBackspace,
                showBiometric: _mode == PinScreenMode.unlock &&
                    auth.config.biometricEnabled,
                onBiometric: _tryBiometrics,
              ),

              if (_mode == PinScreenMode.unlock) ...[
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () {
                    showDialog<void>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Forgot PIN?'),
                        content: const Text(
                          'HiddenBox uses zero-knowledge AES-256-GCM encryption. '
                          'Your PIN is never stored on any server or in plaintext, and there is no master backdoor.\n\n'
                          'If you enabled biometric unlock, you can unlock with your fingerprint/face. '
                          'Otherwise, encrypted media cannot be recovered without the PIN or an exported backup key.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            child: const Text('Understood'),
                          ),
                        ],
                      ),
                    );
                  },
                  child: const Text('Forgot PIN?'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PinKeypad extends StatelessWidget {
  const _PinKeypad({
    required this.onDigit,
    required this.onBackspace,
    required this.showBiometric,
    required this.onBiometric,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final bool showBiometric;
  final VoidCallback onBiometric;

  @override
  Widget build(BuildContext context) {
    final rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
    ];

    return Column(
      children: [
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: row
                  .map((d) => _KeyButton(label: d, onTap: () => onDigit(d)))
                  .toList(),
            ),
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            SizedBox(
              width: 72,
              height: 72,
              child: showBiometric
                  ? IconButton(
                      icon: const Icon(Icons.fingerprint_rounded, size: 32),
                      onPressed: onBiometric,
                    )
                  : null,
            ),
            _KeyButton(label: '0', onTap: () => onDigit('0')),
            SizedBox(
              width: 72,
              height: 72,
              child: IconButton(
                icon: const Icon(Icons.backspace_outlined, size: 24),
                onPressed: onBackspace,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _KeyButton extends StatelessWidget {
  const _KeyButton({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 72,
          height: 72,
          child: Center(
            child: Text(
              label,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Helper to check biometric availability cleanly in UI.
final biometricAvailableProvider = FutureProvider<bool>((ref) {
  return ref.watch(authRepositoryProvider).isBiometricAvailable();
});
