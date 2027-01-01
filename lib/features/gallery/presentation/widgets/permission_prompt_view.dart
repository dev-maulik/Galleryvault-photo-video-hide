import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/services/media_permission_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_button.dart';
import '../gallery_providers.dart';

/// Handles denied, permanently denied, and limited media permissions cleanly.
class PermissionPromptView extends ConsumerWidget {
  const PermissionPromptView({
    super.key,
    required this.status,
  });

  final MediaPermissionStatus status;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isPermanent = status == MediaPermissionStatus.permanentlyDenied;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                gradient: AppColors.brandGradient,
                borderRadius: BorderRadius.circular(24),
              ),
              child: const Icon(
                Icons.photo_library_rounded,
                size: 38,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              isPermanent
                  ? 'Media Permission Required'
                  : 'Access Your Photos & Videos',
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              isPermanent
                  ? 'Gallery access was permanently denied. Open Android Settings to grant Photos & Videos permission so HiddenBox can display your gallery.'
                  : 'HiddenBox needs access to your device photos and videos to display your gallery and let you move private items into your encrypted vault.',
              style: theme.textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            AppPrimaryButton(
              label: isPermanent ? 'Open App Settings' : 'Grant Media Access',
              icon: isPermanent
                  ? Icons.settings_outlined
                  : Icons.check_circle_outline_rounded,
              onPressed: () async {
                if (isPermanent) {
                  await ref
                      .read(mediaPermissionServiceProvider)
                      .openSystemSettings();
                } else {
                  await ref.read(mediaPermissionProvider.notifier).request();
                }
              },
            ),
            if (isPermanent) ...[
              const SizedBox(height: 12),
              AppSecondaryButton(
                label: 'Re-check Permission',
                onPressed: () =>
                    ref.read(mediaPermissionProvider.notifier).refresh(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
