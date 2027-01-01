import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';
import '../../../core/services/media_permission_service.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_loading_state.dart';
import '../../ads/presentation/banner_ad_widget.dart';
import '../../gallery/presentation/gallery_providers.dart';
import '../../gallery/presentation/widgets/permission_prompt_view.dart';
import 'album_detail_screen.dart';

/// Device albums browser with search, sort, cover thumbnails, and asset counts.
class AlbumsScreen extends ConsumerStatefulWidget {
  const AlbumsScreen({super.key});

  @override
  ConsumerState<AlbumsScreen> createState() => _AlbumsScreenState();
}

class _AlbumsScreenState extends ConsumerState<AlbumsScreen> {
  String _searchQuery = '';
  bool _sortByCount = true;

  @override
  Widget build(BuildContext context) {
    final perm = ref.watch(mediaPermissionProvider);
    final gallery = ref.watch(galleryProvider);

    if (perm != MediaPermissionStatus.granted &&
        perm != MediaPermissionStatus.limited) {
      return Scaffold(
        appBar: AppBar(title: const Text('Albums')),
        body: PermissionPromptView(status: perm),
      );
    }

    final filtered = gallery.albums.where((a) {
      if (_searchQuery.trim().isEmpty) return true;
      return a.name.toLowerCase().contains(_searchQuery.trim().toLowerCase());
    }).toList();

    return Scaffold(
      bottomNavigationBar: const BannerAdWidget(),
      appBar: AppBar(
        title: const Text('Albums'),
        actions: [
          IconButton(
            tooltip: _sortByCount ? 'Sort A–Z' : 'Sort by Count',
            icon: Icon(
              _sortByCount
                  ? Icons.sort_by_alpha_rounded
                  : Icons.format_list_numbered_rounded,
            ),
            onPressed: () => setState(() => _sortByCount = !_sortByCount),
          ),
          IconButton(
            tooltip: 'Refresh Albums',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.read(galleryProvider.notifier).loadInitial(),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search albums...',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _searchQuery = v),
            ),
          ),
          Expanded(
            child: gallery.isLoading
                ? const AppLoadingState(message: 'Loading device albums...')
                : filtered.isEmpty
                    ? const AppEmptyState(
                        icon: Icons.folder_copy_outlined,
                        title: 'No Albums Found',
                        subtitle:
                            'No matching device media folders were found.',
                      )
                    : _AlbumGrid(
                        albums: filtered,
                        sortByName: !_sortByCount,
                      ),
          ),
        ],
      ),
    );
  }
}

class _AlbumGrid extends StatelessWidget {
  const _AlbumGrid({
    required this.albums,
    required this.sortByName,
  });

  final List<AssetPathEntity> albums;
  final bool sortByName;

  @override
  Widget build(BuildContext context) {
    final list = List<AssetPathEntity>.from(albums);
    if (sortByName) {
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.88,
      ),
      itemCount: list.length,
      itemBuilder: (context, index) {
        final album = list[index];
        return _AlbumCard(album: album);
      },
    );
  }
}

class _AlbumCard extends StatelessWidget {
  const _AlbumCard({required this.album});

  final AssetPathEntity album;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: EdgeInsets.zero,
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => AlbumDetailScreen(album: album),
          ),
        );
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: FutureBuilder<List<AssetEntity>>(
              future: album.getAssetListRange(start: 0, end: 1),
              builder: (context, snapshot) {
                final cover =
                    snapshot.hasData && snapshot.data!.isNotEmpty
                        ? snapshot.data!.first
                        : null;
                if (cover == null) {
                  return Container(
                    color: theme.colorScheme.surfaceContainerHighest,
                    child: const Icon(Icons.folder_rounded, size: 42),
                  );
                }
                return AssetEntityImage(
                  cover,
                  isOriginal: false,
                  thumbnailSize: const ThumbnailSize.square(300),
                  fit: BoxFit.cover,
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  album.name,
                  style: theme.textTheme.titleMedium?.copyWith(fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                FutureBuilder<int>(
                  future: album.assetCountAsync,
                  builder: (context, snapshot) {
                    final count = snapshot.data ?? 0;
                    return Text(
                      '$count items',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontSize: 12,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
