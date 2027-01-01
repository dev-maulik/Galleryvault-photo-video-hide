import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/preferences_service.dart';
import '../../authentication/data/auth_repository.dart';

/// Opt-in intruder detection service.
/// Only captures a front-camera photo when explicitly enabled by the user
/// and CAMERA permission is granted.
class IntruderService {
  IntruderService(this._ref);

  final Ref _ref;
  static const _enabledKey = 'intruder_detection_enabled';
  static const int triggerThreshold = 3;

  bool isEnabled() {
    return _ref.read(sharedPreferencesProvider).getBool(_enabledKey) ?? false;
  }

  Future<bool> setEnabled(bool enabled) async {
    if (enabled) {
      final status = await Permission.camera.request();
      if (!status.isGranted) {
        return false;
      }
    }
    await _ref.read(sharedPreferencesProvider).setBool(_enabledKey, enabled);
    return true;
  }

  /// Captures a front-camera photo after repeated failed PIN attempts
  /// and logs the local file path into `security_logs`.
  Future<void> captureIfTriggered(int failedAttempts) async {
    if (!isEnabled() || failedAttempts < triggerThreshold) return;
    final status = await Permission.camera.status;
    if (!status.isGranted) return;

    CameraController? controller;
    try {
      final cameras = await availableCameras();
      final front = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      controller = CameraController(
        front,
        ResolutionPreset.low,
        enableAudio: false,
      );
      await controller.initialize();
      final shot = await controller.takePicture();

      final base = await getApplicationDocumentsDirectory();
      final dir = Directory(p.join(base.path, AppConstants.intruderPhotosDir));
      if (!await dir.exists()) await dir.create(recursive: true);

      final dest = File(p.join(dir.path, '${const Uuid().v4()}.jpg'));
      await File(shot.path).copy(dest.path);

      await _ref.read(authRepositoryProvider).logSecurityEvent(
            eventType: 'INTRUDER_PHOTO',
            attemptCount: failedAttempts,
            intruderPhotoPath: dest.path,
            details: 'Captured after $failedAttempts failed PIN attempts',
          );
    } catch (_) {
      // Never crash auth flow if camera is unavailable or busy
    } finally {
      await controller?.dispose();
    }
  }
}

final intruderServiceProvider = Provider<IntruderService>((ref) {
  return IntruderService(ref);
});
