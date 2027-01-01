import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'media_permission_service.dart';
import 'native_bridge_service.dart';
import 'preferences_service.dart';

/// Coordinates automated local daily reminders (2 notifications every day at
/// 10:00 AM and 8:00 PM) without any third-party push SDK such as OneSignal.
class NotificationService {
  NotificationService(this._ref);

  static const String _prefKey = 'daily_notifications_enabled';
  final Ref _ref;

  bool isEnabled() {
    return _ref.read(sharedPreferencesProvider).getBool(_prefKey) ?? false;
  }

  Future<bool> setEnabled(bool enabled) async {
    final prefs = _ref.read(sharedPreferencesProvider);
    final bridge = _ref.read(nativeBridgeServiceProvider);

    if (!enabled) {
      await bridge.cancelDailyNotifications();
      await prefs.setBool(_prefKey, false);
      return false;
    }

    final granted = await _requestPermission();
    if (!granted) {
      await prefs.setBool(_prefKey, false);
      return false;
    }

    await bridge.scheduleDailyNotifications();
    await prefs.setBool(_prefKey, true);
    return true;
  }

  Future<void> syncScheduleOnLaunch() async {
    if (!isEnabled()) return;
    await _ref.read(nativeBridgeServiceProvider).scheduleDailyNotifications();
  }

  Future<bool> _requestPermission() async {
    if (Platform.isIOS) {
      return _ref
          .read(nativeBridgeServiceProvider)
          .requestIosNotificationPermission();
    }
    if (Platform.isAndroid) {
      return _ref
          .read(mediaPermissionServiceProvider)
          .requestNotificationPermission();
    }
    return true;
  }
}

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService(ref);
});

/// Reactive toggle state for the 2 automated daily local notifications.
class DailyNotificationsNotifier extends Notifier<bool> {
  @override
  bool build() => ref.read(notificationServiceProvider).isEnabled();

  Future<bool> setEnabled(bool enabled) async {
    final result =
        await ref.read(notificationServiceProvider).setEnabled(enabled);
    state = result;
    return result;
  }
}

final dailyNotificationsEnabledProvider =
    NotifierProvider<DailyNotificationsNotifier, bool>(
  DailyNotificationsNotifier.new,
);
