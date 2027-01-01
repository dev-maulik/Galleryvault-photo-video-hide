import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:photo_manager/photo_manager.dart';
import '../../../core/services/media_permission_service.dart';
import '../data/device_gallery_repository.dart';
import '../domain/gallery_enums.dart';

class MediaPermissionNotifier extends Notifier<MediaPermissionStatus> {
  @override
  MediaPermissionStatus build() {
    Future<void>.microtask(refresh);
    return MediaPermissionStatus.unknown;
  }

  Future<void> refresh() async {
    final status = await ref.read(mediaPermissionServiceProvider).checkStatus();
    state = status;
  }

  Future<MediaPermissionStatus> request() async {
    final status =
        await ref.read(mediaPermissionServiceProvider).requestPermission();
    state = status;
    return status;
  }
}

final mediaPermissionProvider =
    NotifierProvider<MediaPermissionNotifier, MediaPermissionStatus>(
  MediaPermissionNotifier.new,
);

class FavouritesNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    return ref.watch(deviceGalleryRepositoryProvider).getFavouriteIds();
  }

  Future<void> toggle(String assetId) async {
    state = await ref
        .read(deviceGalleryRepositoryProvider)
        .toggleFavourite(assetId);
  }
}

final favouritesIdsProvider =
    NotifierProvider<FavouritesNotifier, Set<String>>(FavouritesNotifier.new);

class GalleryState {
  const GalleryState({
    this.albums = const [],
    this.assets = const [],
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = true,
    this.currentPage = 0,
    this.error,
    this.searchQuery = '',
    this.filter = GalleryFilterType.all,
    this.sortOrder = GallerySortOrder.newest,
    this.viewMode = GalleryViewMode.grid,
    this.selectedIds = const {},
  });

  final List<AssetPathEntity> albums;
  final List<AssetEntity> assets;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final int currentPage;
  final String? error;
  final String searchQuery;
  final GalleryFilterType filter;
  final GallerySortOrder sortOrder;
  final GalleryViewMode viewMode;
  final Set<String> selectedIds;

  bool get isSelectionMode => selectedIds.isNotEmpty;

  GalleryState copyWith({
    List<AssetPathEntity>? albums,
    List<AssetEntity>? assets,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    int? currentPage,
    String? error,
    bool clearError = false,
    String? searchQuery,
    GalleryFilterType? filter,
    GallerySortOrder? sortOrder,
    GalleryViewMode? viewMode,
    Set<String>? selectedIds,
  }) {
    return GalleryState(
      albums: albums ?? this.albums,
      assets: assets ?? this.assets,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      currentPage: currentPage ?? this.currentPage,
      error: clearError ? null : (error ?? this.error),
      searchQuery: searchQuery ?? this.searchQuery,
      filter: filter ?? this.filter,
      sortOrder: sortOrder ?? this.sortOrder,
      viewMode: viewMode ?? this.viewMode,
      selectedIds: selectedIds ?? this.selectedIds,
    );
  }
}

class GalleryNotifier extends Notifier<GalleryState> {
  static const int _pageSize = 60;

  @override
  GalleryState build() {
    final perm = ref.watch(mediaPermissionProvider);
    if (perm == MediaPermissionStatus.granted ||
        perm == MediaPermissionStatus.limited) {
      Future<void>.microtask(loadInitial);
    }
    return const GalleryState();
  }

  Future<void> loadInitial() async {
    if (state.isLoading) return;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final repo = ref.read(deviceGalleryRepositoryProvider);
      final albums = await repo.fetchAlbums();
      if (albums.isEmpty) {
        state = state.copyWith(
          albums: const [],
          assets: const [],
          isLoading: false,
          hasMore: false,
          currentPage: 0,
        );
        return;
      }
      final allAlbum = albums.firstWhere(
        (a) => a.isAll,
        orElse: () => albums.first,
      );
      final assets = await repo.fetchAssets(
        album: allAlbum,
        page: 0,
        pageSize: _pageSize,
        sortOrder: state.sortOrder,
      );
      state = state.copyWith(
        albums: albums,
        assets: assets,
        isLoading: false,
        hasMore: assets.length >= _pageSize,
        currentPage: 0,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: 'Failed to load device media: $e',
      );
    }
  }

  Future<void> loadMore() async {
    if (state.isLoading || state.isLoadingMore || !state.hasMore) return;
    if (state.albums.isEmpty) return;

    state = state.copyWith(isLoadingMore: true);
    try {
      final repo = ref.read(deviceGalleryRepositoryProvider);
      final allAlbum = state.albums.firstWhere(
        (a) => a.isAll,
        orElse: () => state.albums.first,
      );
      final nextPage = state.currentPage + 1;
      final nextAssets = await repo.fetchAssets(
        album: allAlbum,
        page: nextPage,
        pageSize: _pageSize,
        sortOrder: state.sortOrder,
      );
      state = state.copyWith(
        assets: [...state.assets, ...nextAssets],
        isLoadingMore: false,
        hasMore: nextAssets.length >= _pageSize,
        currentPage: nextPage,
      );
    } catch (_) {
      state = state.copyWith(isLoadingMore: false);
    }
  }

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void setFilter(GalleryFilterType filter) {
    state = state.copyWith(filter: filter);
  }

  Future<void> setSortOrder(GallerySortOrder order) async {
    state = state.copyWith(sortOrder: order);
    await loadInitial();
  }

  void toggleViewMode() {
    final next = state.viewMode == GalleryViewMode.grid
        ? GalleryViewMode.list
        : GalleryViewMode.grid;
    state = state.copyWith(viewMode: next);
  }

  void toggleSelection(String id) {
    final next = Set<String>.from(state.selectedIds);
    if (next.contains(id)) {
      next.remove(id);
    } else {
      next.add(id);
    }
    state = state.copyWith(selectedIds: next);
  }

  void clearSelection() {
    state = state.copyWith(selectedIds: const {});
  }

  Future<void> deleteSelected() async {
    final ids = state.selectedIds.toList();
    if (ids.isEmpty) return;
    final deleted =
        await ref.read(deviceGalleryRepositoryProvider).deleteAssets(ids);
    if (deleted.isNotEmpty) {
      final deletedSet = deleted.toSet();
      state = state.copyWith(
        assets: state.assets.where((a) => !deletedSet.contains(a.id)).toList(),
        selectedIds: const {},
      );
    }
  }

  Future<void> shareSelected() async {
    final selected =
        state.assets.where((a) => state.selectedIds.contains(a.id)).toList();
    if (selected.isNotEmpty) {
      await ref.read(deviceGalleryRepositoryProvider).shareAssets(selected);
    }
  }
}

final galleryProvider = NotifierProvider<GalleryNotifier, GalleryState>(
  GalleryNotifier.new,
);
