import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../data/subscription_service.dart';

/// Pro subscription (Monthly) & Lifetime IAP paywall screen,
/// shown after onboarding and accessible anytime from Settings.
class SubscriptionScreen extends ConsumerStatefulWidget {
  const SubscriptionScreen({
    super.key,
    this.delayCloseButton = false,
  });

  /// Delays the close button by 2 seconds when presented right after onboarding.
  final bool delayCloseButton;

  /// Opens the purchase screen when the user is not yet Pro.
  /// Returns true if the user is Pro (already unlocked or just purchased).
  static Future<bool> requirePro(BuildContext context, WidgetRef ref) async {
    if (ref.read(subscriptionProvider).isPro) return true;
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const SubscriptionScreen(),
      ),
    );
    return ref.read(subscriptionProvider).isPro;
  }

  @override
  ConsumerState<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends ConsumerState<SubscriptionScreen> {
  String _selectedPlan = 'Lifetime';
  bool _showCloseButton = true;
  Timer? _closeDelayTimer;

  static const _fallbackPlans = [
    _PlanOption(
      name: 'Monthly',
      fallbackPrice: '\$2.99',
      sub: '3-Day Free Trial',
      badge: 'FLEXIBLE',
    ),
    _PlanOption(
      name: 'Lifetime',
      fallbackPrice: '\$19.99',
      sub: 'One-time payment',
      badge: 'BEST VALUE',
    ),
  ];

  static const _features = [
    (
      Icons.block_rounded,
      'Remove All Ads',
      'Browse your gallery and albums with zero interruptions.',
    ),
    (
      Icons.enhanced_encryption_rounded,
      'Unlimited Private Vault',
      'Encrypt unlimited photos, videos, and documents with AES-256-GCM.',
    ),
    (
      Icons.calculate_rounded,
      'Calculator Disguise & Decoy Vault',
      'Hide behind a working calculator with a separate decoy PIN scope.',
    ),
    (
      Icons.security_rounded,
      'Intruder Detection & Logs',
      'Capture opt-in front-camera alerts after repeated failed PIN attempts.',
    ),
    (
      Icons.backup_rounded,
      'Encrypted Backup & Restore',
      'Export and restore local .hiddenbox AES-256-GCM encrypted archives.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() {
      if (!mounted) return;
      final sub = ref.read(subscriptionProvider);
      if (sub.productsById.isEmpty && !sub.isLoading) {
        ref.read(subscriptionProvider.notifier).initialize();
      }
    });
    if (widget.delayCloseButton) {
      _showCloseButton = false;
      _closeDelayTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _showCloseButton = true);
      });
    }
  }

  @override
  void dispose() {
    _closeDelayTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sub = ref.watch(subscriptionProvider);
    final theme = Theme.of(context);

    ref.listen<SubscriptionState>(subscriptionProvider, (prev, next) {
      if (!mounted) return;
      if (next.error != null && next.error != prev?.error) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(next.error!)),
        );
      } else if (next.isPro && !(prev?.isPro ?? false)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'HiddenBox Pro (${next.activePlan ?? _selectedPlan}) unlocked!',
            ),
          ),
        );
        if (widget.delayCloseButton) {
          Navigator.of(context).pop(true);
        }
      }
    });

    return PopScope(
      canPop: _showCloseButton,
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF151828), Color(0xFF0B0D14)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 16, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const SizedBox(width: 36),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primaryPurple.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color:
                                AppColors.primaryPurple.withValues(alpha: 0.45),
                          ),
                        ),
                        child: const Text(
                          'HIDDENBOX PRO',
                          style: TextStyle(
                            color: Color(0xFFC4B5FD),
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ),
                      AnimatedOpacity(
                        opacity: _showCloseButton ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 250),
                        child: IgnorePointer(
                          ignoring: !_showCloseButton,
                          child: IconButton(
                            tooltip: 'Close',
                            onPressed: () => Navigator.of(context).pop(),
                            icon: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.12),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: Colors.white70,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        RichText(
                          text: const TextSpan(
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                            ),
                            children: [
                              TextSpan(
                                text: 'HiddenBox ',
                                style: TextStyle(color: Colors.white),
                              ),
                              TextSpan(
                                text: 'Pro!',
                                style: TextStyle(
                                  color: AppColors.primaryPurple,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Complete privacy with AES-256-GCM encryption, disguise modes, and zero ads.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.darkTextSecondary,
                            fontSize: 14.5,
                          ),
                        ),
                        const SizedBox(height: 22),

                        // Monthly Subscription & Lifetime IAP Cards
                        Row(
                          children: _fallbackPlans.map((plan) {
                            final selected = _selectedPlan == plan.name;
                            final productId =
                                SubscriptionNotifier.productIdForPlan(plan.name);
                            final storeProduct = sub.productsById[productId];
                            final displayPrice =
                                storeProduct?.price ?? plan.fallbackPrice;

                            return Expanded(
                              child: GestureDetector(
                                onTap: () =>
                                    setState(() => _selectedPlan = plan.name),
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 5),
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    alignment: Alignment.topCenter,
                                    children: [
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 20,
                                          horizontal: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? AppColors.primaryPurple
                                                  .withValues(alpha: 0.14)
                                              : AppColors.darkSurfaceElevated,
                                          borderRadius:
                                              BorderRadius.circular(18),
                                          border: Border.all(
                                            color: selected
                                                ? AppColors.primaryPurple
                                                : AppColors.darkBorder,
                                            width: selected ? 2.0 : 1.0,
                                          ),
                                        ),
                                        child: Column(
                                          children: [
                                            Text(
                                              plan.name,
                                              style: const TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              plan.name == 'Monthly'
                                                  ? '$displayPrice/mo'
                                                  : displayPrice,
                                              style: const TextStyle(
                                                fontSize: 20,
                                                fontWeight: FontWeight.w800,
                                                color: Colors.white,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              plan.sub,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color:
                                                    AppColors.darkTextSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (plan.badge != null)
                                        Positioned(
                                          top: -10,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              gradient: selected
                                                  ? AppColors.brandGradient
                                                  : null,
                                              color: selected
                                                  ? null
                                                  : AppColors.darkSurfaceVariant,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              plan.badge!,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),

                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color:
                                AppColors.primaryPurple.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _selectedPlan == 'Monthly'
                                ? '3-Day Free Trial • Cancel anytime'
                                : 'Lifetime Unlock • Pay once, own forever',
                            style: const TextStyle(
                              color: Color(0xFFC4B5FD),
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: AppColors.darkSurface,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: AppColors.darkBorder,
                              width: 0.8,
                            ),
                          ),
                          child: Column(
                            children: _features.map((f) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 16),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      f.$1,
                                      color: AppColors.primaryPurple,
                                      size: 22,
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            f.$2,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 15,
                                              color: Colors.white,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            f.$3,
                                            style: const TextStyle(
                                              color:
                                                  AppColors.darkTextSecondary,
                                              fontSize: 13,
                                              height: 1.35,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                Container(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
                  decoration: const BoxDecoration(
                    color: Color(0xFF0B0D14),
                    border: Border(
                      top: BorderSide(color: AppColors.darkBorder, width: 0.6),
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        _selectedPlan == 'Monthly'
                            ? 'Billed monthly via ${Platform.isIOS ? "App Store" : "Google Play"} after trial. Cancel anytime.'
                            : 'One-time non-consumable purchase via ${Platform.isIOS ? "App Store" : "Google Play"}.',
                        style: const TextStyle(
                          color: AppColors.darkTextSecondary,
                          fontSize: 11.5,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 54,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primaryPurple,
                            foregroundColor: Colors.white,
                            shape: const StadiumBorder(),
                          ),
                          onPressed: sub.purchasePending || sub.isPro
                              ? null
                              : () => ref
                                  .read(subscriptionProvider.notifier)
                                  .buyPlan(_selectedPlan),
                          child: sub.purchasePending
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  sub.isPro
                                      ? 'Pro Active (${sub.activePlan ?? _selectedPlan})'
                                      : (_selectedPlan == 'Lifetime'
                                          ? 'Unlock Lifetime'
                                          : 'Start Free Trial'),
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton(
                            onPressed: () => _showInfoDialog(
                              context,
                              title: 'Terms of Use',
                              body:
                                  '${AppConstants.appName} Pro subscriptions automatically renew unless cancelled at least 24 hours before the end of the current period. '
                                  'Manage or cancel subscriptions anytime in your ${Platform.isIOS ? "Apple ID Account Settings" : "Google Play Subscriptions"}. '
                                  'Lifetime unlock is a one-time non-consumable purchase.',
                            ),
                            child: const Text(
                              'Terms of Use',
                              style: TextStyle(
                                color: AppColors.darkTextSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: sub.purchasePending
                                ? null
                                : () => ref
                                    .read(subscriptionProvider.notifier)
                                    .restorePurchases(),
                            child: const Text(
                              'Restore',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => _showInfoDialog(
                              context,
                              title: 'Privacy Policy',
                              body:
                                  '${AppConstants.appName} processes all photos, videos, documents, and AES-256-GCM encryption keys locally on your device. '
                                  'No private media or PINs are ever uploaded to external servers.',
                            ),
                            child: const Text(
                              'Privacy Policy',
                              style: TextStyle(
                                color: AppColors.darkTextSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showInfoDialog(
    BuildContext context, {
    required String title,
    required String body,
  }) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _PlanOption {
  const _PlanOption({
    required this.name,
    required this.fallbackPrice,
    required this.sub,
    required this.badge,
  });

  final String name;
  final String fallbackPrice;
  final String sub;
  final String? badge;
}
