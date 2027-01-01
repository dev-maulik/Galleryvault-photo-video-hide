import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:video_player/video_player.dart';
import '../../gallery/data/device_gallery_repository.dart';
import '../../gallery/presentation/gallery_providers.dart';
import '../../gallery/presentation/widgets/media_info_sheet.dart';

/// Full-featured video player for device videos with seek bar,
/// forward/backward 10s, playback speed, volume, fullscreen, and info.
class VideoPlayerScreen extends ConsumerStatefulWidget {
  const VideoPlayerScreen({
    super.key,
    required this.asset,
  });

  final AssetEntity asset;

  @override
  ConsumerState<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends ConsumerState<VideoPlayerScreen> {
  VideoPlayerController? _controller;
  bool _isInitializing = true;
  String? _error;
  bool _showControls = true;
  bool _isFullScreen = false;
  double _volume = 1.0;
  double _speed = 1.0;

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    try {
      final file = await widget.asset.file;
      if (file == null || !await file.exists()) {
        setState(() {
          _isInitializing = false;
          _error = 'Video file could not be accessed.';
        });
        return;
      }
      final controller = VideoPlayerController.file(file);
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
        _controller = controller;
        _isInitializing = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isInitializing = false;
          _error = 'Unable to play this video format: $e';
        });
      }
    }
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _controller?.dispose();
    super.dispose();
  }

  void _toggleFullScreen() {
    setState(() => _isFullScreen = !_isFullScreen);
    SystemChrome.setEnabledSystemUIMode(
      _isFullScreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  Future<void> _seekBy(Duration offset) async {
    final c = _controller;
    if (c == null) return;
    final target = c.value.position + offset;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (target > c.value.duration ? c.value.duration : target);
    await c.seekTo(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final favourites = ref.watch(favouritesIdsProvider);
    final isFav = favourites.contains(widget.asset.id);
    final c = _controller;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: _isFullScreen && !_showControls
          ? null
          : AppBar(
              backgroundColor: Colors.black.withValues(alpha: 0.6),
              foregroundColor: Colors.white,
              title: Text(
                widget.asset.title ?? 'Video',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
              actions: [
                IconButton(
                  tooltip: isFav ? 'Unfavourite' : 'Favourite',
                  icon: Icon(
                    isFav
                        ? Icons.favorite_rounded
                        : Icons.favorite_outline_rounded,
                    color: isFav ? Colors.redAccent : Colors.white,
                  ),
                  onPressed: () => ref
                      .read(favouritesIdsProvider.notifier)
                      .toggle(widget.asset.id),
                ),
                IconButton(
                  tooltip: 'Share',
                  icon: const Icon(Icons.share_outlined),
                  onPressed: () => ref
                      .read(deviceGalleryRepositoryProvider)
                      .shareAssets([widget.asset]),
                ),
                IconButton(
                  tooltip: 'Video Info',
                  icon: const Icon(Icons.info_outline_rounded),
                  onPressed: () => showMediaInfoSheet(context, widget.asset),
                ),
              ],
            ),
      body: GestureDetector(
        onTap: () => setState(() => _showControls = !_showControls),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (_isInitializing)
              const Center(
                child: CircularProgressIndicator(color: Colors.white),
              )
            else if (_error != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Colors.white70),
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else if (c != null)
              Center(
                child: AspectRatio(
                  aspectRatio: c.value.aspectRatio == 0
                      ? 16 / 9
                      : c.value.aspectRatio,
                  child: VideoPlayer(c),
                ),
              ),
            if (c != null && _showControls)
              Positioned.fill(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.35),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      const Spacer(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          IconButton(
                            iconSize: 36,
                            color: Colors.white,
                            icon: const Icon(Icons.replay_10_rounded),
                            onPressed: () =>
                                _seekBy(const Duration(seconds: -10)),
                          ),
                          const SizedBox(width: 24),
                          IconButton(
                            iconSize: 56,
                            color: Colors.white,
                            icon: Icon(
                              c.value.isPlaying
                                  ? Icons.pause_circle_filled_rounded
                                  : Icons.play_circle_filled_rounded,
                            ),
                            onPressed: () {
                              c.value.isPlaying ? c.pause() : c.play();
                            },
                          ),
                          const SizedBox(width: 24),
                          IconButton(
                            iconSize: 36,
                            color: Colors.white,
                            icon: const Icon(Icons.forward_10_rounded),
                            onPressed: () =>
                                _seekBy(const Duration(seconds: 10)),
                          ),
                        ],
                      ),
                      const Spacer(),
                      SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Slider(
                                value: c.value.position.inMilliseconds
                                    .clamp(0, c.value.duration.inMilliseconds)
                                    .toDouble(),
                                min: 0,
                                max: c.value.duration.inMilliseconds
                                    .toDouble()
                                    .clamp(1, double.infinity),
                                onChanged: (val) {
                                  c.seekTo(
                                    Duration(milliseconds: val.round()),
                                  );
                                },
                              ),
                              Row(
                                children: [
                                  Text(
                                    '${_fmt(c.value.position)} / ${_fmt(c.value.duration)}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const Spacer(),
                                  IconButton(
                                    icon: Icon(
                                      _volume > 0
                                          ? Icons.volume_up_rounded
                                          : Icons.volume_off_rounded,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                                    onPressed: () {
                                      setState(() {
                                        _volume = _volume > 0 ? 0.0 : 1.0;
                                      });
                                      c.setVolume(_volume);
                                    },
                                  ),
                                  PopupMenuButton<double>(
                                    initialValue: _speed,
                                    onSelected: (s) {
                                      setState(() => _speed = s);
                                      c.setPlaybackSpeed(s);
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                          value: 0.5, child: Text('0.5x')),
                                      PopupMenuItem(
                                          value: 1.0, child: Text('1.0x')),
                                      PopupMenuItem(
                                          value: 1.25, child: Text('1.25x')),
                                      PopupMenuItem(
                                          value: 1.5, child: Text('1.5x')),
                                      PopupMenuItem(
                                          value: 2.0, child: Text('2.0x')),
                                    ],
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      child: Text(
                                        '${_speed}x',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: Icon(
                                      _isFullScreen
                                          ? Icons.fullscreen_exit_rounded
                                          : Icons.fullscreen_rounded,
                                      color: Colors.white,
                                    ),
                                    onPressed: _toggleFullScreen,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (d.inHours > 0) return '${d.inHours}:$m:$s';
    return '$m:$s';
  }
}
