import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/native_bridge_service.dart';
import '../../../core/widgets/app_card.dart';
import '../../subscriptions/presentation/subscription_screen.dart';

class AppIconOption {
  const AppIconOption({
    required this.alias,
    required this.label,
    required this.subtitle,
    required this.icon,
  });

  final String alias;
  final String label;
  final String subtitle;
  final IconData icon;
}

/// Allows switching Android launcher activity-alias icons to disguise the app.
class AppIconScreen extends ConsumerStatefulWidget {
  const AppIconScreen({super.key});

  @override
  ConsumerState<AppIconScreen> createState() => _AppIconScreenState();
}

class _AppIconScreenState extends ConsumerState<AppIconScreen> {
  String _activeAlias = 'DefaultAlias';
  bool _loading = true;

  static const _options = [
    AppIconOption(
      alias: 'DefaultAlias',
      label: 'Original HiddenBox',
      subtitle: 'Default Gallery Vault icon & label',
      icon: Icons.shield_rounded,
    ),
    AppIconOption(
      alias: 'CalculatorAlias',
      label: 'Calculator',
      subtitle: 'Disguise launcher icon as Calculator',
      icon: Icons.calculate_rounded,
    ),
    AppIconOption(
      alias: 'NotesAlias',
      label: 'Notes',
      subtitle: 'Disguise launcher icon as Notes',
      icon: Icons.note_alt_rounded,
    ),
    AppIconOption(
      alias: 'WeatherAlias',
      label: 'Weather',
      subtitle: 'Disguise launcher icon as Weather',
      icon: Icons.wb_sunny_rounded,
    ),
    AppIconOption(
      alias: 'CalendarAlias',
      label: 'Calendar',
      subtitle: 'Disguise launcher icon as Calendar',
      icon: Icons.calendar_month_rounded,
    ),
    AppIconOption(
      alias: 'FilesAlias',
      label: 'Files',
      subtitle: 'Disguise launcher icon as Files',
      icon: Icons.folder_rounded,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final active =
        await ref.read(nativeBridgeServiceProvider).getActiveAppIcon();
    if (!mounted) return;
    setState(() {
      _activeAlias = active;
      _loading = false;
    });
  }

  Future<void> _select(String alias) async {
    if (alias != 'DefaultAlias') {
      final isPro = await SubscriptionScreen.requirePro(context, ref);
      if (!isPro || !mounted) return;
    }
    final ok = await ref.read(nativeBridgeServiceProvider).setAppIcon(alias);
    if (!mounted) return;
    if (ok) {
      setState(() => _activeAlias = alias);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'App icon updated. Some launchers may take a few seconds to refresh.',
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not switch app icon on this device.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('App Icon Disguise')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                AppCard(
                  child: Text(
                    'Choose an alternate launcher name & icon to disguise HiddenBox. You can always restore Original HiddenBox here.',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(height: 14),
                ..._options.map((opt) {
                  final selected = opt.alias == _activeAlias;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      onTap: () => _select(opt.alias),
                      borderColor: selected ? theme.colorScheme.primary : null,
                      child: Row(
                        children: [
                          Icon(
                            opt.icon,
                            size: 28,
                            color: selected
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(opt.label,
                                    style: theme.textTheme.titleMedium),
                                Text(opt.subtitle,
                                    style: theme.textTheme.bodyMedium),
                              ],
                            ),
                          ),
                          if (selected)
                            Icon(
                              Icons.check_circle_rounded,
                              color: theme.colorScheme.primary,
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
