import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:photo_manager/photo_manager.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../photo_viewer/presentation/photo_viewer_screen.dart';
import '../../ads/presentation/banner_ad_widget.dart';
import '../../video_player/presentation/video_player_screen.dart';
import 'gallery_providers.dart';
import 'widgets/media_thumbnail_tile.dart';

/// Displays all device photos and videos marked as favourite.
class FavouritesScreen extends ConsumerWidget {
  const FavouritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gallery = ref.watch(galleryProvider);
    final favIds = ref.watch(favouritesIdsProvider);
    final favAssets =
        gallery.assets.where((a) => favIds.contains(a.id)).toList();
    final columns = ref.watch(galleryGridColumnsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Favourites'),
      ),
      bottomNavigationBar: const BannerAdWidget(),
      body: favAssets.isEmpty
          ? AppEmptyState(
              icon: Icons.favorite_outline_rounded,
              title: 'No Favourites Yet',
              subtitle:
                  'Tap the heart icon while viewing photos or videos to save them here.',
              actionLabel: 'Browse Gallery',
              onAction: () => context.go(AppRoutes.gallery),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(10),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 6,
                mainAxisSpacing: 6,
              ),
              itemCount: favAssets.length,
              itemBuilder: (context, index) {
                final asset = favAssets[index];
                return MediaThumbnailTile(
                  asset: asset,
                  isFavourite: true,
                  onTap: () {
                    if (asset.type == AssetType.video) {
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute<void>(
                          builder: (_) => VideoPlayerScreen(asset: asset),
                        ),
                      );
                    } else {
                      final images = favAssets
                          .where((a) => a.type == AssetType.image)
                          .toList();
                      final idx = images.indexWhere((a) => a.id == asset.id);
                      Navigator.of(context, rootNavigator: true).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PhotoViewerScreen(
                            assets: images,
                            initialIndex: idx < 0 ? 0 : idx,
                          ),
                        ),
                      );
                    }
                  },
                );
              },
            ),
    );
  }
}
