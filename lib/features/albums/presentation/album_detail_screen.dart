import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:photo_manager/photo_manager.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_loading_state.dart';
import '../../gallery/data/device_gallery_repository.dart';
import '../../gallery/domain/gallery_enums.dart';
import '../../gallery/presentation/gallery_providers.dart';
import '../../gallery/presentation/widgets/media_thumbnail_tile.dart';
import '../../photo_viewer/presentation/photo_viewer_screen.dart';
import '../../video_player/presentation/video_player_screen.dart';

/// Displays all photos and videos inside a specific device album with pagination.
class AlbumDetailScreen extends ConsumerStatefulWidget {
  const AlbumDetailScreen({
    super.key,
    required this.album,
  });

  final AssetPathEntity album;

  @override
  ConsumerState<AlbumDetailScreen> createState() => _AlbumDetailScreenState();
}

class _AlbumDetailScreenState extends ConsumerState<AlbumDetailScreen> {
  final List<AssetEntity> _assets = [];
  bool _isLoading = true;
  bool _hasMore = true;
  int _page = 0;
  static const _pageSize = 60;

  @override
  void initState() {
    super.initState();
    _loadPage(reset: true);
  }

  Future<void> _loadPage({bool reset = false}) async {
    if (reset) {
      _page = 0;
      _assets.clear();
      setState(() => _isLoading = true);
    }
    final items = await ref.read(deviceGalleryRepositoryProvider).fetchAssets(
          album: widget.album,
          page: _page,
          pageSize: _pageSize,
          sortOrder: GallerySortOrder.newest,
        );
    if (!mounted) return;
    setState(() {
      _assets.addAll(items);
      _hasMore = items.length >= _pageSize;
      _page++;
      _isLoading = false;
    });
  }

  void _openAsset(AssetEntity asset) {
    if (asset.type == AssetType.video) {
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (_) => VideoPlayerScreen(asset: asset),
        ),
      );
      return;
    }
    final imageAssets =
        _assets.where((a) => a.type == AssetType.image).toList();
    final idx = imageAssets.indexWhere((a) => a.id == asset.id);
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => PhotoViewerScreen(
          assets: imageAssets,
          initialIndex: idx < 0 ? 0 : idx,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final columns =
        ref.read(preferencesServiceProvider).getGalleryGridColumns();
    final favourites = ref.watch(favouritesIdsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.album.name),
      ),
      body: _isLoading
          ? const AppLoadingState(message: 'Loading album...')
          : _assets.isEmpty
              ? const AppEmptyState(
                  icon: Icons.photo_album_outlined,
                  title: 'Empty Album',
                  subtitle: 'No photos or videos found in this album.',
                )
              : NotificationListener<ScrollNotification>(
                  onNotification: (notification) {
                    if (_hasMore &&
                        notification.metrics.pixels >=
                            notification.metrics.maxScrollExtent - 300) {
                      _loadPage();
                    }
                    return false;
                  },
                  child: GridView.builder(
                    padding: const EdgeInsets.all(10),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 6,
                      mainAxisSpacing: 6,
                    ),
                    itemCount: _assets.length,
                    itemBuilder: (context, index) {
                      final asset = _assets[index];
                      return MediaThumbnailTile(
                        asset: asset,
                        isFavourite: favourites.contains(asset.id),
                        onTap: () => _openAsset(asset),
                      );
                    },
                  ),
                ),
    );
  }
}
