import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gallery_vault_hiddenbox/core/services/media_permission_service.dart';
import 'package:gallery_vault_hiddenbox/core/services/preferences_service.dart';
import 'package:gallery_vault_hiddenbox/features/authentication/presentation/auth_providers.dart';
import 'package:gallery_vault_hiddenbox/features/authentication/presentation/pin_lock_screen.dart';
import 'package:gallery_vault_hiddenbox/features/gallery/presentation/gallery_providers.dart';
import 'package:gallery_vault_hiddenbox/features/onboarding/presentation/onboarding_flow_screen.dart';
import 'package:gallery_vault_hiddenbox/features/settings/presentation/settings_screen.dart';
import 'package:gallery_vault_hiddenbox/features/subscriptions/data/subscription_service.dart';
import 'package:gallery_vault_hiddenbox/features/subscriptions/presentation/subscription_screen.dart';
import 'package:gallery_vault_hiddenbox/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestPermissionNotifier extends MediaPermissionNotifier {
  @override
  MediaPermissionStatus build() => MediaPermissionStatus.denied;
}

class _TestAuthNotifier extends AuthNotifier {
  @override
  AuthState build() => const AuthState(isLoading: false);
}

class _TestSubscriptionNotifier extends SubscriptionNotifier {
  @override
  SubscriptionState build() => const SubscriptionState(isLoading: false);
}

void main() {
  testWidgets(
      'SubscriptionScreen displays Monthly and Lifetime plans and updates CTA',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          subscriptionProvider.overrideWith(_TestSubscriptionNotifier.new),
        ],
        child: const _TestMaterialApp(
          child: SubscriptionScreen(),
        ),
      ),
    );

    expect(find.text('Monthly'), findsOneWidget);
    expect(find.text('Lifetime'), findsOneWidget);
    expect(find.text('BEST VALUE'), findsOneWidget);
    expect(find.text('Unlock Lifetime'), findsOneWidget);
    expect(find.text('Restore'), findsOneWidget);
    expect(find.text('Terms of Use'), findsOneWidget);
    expect(find.text('Privacy Policy'), findsOneWidget);

    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();
    expect(find.text('Start Free Trial'), findsOneWidget);
  });

  testWidgets(
      'Finishing onboarding opens SubscriptionScreen before entering Gallery',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'onboarding_completed': false});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          mediaPermissionProvider.overrideWith(_TestPermissionNotifier.new),
          authProvider.overrideWith(_TestAuthNotifier.new),
          subscriptionProvider.overrideWith(_TestSubscriptionNotifier.new),
          biometricAvailableProvider.overrideWith((ref) async => false),
        ],
        child: const HiddenBoxApp(),
      ),
    );

    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingFlowScreen), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(SubscriptionScreen), findsOneWidget);

    // Wait past 2-second delayed close button timer and close paywall
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    expect(prefs.getBool('onboarding_completed'), isTrue);
  });

  testWidgets(
      'Tapping Pro feature in Settings when not Pro opens SubscriptionScreen',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authProvider.overrideWith(_TestAuthNotifier.new),
          subscriptionProvider.overrideWith(_TestSubscriptionNotifier.new),
          biometricAvailableProvider.overrideWith((ref) async => false),
        ],
        child: const _TestMaterialApp(
          child: SettingsScreen(),
        ),
      ),
    );

    await tester.tap(find.text('App Icon Disguise'));
    await tester.pumpAndSettle();

    expect(find.byType(SubscriptionScreen), findsOneWidget);
    expect(find.text('Unlock Lifetime'), findsOneWidget);
  });
}

class _TestMaterialApp extends StatelessWidget {
  const _TestMaterialApp({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(home: child);
  }
}
