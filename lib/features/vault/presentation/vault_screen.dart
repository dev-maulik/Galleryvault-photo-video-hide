import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/remote_config_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_loading_state.dart';
import '../../authentication/data/auth_repository.dart';
import '../../authentication/presentation/auth_providers.dart';
import '../../authentication/presentation/pin_lock_screen.dart';
import '../../calculator_disguise/presentation/calculator_disguise_screen.dart';
import '../../intruder_detection/data/intruder_service.dart';
import '../../intruder_detection/presentation/security_logs_screen.dart';
import '../../subscriptions/data/subscription_service.dart';
import '../../subscriptions/presentation/subscription_screen.dart';
import '../../trash/presentation/trash_screen.dart';
import '../data/vault_repository.dart';
import '../domain/vault_models.dart';
import 'private_media_viewer.dart';
import 'vault_providers.dart';
import 'widgets/vault_import_sheet.dart';

/// Complete Private Vault screen gated by PIN / Biometrics / Calculator Disguise.
class VaultScreen extends ConsumerWidget {
  const VaultScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);

    if (auth.isLoading) {
      return const Scaffold(
        body: AppLoadingState(message: 'Initializing security...'),
      );
    }

    if (!auth.config.isPinConfigured) {
      return PinLockScreen(
        mode: PinScreenMode.create,
      );
    }

    if (!auth.isUnlocked) {
      if (auth.calculatorDisguiseEnabled) {
        return const CalculatorDisguiseScreen();
      }
      return PinLockScreen(
        mode: PinScreenMode.unlock,
        onTriggerIntruderCheck: (attempts) {
          ref.read(intruderServiceProvider).captureIfTriggered(attempts);
        },
      );
    }

    return const _UnlockedVaultView();
  }
}

class _UnlockedVaultView extends ConsumerWidget {
  const _UnlockedVaultView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final auth = ref.watch(authProvider);
    final vault = ref.watch(vaultProvider);
    final items = vault.filteredItems;
    final isDecoy = auth.activeScope == VaultScope.decoy;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Text(isDecoy ? 'Private Vault (Decoy)' : 'Private Vault'),
            if (isDecoy) ...[
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'DECOY',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: AppColors.warning,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Trash',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const TrashScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Security Logs',
            icon: const Icon(Icons.security_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SecurityLogsScreen(),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Lock Vault',
            icon: const Icon(Icons.lock_rounded),
            onPressed: () => ref.read(authProvider.notifier).lock(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddOptions(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Hide Files'),
      ),
      body: Column(
        children: [
          // Search & Sort row
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search encrypted vault...',
                      prefixIcon: Icon(Icons.search_rounded),
                      isDense: true,
                    ),
                    onChanged: (v) =>
                        ref.read(vaultProvider.notifier).setSearchQuery(v),
                  ),
                ),
                const SizedBox(width: 8),
                PopupMenuButton<VaultSortOrder>(
                  icon: const Icon(Icons.sort_rounded),
                  onSelected: (o) =>
                      ref.read(vaultProvider.notifier).setSortOrder(o),
                  itemBuilder: (_) => VaultSortOrder.values
                      .map((o) => PopupMenuItem(value: o, child: Text(o.label)))
                      .toList(),
                ),
              ],
            ),
          ),

          // Storage & Private Albums bar
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                ActionChip(
                  avatar: const Icon(Icons.create_new_folder_outlined, size: 18),
                  label: const Text('New Album'),
                  onPressed: () => _createAlbumDialog(context, ref),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('All'),
                  selected: vault.selectedAlbumId == null,
                  onSelected: (_) =>
                      ref.read(vaultProvider.notifier).setSelectedAlbum(null),
                ),
                ...vault.albums.map((album) {
                  final selected = vault.selectedAlbumId == album.id;
                  return Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: FilterChip(
                      avatar: album.isLocked
                          ? const Icon(Icons.lock_outline, size: 15)
                          : null,
                      label: Text(album.name),
                      selected: selected,
                      onSelected: (_) async {
                        if (album.isLocked && !selected) {
                          final ok = await _verifyAlbumPinDialog(
                            context,
                            ref,
                            album,
                          );
                          if (!ok) return;
                        }
                        ref
                            .read(vaultProvider.notifier)
                            .setSelectedAlbum(selected ? null : album.id);
                      },
                    ),
                  );
                }),
              ],
            ),
          ),

          // Type filter chips
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                ChoiceChip(
                  label: const Text('All Types'),
                  selected: vault.selectedType == null,
                  onSelected: (_) =>
                      ref.read(vaultProvider.notifier).setTypeFilter(null),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Photos'),
                  selected: vault.selectedType == VaultMediaType.photo,
                  onSelected: (_) => ref
                      .read(vaultProvider.notifier)
                      .setTypeFilter(VaultMediaType.photo),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Videos'),
                  selected: vault.selectedType == VaultMediaType.video,
                  onSelected: (_) => ref
                      .read(vaultProvider.notifier)
                      .setTypeFilter(VaultMediaType.video),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Documents'),
                  selected: vault.selectedType == VaultMediaType.document,
                  onSelected: (_) => ref
                      .read(vaultProvider.notifier)
                      .setTypeFilter(VaultMediaType.document),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Audio'),
                  selected: vault.selectedType == VaultMediaType.audio,
                  onSelected: (_) => ref
                      .read(vaultProvider.notifier)
                      .setTypeFilter(VaultMediaType.audio),
                ),
              ],
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Text(
                  '${items.length} encrypted item(s) • ${_formatBytes(vault.totalBytes)}',
                  style: theme.textTheme.bodyMedium?.copyWith(fontSize: 12),
                ),
              ],
            ),
          ),

          Expanded(
            child: vault.isLoading
                ? const AppLoadingState(message: 'Loading vault...')
                : items.isEmpty
                    ? AppEmptyState(
                        icon: Icons.enhanced_encryption_outlined,
                        title: 'Your Vault is Empty',
                        subtitle:
                            'Tap "Hide Files" to encrypt photos, videos, or private documents with AES-256-GCM.',
                        actionLabel: 'Hide Photos & Videos',
                        onAction: () => _openGalleryPicker(context),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 6,
                          mainAxisSpacing: 6,
                        ),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final item = items[index];
                          return _EncryptedVaultTile(
                            item: item,
                            onTap: () => Navigator.of(
                              context,
                              rootNavigator: true,
                            ).push(
                              MaterialPageRoute<void>(
                                builder: (_) => PrivateMediaViewer(item: item),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  void _showAddOptions(BuildContext context, WidgetRef ref) {
    showAppBottomSheet<void>(
      context: context,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Hide Photos & Videos'),
              subtitle: const Text('Import from device gallery & encrypt'),
              onTap: () {
                Navigator.of(context).pop();
                _openGalleryPicker(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.insert_drive_file_rounded),
              title: const Text('Import Private Documents / Audio'),
              subtitle: const Text('PDF, DOCX, XLSX, TXT, MP3, or any file'),
              onTap: () async {
                Navigator.of(context).pop();
                final isPro = ref.read(subscriptionProvider).isPro;
                final limitMb = ref
                    .read(remoteConfigServiceProvider)
                    .values
                    .freeVaultLimitMb;
                final totalBytes = ref.read(vaultProvider).totalBytes;
                if (!isPro && totalBytes >= limitMb * 1024 * 1024) {
                  final unlocked =
                      await SubscriptionScreen.requirePro(context, ref);
                  if (!unlocked || !context.mounted) return;
                }
                final picked = await ref
                    .read(authProvider.notifier)
                    .runWithoutAutoLock(() => FilePicker.pickFiles());
                if (picked.isEmpty) return;
                final files = picked
                    .map((pf) => pf.path)
                    .whereType<String>()
                    .map(File.new)
                    .toList();
                if (files.isNotEmpty) {
                  await ref
                      .read(vaultProvider.notifier)
                      .importDocumentFiles(files);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openGalleryPicker(BuildContext context) {
    showAppBottomSheet<void>(
      context: context,
      child: const VaultImportSheet(),
    );
  }

  Future<void> _createAlbumDialog(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Private Album'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(labelText: 'Album Name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: pinCtrl,
              keyboardType: TextInputType.number,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Album PIN (Optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (created == true && nameCtrl.text.trim().isNotEmpty) {
      await ref.read(vaultProvider.notifier).createAlbum(
            nameCtrl.text.trim(),
            pin: pinCtrl.text.trim().isEmpty ? null : pinCtrl.text.trim(),
          );
    }
  }

  Future<bool> _verifyAlbumPinDialog(
    BuildContext context,
    WidgetRef ref,
    VaultAlbum album,
  ) async {
    final pinCtrl = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Unlock "${album.name}"'),
        content: TextField(
          controller: pinCtrl,
          keyboardType: TextInputType.number,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'Album PIN'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Unlock'),
          ),
        ],
      ),
    );
    if (submitted != true) return false;
    final ok = await ref
        .read(vaultRepositoryProvider)
        .verifyAlbumPin(album, pinCtrl.text.trim());
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Incorrect Album PIN')),
      );
    }
    return ok;
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB'];
    var v = bytes.toDouble();
    var idx = 0;
    while (v >= 1024 && idx < units.length - 1) {
      v /= 1024;
      idx++;
    }
    return '${v.toStringAsFixed(idx == 0 ? 0 : 1)} ${units[idx]}';
  }
}

class _EncryptedVaultTile extends ConsumerStatefulWidget {
  const _EncryptedVaultTile({
    required this.item,
    required this.onTap,
  });

  final VaultMediaItem item;
  final VoidCallback onTap;

  @override
  ConsumerState<_EncryptedVaultTile> createState() =>
      _EncryptedVaultTileState();
}

class _EncryptedVaultTileState extends ConsumerState<_EncryptedVaultTile> {
  Future<Uint8List?>? _thumbFuture;
  String? _cachedItemId;

  void _ensureFuture() {
    final dek = ref.read(authProvider).activeDek;
    if (dek == null || widget.item.thumbnailPath == null) {
      _thumbFuture = null;
      _cachedItemId = null;
      return;
    }
    if (_cachedItemId != widget.item.id || _thumbFuture == null) {
      _cachedItemId = widget.item.id;
      _thumbFuture =
          ref.read(vaultRepositoryProvider).decryptThumbnail(widget.item, dek);
    }
  }

  @override
  void didUpdateWidget(covariant _EncryptedVaultTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget.item.thumbnailPath != widget.item.thumbnailPath) {
      _thumbFuture = null;
      _cachedItemId = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final dek = ref.watch(authProvider).activeDek;
    final theme = Theme.of(context);
    _ensureFuture();

    return AppCard(
      padding: EdgeInsets.zero,
      onTap: widget.onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (dek != null && widget.item.thumbnailPath != null && _thumbFuture != null)
            FutureBuilder<Uint8List?>(
              future: _thumbFuture,
              builder: (context, snapshot) {
                if (snapshot.hasData && snapshot.data != null) {
                  return Image.memory(snapshot.data!, fit: BoxFit.cover);
                }
                return Container(
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: const Icon(Icons.lock_outline_rounded),
                );
              },
            )
          else
            Container(
              color: theme.colorScheme.surfaceContainerHighest,
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    widget.item.mediaType == VaultMediaType.audio
                        ? Icons.audiotrack_rounded
                        : Icons.insert_drive_file_rounded,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.item.originalName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 10.5),
                  ),
                ],
              ),
            ),
          if (widget.item.mediaType == VaultMediaType.video)
            const Positioned(
              right: 6,
              bottom: 6,
              child: Icon(
                Icons.play_circle_fill_rounded,
                color: Colors.white,
                size: 22,
              ),
            ),
        ],
      ),
    );
  }
}
