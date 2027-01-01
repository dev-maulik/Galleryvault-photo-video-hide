import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_loading_state.dart';
import '../../vault/data/vault_repository.dart';
import '../../vault/domain/vault_models.dart';
import '../../subscriptions/presentation/subscription_screen.dart';
import '../data/intruder_service.dart';

/// Displays failed PIN attempt logs and optional opt-in intruder photos.
class SecurityLogsScreen extends ConsumerStatefulWidget {
  const SecurityLogsScreen({super.key});

  @override
  ConsumerState<SecurityLogsScreen> createState() => _SecurityLogsScreenState();
}

class _SecurityLogsScreenState extends ConsumerState<SecurityLogsScreen> {
  List<SecurityLogModel> _logs = [];
  bool _loading = true;
  late bool _intruderEnabled;

  @override
  void initState() {
    super.initState();
    _intruderEnabled = ref.read(intruderServiceProvider).isEnabled();
    _load();
  }

  Future<void> _load() async {
    final logs = await ref.read(vaultRepositoryProvider).fetchSecurityLogs();
    if (!mounted) return;
    setState(() {
      _logs = logs;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Security & Intruder Logs'),
        actions: [
          if (_logs.isNotEmpty)
            IconButton(
              tooltip: 'Clear Logs',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () async {
                final ok = await showAppConfirmDialog(
                  context: context,
                  title: 'Clear Security Logs?',
                  message: 'Delete all recorded security events?',
                  confirmLabel: 'Clear',
                  isDestructive: true,
                );
                if (!ok) return;
                await ref.read(vaultRepositoryProvider).clearSecurityLogs();
                await _load();
              },
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: AppCard(
              padding: EdgeInsets.zero,
              child: SwitchListTile(
                title: const Text('Intruder Selfie Capture'),
                subtitle: const Text(
                  'Opt-in: take a front-camera photo after 3 failed PIN attempts',
                ),
                value: _intruderEnabled,
                onChanged: (val) async {
                  if (val) {
                    final isPro =
                        await SubscriptionScreen.requirePro(context, ref);
                    if (!isPro || !context.mounted) return;
                  }
                  final ok = await ref
                      .read(intruderServiceProvider)
                      .setEnabled(val);
                  if (!context.mounted) return;
                  if (!ok && val) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Camera permission is required for Intruder Selfie.',
                        ),
                      ),
                    );
                    return;
                  }
                  setState(() => _intruderEnabled = val);
                },
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const AppLoadingState(message: 'Loading security logs...')
                : _logs.isEmpty
                    ? const AppEmptyState(
                        icon: Icons.verified_user_outlined,
                        title: 'No Security Events',
                        subtitle:
                            'Failed unlock attempts and intruder alerts will appear here.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _logs.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final log = _logs[index];
                          final dt = DateFormat('MMM d, yyyy • HH:mm:ss').format(
                            DateTime.fromMillisecondsSinceEpoch(
                              log.attemptTimestamp,
                            ),
                          );
                          final hasPhoto = log.intruderPhotoPath != null &&
                              File(log.intruderPhotoPath!).existsSync();

                          return AppCard(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                if (hasPhoto)
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Image.file(
                                      File(log.intruderPhotoPath!),
                                      width: 48,
                                      height: 48,
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                else
                                  Icon(
                                    Icons.warning_amber_rounded,
                                    color: theme.colorScheme.error,
                                    size: 30,
                                  ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        log.eventType == 'INTRUDER_PHOTO'
                                            ? 'Intruder Photo Captured'
                                            : 'Failed PIN Attempt (#${log.attemptCount})',
                                        style: theme.textTheme.titleMedium,
                                      ),
                                      Text(dt, style: theme.textTheme.bodyMedium),
                                      if (log.details != null)
                                        Text(
                                          log.details!,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(fontSize: 12),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
