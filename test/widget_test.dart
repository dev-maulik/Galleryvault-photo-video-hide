import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gallery_vault_hiddenbox/core/services/media_permission_service.dart';
import 'package:gallery_vault_hiddenbox/core/services/preferences_service.dart';
import 'package:gallery_vault_hiddenbox/features/authentication/presentation/auth_providers.dart';
import 'package:gallery_vault_hiddenbox/features/authentication/presentation/pin_lock_screen.dart';
import 'package:gallery_vault_hiddenbox/features/gallery/presentation/gallery_providers.dart';
import 'package:gallery_vault_hiddenbox/features/subscriptions/data/subscription_service.dart';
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
      'App transitions from Splash to Gallery, navigates 5 tabs, and persists theme',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'onboarding_completed': true});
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

    // Splash screen renders first
    expect(find.text('HiddenBox'), findsOneWidget);

    // Advance past splash delay (1100ms) and transition
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pumpAndSettle();

    // Verify 5 bottom navigation destinations
    final navBar = find.byType(NavigationBar);
    expect(
      find.descendant(of: navBar, matching: find.text('Gallery')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: navBar, matching: find.text('Albums')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: navBar, matching: find.text('Vault')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: navBar, matching: find.text('Favourites')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: navBar, matching: find.text('Settings')),
      findsOneWidget,
    );

    // Navigate to Settings tab, scroll to Dark Theme, and toggle it
    await tester
        .tap(find.descendant(of: navBar, matching: find.text('Settings')));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Dark Theme'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Dark Theme'), findsOneWidget);
    expect(find.text('Modern dark mode enabled'), findsOneWidget);

    await tester.tap(find.text('Dark Theme'));
    await tester.pumpAndSettle();
    expect(find.text('Light mode enabled'), findsOneWidget);
    expect(prefs.getString('ui_theme_mode'), 'light');
  });
}
