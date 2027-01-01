import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Bridge to native Android Kotlin functionality via MethodChannel.
class NativeBridgeService {
  static const _channel = MethodChannel('com.hiddenbox.galleryvault/native');

  Future<bool> setSecureFlag(bool enabled) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'setSecureFlag',
        {'enabled': enabled},
      );
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      // Safe fallback in unit/widget tests
      return false;
    }
  }

  Future<bool> setWallpaper(String filePath) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'setWallpaper',
        {'filePath': filePath},
      );
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> setAppIcon(String aliasName) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'setAppIcon',
        {'aliasName': aliasName},
      );
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<String> getActiveAppIcon() async {
    try {
      final result = await _channel.invokeMethod<String>('getActiveAppIcon');
      return result ?? 'DefaultAlias';
    } on PlatformException {
      return 'DefaultAlias';
    } on MissingPluginException {
      return 'DefaultAlias';
    }
  }

  Future<bool> isDeviceSecure() async {
    try {
      final result = await _channel.invokeMethod<bool>('isDeviceSecure');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> requestIosNotificationPermission() async {
    try {
      final result =
          await _channel.invokeMethod<bool>('requestNotificationPermission');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> scheduleDailyNotifications() async {
    try {
      final result =
          await _channel.invokeMethod<bool>('scheduleDailyNotifications');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> cancelDailyNotifications() async {
    try {
      final result =
          await _channel.invokeMethod<bool>('cancelDailyNotifications');
      return result ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

final nativeBridgeServiceProvider = Provider<NativeBridgeService>((ref) {
  return NativeBridgeService();
});
