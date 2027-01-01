import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';
import '../../../core/services/native_bridge_service.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../gallery/data/device_gallery_repository.dart';
import '../../gallery/presentation/gallery_providers.dart';
import '../../gallery/presentation/widgets/media_info_sheet.dart';

/// Full-screen photo viewer supporting swipe navigation, pinch-to-zoom,
/// double-tap zoom, favourite, share, delete, info, and wallpaper setting.
class PhotoViewerScreen extends ConsumerStatefulWidget {
  const PhotoViewerScreen({
    super.key,
    required this.assets,
    required this.initialIndex,
  });

  final List<AssetEntity> assets;
  final int initialIndex;

  @override
  ConsumerState<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends ConsumerState<PhotoViewerScreen> {
  late final PageController _pageController;
  late List<AssetEntity> _assets;
  late int _currentIndex;
  bool _isFullScreen = false;
  final TransformationController _zoomController = TransformationController();

  @override
  void initState() {
    super.initState();
    _assets = List<AssetEntity>.from(widget.assets);
    _currentIndex = widget.initialIndex.clamp(0, _assets.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _pageController.dispose();
    _zoomController.dispose();
    super.dispose();
  }

  void _toggleFullScreen() {
    setState(() => _isFullScreen = !_isFullScreen);
    SystemChrome.setEnabledSystemUIMode(
      _isFullScreen ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  void _handleDoubleTap() {
    if (_zoomController.value != Matrix4.identity()) {
      _zoomController.value = Matrix4.identity();
    } else {
      _zoomController.value = Matrix4.diagonal3Values(2.2, 2.2, 1.0);
    }
  }

  AssetEntity get _currentAsset => _assets[_currentIndex];

  @override
  Widget build(BuildContext context) {
    if (_assets.isEmpty) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: Text('No image', style: TextStyle(color: Colors.white)),
        ),
      );
    }

    final favourites = ref.watch(favouritesIdsProvider);
    final isFav = favourites.contains(_currentAsset.id);

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: _isFullScreen
          ? null
          : AppBar(
              backgroundColor: Colors.black.withValues(alpha: 0.55),
              foregroundColor: Colors.white,
              title: Text(
                _currentAsset.title ?? 'Photo',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
              actions: [
                IconButton(
                  tooltip: 'Info',
                  icon: const Icon(Icons.info_outline_rounded),
                  onPressed: () => showMediaInfoSheet(context, _currentAsset),
                ),
                if (!Platform.isIOS)
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert_rounded),
                    onSelected: (value) async {
                      if (value == 'wallpaper') {
                        await _setWallpaper();
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'wallpaper',
                        child: ListTile(
                          leading: Icon(Icons.wallpaper_rounded),
                          title: Text('Set as Wallpaper'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
      body: GestureDetector(
        onTap: _toggleFullScreen,
        onDoubleTap: _handleDoubleTap,
        child: PageView.builder(
          controller: _pageController,
          itemCount: _assets.length,
          onPageChanged: (index) {
            _zoomController.value = Matrix4.identity();
            setState(() => _currentIndex = index);
          },
          itemBuilder: (context, index) {
            final asset = _assets[index];
            return InteractiveViewer(
              transformationController:
                  index == _currentIndex ? _zoomController : null,
              minScale: 1.0,
              maxScale: 4.5,
              child: Center(
                child: AssetEntityImage(
                  asset,
                  isOriginal: true,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white54,
                    size: 48,
                  ),
                ),
              ),
            );
          },
        ),
      ),
      bottomNavigationBar: _isFullScreen
          ? null
          : SafeArea(
              child: Container(
                color: Colors.black.withValues(alpha: 0.65),
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _ViewerAction(
                      icon: isFav
                          ? Icons.favorite_rounded
                          : Icons.favorite_outline_rounded,
                      color: isFav ? Colors.redAccent : Colors.white,
                      label: 'Favourite',
                      onTap: () => ref
                          .read(favouritesIdsProvider.notifier)
                          .toggle(_currentAsset.id),
                    ),
                    _ViewerAction(
                      icon: Icons.share_outlined,
                      label: 'Share',
                      onTap: () => ref
                          .read(deviceGalleryRepositoryProvider)
                          .shareAssets([_currentAsset]),
                    ),
                    _ViewerAction(
                      icon: Icons.delete_outline_rounded,
                      label: 'Delete',
                      onTap: _deleteCurrent,
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Future<void> _setWallpaper() async {
    final file = await _currentAsset.file;
    if (file == null || !mounted) return;
    final ok =
        await ref.read(nativeBridgeServiceProvider).setWallpaper(file.path);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Wallpaper updated successfully'
              : 'Could not set wallpaper on this device',
        ),
      ),
    );
  }

  Future<void> _deleteCurrent() async {
    final confirmed = await showAppConfirmDialog(
      context: context,
      title: 'Delete Photo?',
      message:
          'This will delete "${_currentAsset.title ?? 'this photo'}" from your device gallery.',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    final deleted = await ref
        .read(deviceGalleryRepositoryProvider)
        .deleteAssets([_currentAsset.id]);
    if (deleted.isEmpty || !mounted) return;

    await ref.read(galleryProvider.notifier).loadInitial();
    if (!mounted) return;

    setState(() {
      _assets.removeAt(_currentIndex);
      if (_assets.isEmpty) {
        Navigator.of(context).pop();
      } else if (_currentIndex >= _assets.length) {
        _currentIndex = _assets.length - 1;
      }
    });
  }
}

class _ViewerAction extends StatelessWidget {
  const _ViewerAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = Colors.white,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(color: Colors.white, fontSize: 11.5),
            ),
          ],
        ),
      ),
    );
  }
}
