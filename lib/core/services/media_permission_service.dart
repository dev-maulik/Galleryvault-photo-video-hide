import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:photo_manager/photo_manager.dart';

enum MediaPermissionStatus {
  unknown,
  granted,
  limited,
  denied,
  permanentlyDenied,
}

/// Handles Android 13 / 14 / 15+ and legacy <= 12 media permission requests.
class MediaPermissionService {
  Future<MediaPermissionStatus> checkStatus() async {
    final ps = await PhotoManager.getPermissionState(
      requestOption: const PermissionRequestOption(
        androidPermission: AndroidPermission(
          type: RequestType.common,
          mediaLocation: false,
        ),
      ),
    );
    return _mapPermissionState(ps);
  }

  Future<MediaPermissionStatus> requestPermission() async {
    final ps = await PhotoManager.requestPermissionExtend(
      requestOption: const PermissionRequestOption(
        androidPermission: AndroidPermission(
          type: RequestType.common,
          mediaLocation: false,
        ),
      ),
    );
    return _mapPermissionState(ps);
  }

  Future<void> openSystemSettings() async {
    await openAppSettings();
  }

  Future<void> openLimitedPicker() async {
    await PhotoManager.presentLimited();
  }

  Future<bool> requestNotificationPermission() async {
    final status = await Permission.notification.request();
    return status.isGranted;
  }

  Future<PermissionStatus> requestCameraPermission() async {
    return Permission.camera.request();
  }

  MediaPermissionStatus _mapPermissionState(PermissionState ps) {
    if (ps == PermissionState.authorized) {
      return MediaPermissionStatus.granted;
    }
    if (ps == PermissionState.limited) {
      return MediaPermissionStatus.limited;
    }
    if (ps == PermissionState.denied) {
      return MediaPermissionStatus.denied;
    }
    if (ps == PermissionState.restricted) {
      return MediaPermissionStatus.permanentlyDenied;
    }
    return MediaPermissionStatus.denied;
  }
}

final mediaPermissionServiceProvider = Provider<MediaPermissionService>((ref) {
  return MediaPermissionService();
});
