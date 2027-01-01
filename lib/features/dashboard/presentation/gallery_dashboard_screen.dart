import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:photo_manager/photo_manager.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/media_permission_service.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/app_dialogs.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/app_error_state.dart';
import '../../../core/widgets/app_loading_state.dart';
import '../../gallery/data/device_gallery_repository.dart';
import '../../gallery/domain/gallery_enums.dart';
import '../../gallery/presentation/gallery_providers.dart';
import '../../gallery/presentation/widgets/media_thumbnail_tile.dart';
import '../../gallery/presentation/widgets/permission_prompt_view.dart';
import '../../ads/data/ad_service.dart';
import '../../ads/presentation/banner_ad_widget.dart';
import '../../photo_viewer/presentation/photo_viewer_screen.dart';
import '../../video_player/presentation/video_player_screen.dart';

/// Main Gallery dashboard with real MediaStore photos/videos, filters, search,
/// sort, grid/list toggle, multi-select actions, and vault quick-access.
class GalleryDashboardScreen extends ConsumerWidget {
  const GalleryDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final perm = ref.watch(mediaPermissionProvider);
    final gallery = ref.watch(galleryProvider);
    final favourites = ref.watch(favouritesIdsProvider);
    final repo = ref.read(deviceGalleryRepositoryProvider);
    final columns = ref.watch(galleryGridColumnsProvider);

    if (perm == MediaPermissionStatus.unknown) {
      return const Scaffold(
        body: AppLoadingState(message: 'Checking media permissions...'),
      );
    }

    if (perm != MediaPermissionStatus.granted &&
        perm != MediaPermissionStatus.limited) {
      return Scaffold(
        appBar: AppBar(title: const Text(AppConstants.appShortName)),
        body: PermissionPromptView(status: perm),
      );
    }

    final filteredAssets = repo.filterAssets(
      gallery.assets,
      query: gallery.searchQuery,
      filter: gallery.filter,
    );

    return Scaffold(
      appBar: gallery.isSelectionMode
          ? AppBar(
              leading: IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () =>
                    ref.read(galleryProvider.notifier).clearSelection(),
              ),
              title: Text('${gallery.selectedIds.length} selected'),
              actions: [
                IconButton(
                  tooltip: 'Share Selected',
                  icon: const Icon(Icons.share_outlined),
                  onPressed: () =>
                      ref.read(galleryProvider.notifier).shareSelected(),
                ),
                IconButton(
                  tooltip: 'Favourite Selected',
                  icon: const Icon(Icons.favorite_outline_rounded),
                  onPressed: () async {
                    for (final id in gallery.selectedIds) {
                      await ref
                          .read(favouritesIdsProvider.notifier)
                          .toggle(id);
                    }
                    ref.read(galleryProvider.notifier).clearSelection();
                  },
                ),
                IconButton(
                  tooltip: 'Delete Selected',
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () async {
                    final ok = await showAppConfirmDialog(
                      context: context,
                      title: 'Delete Selected Items?',
                      message:
                          'Delete ${gallery.selectedIds.length} selected items from your device gallery?',
                      confirmLabel: 'Delete',
                      isDestructive: true,
                    );
                    if (ok) {
                      await ref
                          .read(galleryProvider.notifier)
                          .deleteSelected();
                    }
                  },
                ),
              ],
            )
          : AppBar(
              title: const Text(AppConstants.appShortName),
              actions: [
                IconButton(
                  tooltip: gallery.viewMode == GalleryViewMode.grid
                      ? 'List View'
                      : 'Grid View',
                  icon: Icon(
                    gallery.viewMode == GalleryViewMode.grid
                        ? Icons.view_list_rounded
                        : Icons.grid_view_rounded,
                  ),
                  onPressed: () =>
                      ref.read(galleryProvider.notifier).toggleViewMode(),
                ),
                PopupMenuButton<GallerySortOrder>(
                  tooltip: 'Sort Media',
                  icon: const Icon(Icons.sort_rounded),
                  initialValue: gallery.sortOrder,
                  onSelected: (order) =>
                      ref.read(galleryProvider.notifier).setSortOrder(order),
                  itemBuilder: (_) => GallerySortOrder.values
                      .map(
                        (o) => PopupMenuItem(
                          value: o,
                          child: Text(o.label),
                        ),
                      )
                      .toList(),
                ),
                IconButton(
                  tooltip: 'Open Vault',
                  icon: const Icon(Icons.lock_outline_rounded),
                  onPressed: () => context.go(AppRoutes.vault),
                ),
              ],
            ),
      body: NotificationListener<ScrollNotification>(
        onNotification: (notification) {
          if (notification.metrics.pixels >=
              notification.metrics.maxScrollExtent - 350) {
            ref.read(galleryProvider.notifier).loadMore();
          }
          return false;
        },
        child: RefreshIndicator(
          onRefresh: () => ref.read(galleryProvider.notifier).loadInitial(),
          child: CustomScrollView(
            slivers: [
              // Search Bar
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search photos, videos, or folders...',
                      prefixIcon: Icon(Icons.search_rounded),
                      isDense: true,
                    ),
                    onChanged: (val) =>
                        ref.read(galleryProvider.notifier).setSearchQuery(val),
                  ),
                ),
              ),

              // Vault & Summary Cards
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      AppCard(
                        onTap: () => context.go(AppRoutes.vault),
                        padding: const EdgeInsets.all(14),
                        backgroundColor: Theme.of(context)
                            .colorScheme
                            .primaryContainer
                            .withValues(alpha: 0.3),
                        borderColor:
                            AppColors.primaryPurple.withValues(alpha: 0.35),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                gradient: AppColors.brandGradient,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.enhanced_encryption_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Private Encrypted Vault',
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                  Text(
                                    'Tap to lock & hide sensitive media',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: StatCard(
                              title: 'Loaded Media',
                              value: '${gallery.assets.length}',
                              icon: Icons.photo_library_rounded,
                              accentColor: AppColors.primaryPurple,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: StatCard(
                              title: 'Albums',
                              value: '${gallery.albums.length}',
                              icon: Icons.folder_copy_rounded,
                              accentColor: AppColors.primaryIndigo,
                              onTap: () => context.go(AppRoutes.albums),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: StatCard(
                              title: 'Favourites',
                              value: '${favourites.length}',
                              icon: Icons.favorite_rounded,
                              accentColor: AppColors.accentBlue,
                              onTap: () => context.go(AppRoutes.favourites),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // Filter Chips
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 52,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    scrollDirection: Axis.horizontal,
                    itemCount: GalleryFilterType.values.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final f = GalleryFilterType.values[index];
                      final selected = gallery.filter == f;
                      return ChoiceChip(
                        label: Text(f.label),
                        selected: selected,
                        onSelected: (_) =>
                            ref.read(galleryProvider.notifier).setFilter(f),
                      );
                    },
                  ),
                ),
              ),

              if (gallery.isLoading)
                const SliverFillRemaining(
                  child: AppLoadingState(message: 'Loading device gallery...'),
                )
              else if (gallery.error != null)
                SliverFillRemaining(
                  child: AppErrorState(
                    title: 'Gallery Error',
                    message: gallery.error!,
                    onRetry: () =>
                        ref.read(galleryProvider.notifier).loadInitial(),
                  ),
                )
              else if (filteredAssets.isEmpty)
                const SliverFillRemaining(
                  child: AppEmptyState(
                    icon: Icons.photo_outlined,
                    title: 'No Media Found',
                    subtitle:
                        'No photos or videos match your current filter or search.',
                  ),
                )
              else if (gallery.viewMode == GalleryViewMode.grid)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                  sliver: SliverGrid(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final asset = filteredAssets[index];
                        final isSelected =
                            gallery.selectedIds.contains(asset.id);
                        return MediaThumbnailTile(
                          asset: asset,
                          isSelected: isSelected,
                          selectionMode: gallery.isSelectionMode,
                          isFavourite: favourites.contains(asset.id),
                          onLongPress: () => ref
                              .read(galleryProvider.notifier)
                              .toggleSelection(asset.id),
                          onTap: () {
                            if (gallery.isSelectionMode) {
                              ref
                                  .read(galleryProvider.notifier)
                                  .toggleSelection(asset.id);
                            } else {
                              _openAsset(context, ref, filteredAssets, asset);
                            }
                          },
                        );
                      },
                      childCount: filteredAssets.length,
                    ),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 5,
                      mainAxisSpacing: 5,
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  sliver: SliverList.separated(
                    itemCount: filteredAssets.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final asset = filteredAssets[index];
                      final date = DateFormat('MMM d, yyyy')
                          .format(asset.createDateTime);
                      return AppCard(
                        padding: const EdgeInsets.all(8),
                        onTap: () =>
                            _openAsset(context, ref, filteredAssets, asset),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 58,
                              height: 58,
                              child: MediaThumbnailTile(
                                asset: asset,
                                isFavourite: favourites.contains(asset.id),
                                onTap: () =>
                                    _openAsset(context, ref, filteredAssets, asset),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    asset.title ?? 'Untitled',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$date • ${asset.width}×${asset.height}',
                                    style:
                                        Theme.of(context).textTheme.bodyMedium,
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                      );
                    },
                  ),
                ),

              if (gallery.isLoadingMore)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const BannerAdWidget(),
    );
  }

  Future<void> _openAsset(
    BuildContext context,
    WidgetRef ref,
    List<AssetEntity> allAssets,
    AssetEntity asset,
  ) async {
    if (asset.type == AssetType.video) {
      await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (_) => VideoPlayerScreen(asset: asset),
        ),
      );
      await ref.read(adServiceProvider).showInterstitialIfReady();
      return;
    }
    final images = allAssets.where((a) => a.type == AssetType.image).toList();
    final idx = images.indexWhere((a) => a.id == asset.id);
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => PhotoViewerScreen(
          assets: images,
          initialIndex: idx < 0 ? 0 : idx,
        ),
      ),
    );
    await ref.read(adServiceProvider).showInterstitialIfReady();
  }
}
