import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:photo_manager/photo_manager.dart';
import '../../../../core/services/remote_config_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_dialogs.dart';
import '../../../authentication/presentation/auth_providers.dart';
import '../../../gallery/data/device_gallery_repository.dart';
import '../../../gallery/presentation/gallery_providers.dart';
import '../../../gallery/presentation/widgets/media_thumbnail_tile.dart';
import '../../../subscriptions/data/subscription_service.dart';
import '../../../subscriptions/presentation/subscription_screen.dart';
import '../vault_providers.dart';

/// Multi-select device media picker that encrypts selected items into the vault,
/// verifies encryption integrity, and explicitly asks before deleting originals.
class VaultImportSheet extends ConsumerStatefulWidget {
  const VaultImportSheet({super.key});

  @override
  ConsumerState<VaultImportSheet> createState() => _VaultImportSheetState();
}

class _VaultImportSheetState extends ConsumerState<VaultImportSheet> {
  final Set<String> _selectedIds = {};
  bool _isEncrypting = false;
  int _completedCount = 0;
  int _totalCount = 0;

  @override
  Widget build(BuildContext context) {
    final gallery = ref.watch(galleryProvider);
    final assets = gallery.assets;

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.78,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Select Media to Hide (${_selectedIds.length})',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
          Expanded(
            child: assets.isEmpty
                ? const Center(
                    child: Text('No device media loaded. Grant permission in Gallery.'),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 6,
                      mainAxisSpacing: 6,
                    ),
                    itemCount: assets.length,
                    itemBuilder: (context, index) {
                      final asset = assets[index];
                      final isSelected = _selectedIds.contains(asset.id);
                      return MediaThumbnailTile(
                        asset: asset,
                        selectionMode: true,
                        isSelected: isSelected,
                        onTap: () {
                          setState(() {
                            if (isSelected) {
                              _selectedIds.remove(asset.id);
                            } else {
                              _selectedIds.add(asset.id);
                            }
                          });
                        },
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: AppPrimaryButton(
                label: _isEncrypting
                    ? 'Encrypting $_completedCount / $_totalCount...'
                    : 'Hide ${_selectedIds.length} Item(s)',
                icon: Icons.enhanced_encryption_rounded,
                isLoading: _isEncrypting,
                onPressed: _selectedIds.isEmpty ? null : () => _hideSelected(assets),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _hideSelected(List<AssetEntity> allAssets) async {
    final isPro = ref.read(subscriptionProvider).isPro;
    final limitMb =
        ref.read(remoteConfigServiceProvider).values.freeVaultLimitMb;
    final totalBytes = ref.read(vaultProvider).totalBytes;
    if (!isPro && totalBytes >= limitMb * 1024 * 1024) {
      final unlocked = await SubscriptionScreen.requirePro(context, ref);
      if (!unlocked || !mounted) return;
    }
    setState(() {
      _isEncrypting = true;
      _completedCount = 0;
      _totalCount = _selectedIds.length;
    });
    try {
      final selectedAssets =
          allAssets.where((a) => _selectedIds.contains(a.id)).toList();
      final hiddenIds = await ref
          .read(vaultProvider.notifier)
          .hideDeviceAssets(
            selectedAssets,
            onProgress: (completed, total) {
              if (mounted) {
                setState(() {
                  _completedCount = completed;
                  _totalCount = total;
                });
              }
            },
          );

      if (!mounted) return;
      setState(() => _isEncrypting = false);

      // Explicitly ask user whether to delete originals after verified encryption
      final removeOriginals = await showAppConfirmDialog(
        context: context,
        title: 'Encryption Verified',
        message:
            '${hiddenIds.length} item(s) have been encrypted and verified inside your Private Vault.\n\n'
            'Do you want to remove the original unencrypted file(s) from your device gallery?',
        confirmLabel: 'Remove Originals',
        cancelLabel: 'Keep Originals',
        isDestructive: true,
      );

      if (removeOriginals && hiddenIds.isNotEmpty) {
        await ref.read(authProvider.notifier).runWithoutAutoLock(
              () => ref
                  .read(deviceGalleryRepositoryProvider)
                  .deleteAssets(hiddenIds),
            );
        await ref.read(galleryProvider.notifier).loadInitial();
      }

      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.primaryPurple,
            content: Text('${hiddenIds.length} item(s) secured in Vault'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isEncrypting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to encrypt media: $e')),
        );
      }
    }
  }
}
