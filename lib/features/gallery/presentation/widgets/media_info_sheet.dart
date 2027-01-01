import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:photo_manager/photo_manager.dart';

/// Displays detailed metadata for a device photo or video in a modal sheet.
Future<void> showMediaInfoSheet(
  BuildContext context,
  AssetEntity asset,
) async {
  final file = await asset.file;
  final bytes = file != null && await file.exists() ? await file.length() : 0;
  if (!context.mounted) return;

  final sizeLabel = _formatBytes(bytes);
  final dateLabel = DateFormat('MMM d, yyyy • HH:mm').format(
    asset.createDateTime,
  );
  final resolution = '${asset.width} × ${asset.height}';

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Media Details', style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            _InfoRow(label: 'Name', value: asset.title ?? 'Untitled'),
            _InfoRow(
              label: 'Type',
              value: asset.type == AssetType.video ? 'Video' : 'Photo',
            ),
            _InfoRow(label: 'Resolution', value: resolution),
            _InfoRow(label: 'File Size', value: sizeLabel),
            _InfoRow(label: 'Created', value: dateLabel),
            if (asset.relativePath != null)
              _InfoRow(label: 'Folder', value: asset.relativePath!),
            if (file != null) _InfoRow(label: 'Path', value: file.path),
          ],
        ),
      );
    },
  );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyLarge?.copyWith(fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes <= 0) return 'Unknown';
  const units = ['B', 'KB', 'MB', 'GB'];
  var value = bytes.toDouble();
  var idx = 0;
  while (value >= 1024 && idx < units.length - 1) {
    value /= 1024;
    idx++;
  }
  return '${value.toStringAsFixed(idx == 0 ? 0 : 1)} ${units[idx]}';
}
