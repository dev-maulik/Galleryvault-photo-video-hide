import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../authentication/presentation/auth_providers.dart';
import '../../vault/presentation/vault_providers.dart';
import '../data/backup_service.dart';

/// Local encrypted backup & restore screen.
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  List<BackupInfo> _backups = [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await ref.read(backupServiceProvider).listLocalBackups();
    if (!mounted) return;
    setState(() {
      _backups = list;
      _loading = false;
    });
  }

  Future<String?> _askPassphrase(String title) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Backup Passphrase (min 6 chars)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (ok != true) return null;
    return ctrl.text.trim();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Encrypted Backup & Restore')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Local Encrypted Archive',
                    style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(
                  'Exports are encrypted with AES-256-GCM using your backup passphrase. '
                  'No unencrypted media or encryption keys are ever uploaded.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 14),
                AppPrimaryButton(
                  label: 'Export Encrypted Backup',
                  icon: Icons.backup_rounded,
                  isLoading: _busy,
                  onPressed: !auth.isUnlocked || auth.activeDek == null
                      ? null
                      : () async {
                          final pass = await _askPassphrase(
                            'Set Backup Passphrase',
                          );
                          if (pass == null || pass.length < 6) return;
                          setState(() => _busy = true);
                          try {
                            await ref
                                .read(backupServiceProvider)
                                .exportEncryptedBackup(
                                  scope: auth.activeScope,
                                  activeDek: auth.activeDek!,
                                  passphrase: pass,
                                );
                            await _load();
                          } finally {
                            if (mounted) setState(() => _busy = false);
                          }
                        },
                ),
                const SizedBox(height: 10),
                AppSecondaryButton(
                  label: 'Import .hiddenbox Backup',
                  icon: Icons.restore_page_rounded,
                  onPressed: !auth.isUnlocked || auth.activeDek == null
                      ? null
                      : () async {
                          final picked = await ref
                              .read(authProvider.notifier)
                              .runWithoutAutoLock(
                                () => FilePicker.pickFiles(),
                              );
                          if (picked.isEmpty || picked.single.path == null) {
                            return;
                          }
                          final pass = await _askPassphrase(
                            'Enter Backup Passphrase',
                          );
                          if (pass == null) return;
                          setState(() => _busy = true);
                          try {
                            final count = await ref
                                .read(backupServiceProvider)
                                .restoreEncryptedBackup(
                                  backupFile: File(picked.single.path!),
                                  passphrase: pass,
                                  targetScope: auth.activeScope,
                                  targetDek: auth.activeDek!,
                                );
                            await ref.read(vaultProvider.notifier).refresh();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Restored $count item(s) into Vault',
                                  ),
                                ),
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Backup restore failed: $e'),
                                ),
                              );
                            }
                          } finally {
                            if (mounted) setState(() => _busy = false);
                          }
                        },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text('Saved Local Backups', style: theme.textTheme.titleMedium),
          const SizedBox(height: 10),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_backups.isEmpty)
            const AppEmptyState(
              icon: Icons.cloud_off_rounded,
              title: 'No Local Backups',
              subtitle:
                  'Exported .hiddenbox backups will appear here with size and date.',
            )
          else
            ..._backups.map((b) {
              final dt = DateFormat('MMM d, yyyy • HH:mm').format(b.createdAt);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: AppCard(
                  child: Row(
                    children: [
                      const Icon(Icons.archive_rounded),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(b.fileName, style: theme.textTheme.titleMedium),
                            Text(
                              '$dt • ${(b.sizeBytes / 1024).toStringAsFixed(1)} KB',
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
