import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_loading_state.dart';
import '../../authentication/presentation/auth_providers.dart';
import '../../vault/data/vault_repository.dart';
import '../../vault/domain/vault_models.dart';
import '../../vault/presentation/vault_providers.dart';

/// Trash & Recovery screen showing remaining retention days, restore,
/// permanent delete, and empty-trash actions.
class TrashScreen extends ConsumerStatefulWidget {
  const TrashScreen({super.key});

  @override
  ConsumerState<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends ConsumerState<TrashScreen> {
  List<TrashItemModel> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final scope = ref.read(authProvider).activeScope;
    final repo = ref.read(vaultRepositoryProvider);
    await repo.purgeExpiredTrash();
    final items = await repo.fetchTrash(scope);
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vault Trash'),
        actions: [
          if (_items.isNotEmpty)
            TextButton(
              onPressed: () async {
                final ok = await showAppConfirmDialog(
                  context: context,
                  title: 'Empty Trash?',
                  message:
                      'Permanently delete all ${_items.length} item(s) in Trash? This cannot be undone.',
                  confirmLabel: 'Empty Trash',
                  isDestructive: true,
                );
                if (!ok) return;
                await ref
                    .read(vaultRepositoryProvider)
                    .emptyTrash(ref.read(authProvider).activeScope);
                await _load();
              },
              child: Text(
                'Empty',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
        ],
      ),
      body: _loading
          ? const AppLoadingState(message: 'Loading Trash...')
          : _items.isEmpty
              ? const AppEmptyState(
                  icon: Icons.delete_outline_rounded,
                  title: 'Trash is Empty',
                  subtitle:
                      'Deleted vault items stay here for 30 days before automatic permanent removal.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = _items[index];
                    return AppCard(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Icon(
                            item.mediaType == VaultMediaType.video
                                ? Icons.videocam_rounded
                                : item.mediaType == VaultMediaType.photo
                                    ? Icons.image_rounded
                                    : Icons.insert_drive_file_rounded,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.originalName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium,
                                ),
                                Text(
                                  '${item.remainingDays} days remaining',
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Restore',
                            icon: const Icon(Icons.restore_rounded),
                            onPressed: () async {
                              await ref
                                  .read(vaultRepositoryProvider)
                                  .restoreFromTrash(item);
                              await ref.read(vaultProvider.notifier).refresh();
                              await _load();
                            },
                          ),
                          IconButton(
                            tooltip: 'Delete Forever',
                            icon: Icon(
                              Icons.delete_forever_rounded,
                              color: theme.colorScheme.error,
                            ),
                            onPressed: () async {
                              final ok = await showAppConfirmDialog(
                                context: context,
                                title: 'Delete Permanently?',
                                message:
                                    'Permanently erase "${item.originalName}"? This cannot be undone.',
                                confirmLabel: 'Delete Forever',
                                isDestructive: true,
                              );
                              if (!ok) return;
                              await ref
                                  .read(vaultRepositoryProvider)
                                  .permanentlyDeleteTrashItem(item);
                              await _load();
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
