import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/services/remote_config_service.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/widgets/app_card.dart';
import '../../app_icon/presentation/app_icon_screen.dart';
import '../../authentication/data/auth_repository.dart';
import '../../authentication/presentation/auth_providers.dart';
import '../../authentication/presentation/pin_lock_screen.dart';
import '../../backup/presentation/backup_screen.dart';
import '../../intruder_detection/presentation/security_logs_screen.dart';
import '../../subscriptions/data/subscription_service.dart';
import '../../subscriptions/presentation/subscription_screen.dart';
import '../../trash/presentation/trash_screen.dart';

/// Complete Settings screen: Security, Gallery, Vault, and App sections.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late int _gridColumns;

  @override
  void initState() {
    super.initState();
    _gridColumns = ref.read(preferencesServiceProvider).getGalleryGridColumns();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final themeMode = ref.watch(themeModeProvider);
    final isDark = themeMode == ThemeMode.dark;
    final auth = ref.watch(authProvider);
    final sub = ref.watch(subscriptionProvider);
    final dailyNotif = ref.watch(dailyNotificationsEnabledProvider);
    final bioAvailable = ref.watch(biometricAvailableProvider).value ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          _SectionHeader('Security'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.pin_outlined),
                  title: Text(
                    auth.config.isPinConfigured
                        ? 'Change Vault PIN'
                        : 'Set Vault PIN',
                  ),
                  subtitle: Text(
                    Platform.isIOS
                        ? '6-digit Argon2id + Secure Enclave protection'
                        : '6-digit Argon2id + Keystore protection',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    if (!auth.config.isPinConfigured) {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PinLockScreen(
                            mode: PinScreenMode.create,
                            onCancel: () => Navigator.of(context).pop(),
                            onSuccess: () => Navigator.of(context).pop(),
                          ),
                        ),
                      );
                    } else {
                      _showChangePinDialog(context);
                    }
                  },
                ),
                if (bioAvailable && auth.config.isPinConfigured) ...[
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(Icons.fingerprint_rounded),
                    title: const Text('Biometric Unlock'),
                    subtitle: const Text('Fingerprint or Face authentication'),
                    value: auth.config.biometricEnabled,
                    onChanged: (val) => ref
                        .read(authProvider.notifier)
                        .setBiometricEnabled(val),
                  ),
                ],
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: const Text('Auto-Lock Timeout'),
                  subtitle: Text('${auth.config.autoLockSeconds} seconds'),
                  onTap: () => _pickAutoLock(context, auth.config.autoLockSeconds),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.screenshot_monitor_outlined),
                  title: const Text('Screenshot Protection (FLAG_SECURE)'),
                  subtitle: const Text('Block screenshots & recent-app previews'),
                  value: auth.config.screenshotProtection,
                  onChanged: (val) => ref
                      .read(authProvider.notifier)
                      .updateSecuritySettings(screenshotProtection: val),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.calculate_outlined),
                  title: Row(
                    children: [
                      const Flexible(child: Text('Calculator Disguise Mode')),
                      if (!sub.isPro) ...[
                        const SizedBox(width: 8),
                        const _ProBadge(),
                      ],
                    ],
                  ),
                  subtitle: const Text(
                    'Show working calculator; enter secret PIN + "=" to unlock',
                  ),
                  value: auth.calculatorDisguiseEnabled,
                  onChanged: (val) async {
                    if (val) {
                      final isPro =
                          await SubscriptionScreen.requirePro(context, ref);
                      if (!isPro || !context.mounted) return;
                    }
                    await ref
                        .read(authProvider.notifier)
                        .setCalculatorDisguise(val);
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.theater_comedy_outlined),
                  title: Row(
                    children: [
                      const Flexible(child: Text('Decoy Vault PIN')),
                      if (!sub.isPro) ...[
                        const SizedBox(width: 8),
                        const _ProBadge(),
                      ],
                    ],
                  ),
                  subtitle: Text(
                    auth.config.hasDecoyPin
                        ? 'Configured (separate scope & media)'
                        : 'Optional separate vault for plausible deniability',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    final isPro =
                        await SubscriptionScreen.requirePro(context, ref);
                    if (!isPro || !context.mounted) return;
                    await _showDecoyPinDialog(context);
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.apps_rounded),
                  title: Row(
                    children: [
                      const Flexible(child: Text('App Icon Disguise')),
                      if (!sub.isPro) ...[
                        const SizedBox(width: 8),
                        const _ProBadge(),
                      ],
                    ],
                  ),
                  subtitle: const Text('Switch launcher icon & disguise'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    final isPro =
                        await SubscriptionScreen.requirePro(context, ref);
                    if (!isPro || !context.mounted) return;
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AppIconScreen(),
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.security_rounded),
                  title: const Text('Intruder Protection & Logs'),
                  subtitle: const Text('Failed PIN logs & opt-in selfie capture'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SecurityLogsScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
          _SectionHeader('Gallery'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Dark Theme'),
                  subtitle: Text(
                    isDark ? 'Modern dark mode enabled' : 'Light mode enabled',
                  ),
                  secondary: Icon(
                    isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                  ),
                  value: isDark,
                  onChanged: (_) =>
                      ref.read(themeModeProvider.notifier).toggleDarkLight(),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Grid Columns',
                              style: theme.textTheme.titleMedium),
                          Text('$_gridColumns columns',
                              style: theme.textTheme.bodyMedium),
                        ],
                      ),
                      Slider(
                        value: _gridColumns.toDouble(),
                        min: 2,
                        max: 5,
                        divisions: 3,
                        label: '$_gridColumns',
                        onChanged: (val) async {
                          final cols = val.round();
                          setState(() => _gridColumns = cols);
                          await ref
                              .read(galleryGridColumnsProvider.notifier)
                              .setColumns(cols);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
          _SectionHeader('Vault & Backup'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded),
                  title: const Text('Vault Trash'),
                  subtitle: const Text('30-day recovery & permanent delete'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const TrashScreen()),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.backup_outlined),
                  title: Row(
                    children: [
                      const Flexible(
                          child: Text('Encrypted Backup & Restore')),
                      if (!sub.isPro) ...[
                        const SizedBox(width: 8),
                        const _ProBadge(),
                      ],
                    ],
                  ),
                  subtitle: const Text('Local .hiddenbox AES-256-GCM archives'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    final isPro =
                        await SubscriptionScreen.requirePro(context, ref);
                    if (!isPro || !context.mounted) return;
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const BackupScreen(),
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.enhanced_encryption_outlined),
                  title: const Text('Encryption Information'),
                  subtitle: Text(
                    Platform.isIOS
                        ? 'AES-256-GCM • Argon2id • Secure Enclave • Zero Backdoors'
                        : 'AES-256-GCM • Argon2id • Android Keystore • Zero Backdoors',
                  ),
                  onTap: () {
                    showDialog<void>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Encryption Architecture'),
                        content: const Text(
                          '• Every private file & thumbnail is encrypted with AES-256-GCM using a unique random 96-bit nonce.\n'
                          '• Your 6-digit PIN derives a Key Encryption Key via Argon2id with a random 128-bit salt.\n'
                          '• Data Encryption Keys are protected by Android Keystore.\n'
                          '• There is no master backdoor. Losing your PIN makes encrypted media unrecoverable.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            child: const Text('Close'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
          _SectionHeader('App & Pro'),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_active_outlined),
                  title: const Text('Daily Privacy Reminders'),
                  subtitle: const Text(
                    '2 automated reminders daily • 10:00 AM & 8:00 PM',
                  ),
                  value: dailyNotif,
                  onChanged: (enabled) async {
                    final active = await ref
                        .read(dailyNotificationsEnabledProvider.notifier)
                        .setEnabled(enabled);
                    if (!context.mounted) return;
                    if (enabled && !active) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Please allow notifications in system settings to receive daily reminders.',
                          ),
                        ),
                      );
                    }
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.workspace_premium_rounded),
                  title: Text(sub.isPro ? 'HiddenBox Pro (Active)' : 'Upgrade to Pro'),
                  subtitle: Text(
                    Platform.isIOS
                        ? 'App Store subscriptions & Lifetime unlock'
                        : 'Google Play Billing subscriptions & Lifetime unlock',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SubscriptionScreen(),
                    ),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.share_outlined),
                  title: const Text('Share Application'),
                  onTap: () => SharePlus.instance.share(
                    ShareParams(
                      text:
                          'Check out Gallery Vault: HiddenBox — private photo & video vault with AES-256-GCM encryption.',
                    ),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: const Text('Privacy Policy & Terms'),
                  onTap: () {
                    showDialog<void>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Privacy Policy'),
                        content: const Text(
                          'Gallery Vault: HiddenBox processes all photos, videos, and documents locally on your device. '
                          'No private media, PINs, or encryption keys are ever uploaded to external servers.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            child: const Text('Close'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: const Text(AppConstants.appName),
                  subtitle: const Text(
                    'Version ${AppConstants.appVersion} • Tap for config status',
                  ),
                  onTap: () => _showRemoteConfigStatusDialog(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickAutoLock(BuildContext context, int current) async {
    const options = [15, 30, 60, 180, 300];
    final chosen = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Auto-Lock Timeout'),
        children: options
            .map(
              (s) => SimpleDialogOption(
                onPressed: () => Navigator.of(ctx).pop(s),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('$s seconds'),
                    if (s == current) const Icon(Icons.check_rounded, size: 18),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
    if (chosen != null) {
      await ref
          .read(authProvider.notifier)
          .updateSecuritySettings(autoLockSeconds: chosen);
    }
  }

  Future<void> _showChangePinDialog(BuildContext context) async {
    final oldCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Change Vault PIN'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: oldCtrl,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 6,
              decoration: const InputDecoration(labelText: 'Current 6-digit PIN'),
            ),
            TextField(
              controller: newCtrl,
              keyboardType: TextInputType.number,
              obscureText: true,
              maxLength: 6,
              decoration: const InputDecoration(labelText: 'New 6-digit PIN'),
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
            child: const Text('Update'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    if (newCtrl.text.trim().length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('New PIN must be exactly 6 digits.')),
      );
      return;
    }
    final changed = await ref.read(authProvider.notifier).changePin(
          currentPin: oldCtrl.text.trim(),
          newPin: newCtrl.text.trim(),
        );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          changed ? 'Vault PIN updated' : 'Current PIN was incorrect',
        ),
      ),
    );
  }

  Future<void> _showDecoyPinDialog(BuildContext context) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Configure Decoy PIN'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          obscureText: true,
          maxLength: 6,
          decoration: const InputDecoration(
            labelText: '6-digit Decoy PIN',
            helperText: 'Must differ from your Primary PIN',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok != true || ctrl.text.trim().length != 6) return;
    await ref.read(authRepositoryProvider).setupDecoyPin(ctrl.text.trim());
    await ref.read(authProvider.notifier).load();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Decoy Vault PIN configured')),
      );
    }
  }

  Future<void> _showRemoteConfigStatusDialog(BuildContext context) async {
    var refreshing = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final rc = ref.read(remoteConfigServiceProvider);
          final vals = rc.values;
          final err = rc.lastError;
          return AlertDialog(
            title: const Text('App & Remote Config'),
            content: SingleChildScrollView(
              child: Text(
                'App Version: ${AppConstants.appVersion}\n'
                'Fetch Status: ${rc.lastFetchStatus.name}\n'
                'Value Source: ${rc.valueSource.name}\n'
                'Last Fetch: ${rc.lastFetchTime?.toLocal() ?? "Never"}\n'
                'ads_enabled: ${vals.adsEnabled}\n'
                'free_vault_limit_mb: ${vals.freeVaultLimitMb}\n'
                'pro_features_enabled: ${vals.proFeaturesEnabled}'
                '${err != null ? "\n\nError: $err" : ""}',
              ),
            ),
            actions: [
              TextButton(
                onPressed: refreshing
                    ? null
                    : () async {
                        setDialogState(() => refreshing = true);
                        await rc.forceRefresh();
                        ref.read(remoteConfigValuesProvider.notifier).refresh();
                        if (ctx.mounted) {
                          setDialogState(() => refreshing = false);
                        }
                      },
                child: Text(refreshing ? 'Syncing...' : 'Sync Now'),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

class _ProBadge extends StatelessWidget {
  const _ProBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'PRO',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}
