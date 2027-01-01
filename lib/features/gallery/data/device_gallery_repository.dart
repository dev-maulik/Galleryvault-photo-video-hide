import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/preferences_service.dart';
import '../domain/gallery_enums.dart';

/// Repository for browsing, filtering, sorting, sharing, and deleting
/// real device photos and videos via Android MediaStore (`photo_manager`).
class DeviceGalleryRepository {
  DeviceGalleryRepository(this._prefs);

  final SharedPreferences _prefs;
  static const _favouritesKey = 'device_gallery_favourites';

  Set<String> getFavouriteIds() {
    final list = _prefs.getStringList(_favouritesKey) ?? const [];
    return list.toSet();
  }

  Future<Set<String>> toggleFavourite(String assetId) async {
    final current = getFavouriteIds();
    if (current.contains(assetId)) {
      current.remove(assetId);
    } else {
      current.add(assetId);
    }
    await _prefs.setStringList(_favouritesKey, current.toList());
    return current;
  }

  Future<void> setFavourite(String assetId, bool isFav) async {
    final current = getFavouriteIds();
    if (isFav) {
      current.add(assetId);
    } else {
      current.remove(assetId);
    }
    await _prefs.setStringList(_favouritesKey, current.toList());
  }

  /// Fetches non-empty device albums (folders) with at least 1 asset.
  Future<List<AssetPathEntity>> fetchAlbums({
    RequestType type = RequestType.common,
  }) async {
    final paths = await PhotoManager.getAssetPathList(
      type: type,
      hasAll: true,
      filterOption: FilterOptionGroup(
        orders: [
          const OrderOption(type: OrderOptionType.createDate, asc: false),
        ],
      ),
    );
    final counts = await Future.wait(paths.map((p) => p.assetCountAsync));
    final nonEmpty = <AssetPathEntity>[];
    for (var i = 0; i < paths.length; i++) {
      if (counts[i] > 0) {
        nonEmpty.add(paths[i]);
      }
    }
    return nonEmpty;
  }

  /// Fetches a paginated slice of assets from a given [album] or Recent.
  Future<List<AssetEntity>> fetchAssets({
    required AssetPathEntity album,
    required int page,
    int pageSize = 60,
    GallerySortOrder sortOrder = GallerySortOrder.newest,
  }) async {
    final assets = await album.getAssetListPaged(page: page, size: pageSize);
    return _sortAssets(assets, sortOrder);
  }

  /// Filters assets by search query and filter type.
  List<AssetEntity> filterAssets(
    List<AssetEntity> assets, {
    String query = '',
    GalleryFilterType filter = GalleryFilterType.all,
  }) {
    final q = query.trim().toLowerCase();
    return assets.where((asset) {
      if (filter == GalleryFilterType.photos &&
          asset.type != AssetType.image) {
        return false;
      }
      if (filter == GalleryFilterType.videos &&
          asset.type != AssetType.video) {
        return false;
      }
      if (filter == GalleryFilterType.screenshots) {
        final path = (asset.relativePath ?? '').toLowerCase();
        final title = (asset.title ?? '').toLowerCase();
        if (!path.contains('screenshot') && !title.contains('screenshot')) {
          return false;
        }
      }
      if (filter == GalleryFilterType.camera) {
        final path = (asset.relativePath ?? '').toLowerCase();
        if (!path.contains('dcim') && !path.contains('camera')) {
          return false;
        }
      }
      if (q.isNotEmpty) {
        final title = (asset.title ?? '').toLowerCase();
        final rel = (asset.relativePath ?? '').toLowerCase();
        return title.contains(q) || rel.contains(q);
      }
      return true;
    }).toList();
  }

  List<AssetEntity> _sortAssets(
    List<AssetEntity> assets,
    GallerySortOrder sortOrder,
  ) {
    final copy = List<AssetEntity>.from(assets);
    switch (sortOrder) {
      case GallerySortOrder.newest:
        copy.sort((a, b) => b.createDateTime.compareTo(a.createDateTime));
      case GallerySortOrder.oldest:
        copy.sort((a, b) => a.createDateTime.compareTo(b.createDateTime));
      case GallerySortOrder.nameAsc:
        copy.sort(
          (a, b) => (a.title ?? '').toLowerCase().compareTo(
                (b.title ?? '').toLowerCase(),
              ),
        );
      case GallerySortOrder.nameDesc:
        copy.sort(
          (a, b) => (b.title ?? '').toLowerCase().compareTo(
                (a.title ?? '').toLowerCase(),
              ),
        );
      case GallerySortOrder.sizeDesc:
        copy.sort((a, b) => b.size.longestSide.compareTo(a.size.longestSide));
    }
    return copy;
  }

  /// Shares one or more device assets using Android's native Share sheet.
  Future<void> shareAssets(List<AssetEntity> assets) async {
    final files = <XFile>[];
    for (final asset in assets) {
      final File? file = await asset.file;
      if (file != null && await file.exists()) {
        files.add(XFile(file.path));
      }
    }
    if (files.isNotEmpty) {
      await SharePlus.instance.share(ShareParams(files: files));
    }
  }

  /// Deletes the given asset IDs from Android MediaStore.
  /// Returns the list of IDs that were successfully deleted.
  Future<List<String>> deleteAssets(List<String> ids) async {
    if (ids.isEmpty) return const [];
    final deleted = await PhotoManager.editor.deleteWithIds(ids);
    if (deleted.isNotEmpty) {
      final favs = getFavouriteIds();
      var changed = false;
      for (final id in deleted) {
        if (favs.remove(id)) changed = true;
      }
      if (changed) {
        await _prefs.setStringList(_favouritesKey, favs.toList());
      }
    }
    return deleted;
  }
}

final deviceGalleryRepositoryProvider = Provider<DeviceGalleryRepository>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return DeviceGalleryRepository(prefs);
});
