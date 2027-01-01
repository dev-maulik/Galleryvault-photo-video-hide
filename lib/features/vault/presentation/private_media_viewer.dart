import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_loading_state.dart';
import '../../authentication/presentation/auth_providers.dart';
import '../data/vault_repository.dart';
import '../domain/vault_models.dart';
import 'vault_providers.dart';

/// Decrypts and displays a vaulted photo, video, or document securely.
/// Temporary video files are deleted immediately on dispose.
class PrivateMediaViewer extends ConsumerStatefulWidget {
  const PrivateMediaViewer({
    super.key,
    required this.item,
  });

  final VaultMediaItem item;

  @override
  ConsumerState<PrivateMediaViewer> createState() => _PrivateMediaViewerState();
}

class _PrivateMediaViewerState extends ConsumerState<PrivateMediaViewer> {
  Uint8List? _bytes;
  VideoPlayerController? _videoController;
  File? _tempVideoFile;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _decryptAndLoad();
  }

  Future<void> _decryptAndLoad() async {
    final dek = ref.read(authProvider).activeDek;
    if (dek == null) {
      setState(() {
        _loading = false;
        _error = 'Vault is locked.';
      });
      return;
    }
    final repo = ref.read(vaultRepositoryProvider);
    if (widget.item.mediaType == VaultMediaType.video) {
      final File tempFile;
      try {
        tempFile = await repo.decryptToTempFile(widget.item, dek);
        _tempVideoFile = tempFile;
      } catch (e) {
        if (mounted) {
          setState(() {
            _loading = false;
            _error = 'Decryption failed or integrity check failed: $e';
          });
        }
        return;
      }

      try {
        final controller = VideoPlayerController.file(tempFile);
        await controller.initialize();
        await controller.play();
        controller.addListener(() {
          if (mounted) setState(() {});
        });
        if (!mounted) {
          await controller.dispose();
          return;
        }
        setState(() {
          _videoController = controller;
          _loading = false;
        });
      } catch (e) {
        if (mounted) {
          setState(() {
            _loading = false;
            _error = 'Video playback failed ($e). You can still restore this video to your gallery.';
          });
        }
      }
      return;
    }

    try {
      final bytes = await repo.decryptMediaBytes(widget.item, dek);
      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Decryption failed or integrity check failed: $e';
        });
      }
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    final tmp = _tempVideoFile;
    if (tmp != null && tmp.existsSync()) {
      tmp.deleteSync();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
        title: Text(
          item.originalName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
        actions: [
          IconButton(
            tooltip: 'Restore to Gallery',
            icon: const Icon(Icons.restore_rounded),
            onPressed: () async {
              final ok = await showAppConfirmDialog(
                context: context,
                title: 'Restore Item?',
                message:
                    'Decrypt and restore "${item.originalName}" back to device storage?',
                confirmLabel: 'Restore',
              );
              if (!ok || !context.mounted) return;
              final restored =
                  await ref.read(vaultProvider.notifier).restoreItem(item);
              final err = ref.read(vaultProvider.notifier).lastError;
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      restored
                          ? 'Restored successfully'
                          : (err != null
                              ? 'Restore failed: $err'
                              : 'Restore failed. Encrypted original preserved.'),
                    ),
                  ),
                );
                if (restored) Navigator.of(context).pop();
              }
            },
          ),
          IconButton(
            tooltip: 'Move to Trash',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              await ref.read(vaultProvider.notifier).moveToTrash(item);
              if (context.mounted) Navigator.of(context).pop();
            },
          ),
        ],
      ),
      body: _loading
          ? const AppLoadingState(message: 'Decrypting with AES-256-GCM...')
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: Colors.redAccent),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : _buildBody(),
    );
  }

  Widget _buildBody() {
    if (widget.item.mediaType == VaultMediaType.video &&
        _videoController != null) {
      final c = _videoController!;
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio:
                    c.value.aspectRatio == 0 ? 16 / 9 : c.value.aspectRatio,
                child: VideoPlayer(c),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Row(
              children: [
                IconButton(
                  icon: Icon(
                    c.value.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    color: Colors.white,
                  ),
                  onPressed: () =>
                      c.value.isPlaying ? c.pause() : c.play(),
                ),
                Expanded(
                  child: Slider(
                    value: c.value.position.inMilliseconds
                        .clamp(0, c.value.duration.inMilliseconds)
                        .toDouble(),
                    min: 0,
                    max: c.value.duration.inMilliseconds
                        .toDouble()
                        .clamp(1, double.infinity),
                    onChanged: (v) =>
                        c.seekTo(Duration(milliseconds: v.round())),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (widget.item.mediaType == VaultMediaType.photo && _bytes != null) {
      return InteractiveViewer(
        minScale: 1.0,
        maxScale: 4.5,
        child: Center(
          child: Image.memory(_bytes!, fit: BoxFit.contain),
        ),
      );
    }

    if (widget.item.mimeType.startsWith('text/') && _bytes != null) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: SelectableText(
          utf8.decode(_bytes!, allowMalformed: true),
          style: const TextStyle(color: Colors.white, fontSize: 14),
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.insert_drive_file_rounded,
              size: 64,
              color: Colors.white70,
            ),
            const SizedBox(height: 16),
            Text(
              widget.item.originalName,
              style: const TextStyle(color: Colors.white, fontSize: 16),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Verified & encrypted (${widget.item.mimeType}). Use Restore to export.',
              style: const TextStyle(color: Colors.white60, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
