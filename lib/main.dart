import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/constants/app_constants.dart';
import 'core/routes/app_router.dart';
import 'core/services/notification_service.dart';
import 'core/services/preferences_service.dart';
import 'core/services/remote_config_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'features/ads/data/ad_service.dart';
import 'features/authentication/presentation/auth_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final sharedPreferences = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sharedPreferences),
      ],
      child: const HiddenBoxApp(),
    ),
  );
}

/// Root widget for Gallery Vault: HiddenBox with lifecycle auto-lock.
class HiddenBoxApp extends ConsumerStatefulWidget {
  const HiddenBoxApp({super.key});

  @override
  ConsumerState<HiddenBoxApp> createState() => _HiddenBoxAppState();
}

class _HiddenBoxAppState extends ConsumerState<HiddenBoxApp> {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() async {
      await ref.read(remoteConfigServiceProvider).initialize();
      ref.read(remoteConfigValuesProvider.notifier).refresh();
      await ref.read(adServiceProvider).initialize();
      await ref.read(notificationServiceProvider).syncScheduleOnLaunch();
    });
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        if (!ref.read(authProvider).isUnlocked) {
          ref.read(adServiceProvider).showAppOpenAdIfAvailable();
        }
      },
      onHide: () => _handleBackgroundLock(),
      onPause: () => _handleBackgroundLock(),
    );
  }

  void _handleBackgroundLock() {
    ref.read(authProvider.notifier).lockIfBackgrounded();
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      themeMode: themeMode,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      routerConfig: router,
    );
  }
}
