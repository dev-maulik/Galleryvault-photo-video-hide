import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/media_permission_service.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_button.dart';
import '../../authentication/presentation/auth_providers.dart';
import '../../authentication/presentation/pin_lock_screen.dart';
import '../../gallery/presentation/gallery_providers.dart';
import '../../subscriptions/presentation/subscription_screen.dart';

/// Complete onboarding flow: Welcome -> Gallery Intro -> Vault Intro ->
/// Privacy & Security -> Media Permission -> Notifications (optional) ->
/// Create & Confirm PIN -> Biometric Auth (optional) -> Home.
class OnboardingFlowScreen extends ConsumerStatefulWidget {
  const OnboardingFlowScreen({super.key});

  @override
  ConsumerState<OnboardingFlowScreen> createState() =>
      _OnboardingFlowScreenState();
}

class _OnboardingFlowScreenState extends ConsumerState<OnboardingFlowScreen> {
  final PageController _pageController = PageController();
  int _page = 0;

  static const int _totalPages = 6;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _next() {
    if (_page < _totalPages - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      _finishOnboarding();
    }
  }

  Future<void> _finishOnboarding() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const SubscriptionScreen(delayCloseButton: true),
      ),
    );
    await ref.read(preferencesServiceProvider).setOnboardingCompleted(true);
    if (mounted) {
      context.go(AppRoutes.gallery);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final perm = ref.watch(mediaPermissionProvider);
    final auth = ref.watch(authProvider);
    final bioAvailable = ref.watch(biometricAvailableProvider).value ?? false;

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (_page < _totalPages - 1)
            TextButton(
              onPressed: _finishOnboarding,
              child: const Text('Skip'),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: PageView(
              controller: _pageController,
              onPageChanged: (i) => setState(() => _page = i),
              children: [
                _IntroSlide(
                  icon: Icons.shield_rounded,
                  title: 'Welcome to ${AppConstants.appShortName}',
                  description:
                      'A modern, fast photo & video gallery paired with a true AES-256-GCM encrypted private vault.',
                ),
                const _IntroSlide(
                  icon: Icons.photo_library_rounded,
                  title: 'Smart Device Gallery',
                  description:
                      'Browse all your device photos and videos, organize albums, search instantly, and enjoy a full-screen viewer and video player.',
                ),
                const _IntroSlide(
                  icon: Icons.enhanced_encryption_rounded,
                  title: 'Private Encrypted Vault',
                  description:
                      'Hide sensitive photos, videos, and documents inside app-private encrypted storage. Original files are never deleted without your confirmation.',
                ),
                const _IntroSlide(
                  icon: Icons.verified_user_rounded,
                  title: 'True Zero-Knowledge Security',
                  description:
                      'Your 6-digit PIN derives an encryption key via Argon2id and hardware-backed secure storage. There is no backdoor—never lose your PIN.',
                ),
                _PermissionSlide(
                  permStatus: perm,
                  onGrantMedia: () =>
                      ref.read(mediaPermissionProvider.notifier).request(),
                  onGrantNotifications: () => ref
                      .read(dailyNotificationsEnabledProvider.notifier)
                      .setEnabled(true),
                ),
                _SecuritySetupSlide(
                  isPinConfigured: auth.config.isPinConfigured,
                  biometricEnabled: auth.config.biometricEnabled,
                  biometricAvailable: bioAvailable,
                  onSetupPin: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => PinLockScreen(
                          mode: PinScreenMode.create,
                          onCancel: () => Navigator.of(context).pop(),
                          onSuccess: () => Navigator.of(context).pop(),
                        ),
                      ),
                    );
                  },
                  onToggleBiometric: (val) => ref
                      .read(authProvider.notifier)
                      .setBiometricEnabled(val),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(_totalPages, (i) {
                    final active = i == _page;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      height: 7,
                      width: active ? 22 : 7,
                      decoration: BoxDecoration(
                        color: active
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outline,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 18),
                AppPrimaryButton(
                  label: _page == _totalPages - 1 ? 'Get Started' : 'Continue',
                  onPressed: _next,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _IntroSlide extends StatelessWidget {
  const _IntroSlide({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              gradient: AppColors.brandGradient,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Icon(icon, size: 46, color: Colors.white),
          ),
          const SizedBox(height: 28),
          Text(
            title,
            style: theme.textTheme.headlineMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          Text(
            description,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.45,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _PermissionSlide extends StatelessWidget {
  const _PermissionSlide({
    required this.permStatus,
    required this.onGrantMedia,
    required this.onGrantNotifications,
  });

  final MediaPermissionStatus permStatus;
  final VoidCallback onGrantMedia;
  final VoidCallback onGrantNotifications;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final granted = permStatus == MediaPermissionStatus.granted ||
        permStatus == MediaPermissionStatus.limited;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            granted
                ? Icons.check_circle_rounded
                : Icons.perm_media_rounded,
            size: 72,
            color: granted ? AppColors.success : theme.colorScheme.primary,
          ),
          const SizedBox(height: 20),
          Text(
            'Permissions',
            style: theme.textTheme.headlineMedium,
          ),
          const SizedBox(height: 10),
          Text(
            'Grant media access so HiddenBox can load your device photos and videos.',
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          AppPrimaryButton(
            label: granted ? 'Media Access Granted' : 'Allow Photos & Videos',
            icon: granted ? Icons.check_rounded : Icons.photo_library_outlined,
            onPressed: granted ? null : onGrantMedia,
          ),
          const SizedBox(height: 12),
          AppSecondaryButton(
            label: 'Allow Notifications (Optional)',
            icon: Icons.notifications_outlined,
            onPressed: onGrantNotifications,
          ),
        ],
      ),
    );
  }
}

class _SecuritySetupSlide extends StatelessWidget {
  const _SecuritySetupSlide({
    required this.isPinConfigured,
    required this.biometricEnabled,
    required this.biometricAvailable,
    required this.onSetupPin,
    required this.onToggleBiometric,
  });

  final bool isPinConfigured;
  final bool biometricEnabled;
  final bool biometricAvailable;
  final VoidCallback onSetupPin;
  final ValueChanged<bool> onToggleBiometric;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isPinConfigured ? Icons.verified_rounded : Icons.pin_rounded,
            size: 72,
            color:
                isPinConfigured ? AppColors.success : theme.colorScheme.primary,
          ),
          const SizedBox(height: 20),
          Text(
            'Secure Your Vault',
            style: theme.textTheme.headlineMedium,
          ),
          const SizedBox(height: 10),
          Text(
            'Set up a 6-digit PIN and optional fingerprint/face unlock.',
            style: theme.textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          AppPrimaryButton(
            label: isPinConfigured ? 'Vault PIN Configured' : 'Create 6-Digit PIN',
            icon: isPinConfigured ? Icons.check_rounded : Icons.lock_outline,
            onPressed: isPinConfigured ? null : onSetupPin,
          ),
          if (isPinConfigured && biometricAvailable) ...[
            const SizedBox(height: 16),
            SwitchListTile(
              title: const Text('Enable Biometric Unlock'),
              subtitle: const Text('Use fingerprint or face to unlock'),
              value: biometricEnabled,
              onChanged: onToggleBiometric,
            ),
          ],
        ],
      ),
    );
  }
}
