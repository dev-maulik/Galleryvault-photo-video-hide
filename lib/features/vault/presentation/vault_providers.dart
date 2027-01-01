import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:photo_manager/photo_manager.dart';
import '../../authentication/presentation/auth_providers.dart';
import '../data/vault_repository.dart';
import '../domain/vault_models.dart';

enum VaultSortOrder {
  newest('Newest'),
  oldest('Oldest'),
  nameAsc('Name (A–Z)'),
  sizeDesc('Size');

  const VaultSortOrder(this.label);
  final String label;
}

class VaultState {
  const VaultState({
    this.items = const [],
    this.albums = const [],
    this.totalBytes = 0,
    this.isLoading = false,
    this.searchQuery = '',
    this.selectedType,
    this.selectedAlbumId,
    this.sortOrder = VaultSortOrder.newest,
    this.selectedIds = const {},
  });

  final List<VaultMediaItem> items;
  final List<VaultAlbum> albums;
  final int totalBytes;
  final bool isLoading;
  final String searchQuery;
  final VaultMediaType? selectedType;
  final String? selectedAlbumId;
  final VaultSortOrder sortOrder;
  final Set<String> selectedIds;

  bool get isSelectionMode => selectedIds.isNotEmpty;

  List<VaultMediaItem> get filteredItems {
    final q = searchQuery.trim().toLowerCase();
    final list = items.where((item) {
      if (selectedType != null && item.mediaType != selectedType) return false;
      if (selectedAlbumId != null && item.albumId != selectedAlbumId) {
        return false;
      }
      if (q.isNotEmpty && !item.originalName.toLowerCase().contains(q)) {
        return false;
      }
      return true;
    }).toList();

    switch (sortOrder) {
      case VaultSortOrder.newest:
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case VaultSortOrder.oldest:
        list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      case VaultSortOrder.nameAsc:
        list.sort((a, b) => a.originalName
            .toLowerCase()
            .compareTo(b.originalName.toLowerCase()));
      case VaultSortOrder.sizeDesc:
        list.sort((a, b) => b.fileSize.compareTo(a.fileSize));
    }
    return list;
  }

  VaultState copyWith({
    List<VaultMediaItem>? items,
    List<VaultAlbum>? albums,
    int? totalBytes,
    bool? isLoading,
    String? searchQuery,
    VaultMediaType? selectedType,
    bool clearType = false,
    String? selectedAlbumId,
    bool clearAlbum = false,
    VaultSortOrder? sortOrder,
    Set<String>? selectedIds,
  }) {
    return VaultState(
      items: items ?? this.items,
      albums: albums ?? this.albums,
      totalBytes: totalBytes ?? this.totalBytes,
      isLoading: isLoading ?? this.isLoading,
      searchQuery: searchQuery ?? this.searchQuery,
      selectedType: clearType ? null : (selectedType ?? this.selectedType),
      selectedAlbumId:
          clearAlbum ? null : (selectedAlbumId ?? this.selectedAlbumId),
      sortOrder: sortOrder ?? this.sortOrder,
      selectedIds: selectedIds ?? this.selectedIds,
    );
  }
}

class VaultNotifier extends Notifier<VaultState> {
  @override
  VaultState build() {
    final auth = ref.watch(authProvider);
    if (auth.isUnlocked) {
      Future<void>.microtask(refresh);
    }
    return const VaultState();
  }

  Future<void> refresh() async {
    final auth = ref.read(authProvider);
    if (!auth.isUnlocked) return;
    state = state.copyWith(isLoading: true);
    final repo = ref.read(vaultRepositoryProvider);
    await repo.cleanupOrphanedTempFiles();
    final items = await repo.fetchMedia(auth.activeScope);
    final albums = await repo.fetchAlbums(auth.activeScope);
    final totalBytes = await repo.getTotalBytesUsed(auth.activeScope);
    state = state.copyWith(
      items: items,
      albums: albums,
      totalBytes: totalBytes,
      isLoading: false,
    );
  }

  Future<List<String>> hideDeviceAssets(
    List<AssetEntity> assets, {
    String? albumId,
    void Function(int completed, int total)? onProgress,
  }) async {
    final auth = ref.read(authProvider);
    final dek = auth.activeDek;
    if (!auth.isUnlocked || dek == null) return const [];

    final repo = ref.read(vaultRepositoryProvider);
    final hiddenAssetIds = <String>[];
    for (var i = 0; i < assets.length; i++) {
      final asset = assets[i];
      await repo.hideDeviceAsset(
        asset: asset,
        scope: auth.activeScope,
        dek: dek,
        albumId: albumId ?? state.selectedAlbumId,
      );
      hiddenAssetIds.add(asset.id);
      onProgress?.call(i + 1, assets.length);
    }
    await refresh();
    return hiddenAssetIds;
  }

  Future<void> importDocumentFiles(List<File> files) async {
    final auth = ref.read(authProvider);
    final dek = auth.activeDek;
    if (!auth.isUnlocked || dek == null) return;

    final repo = ref.read(vaultRepositoryProvider);
    for (final file in files) {
      await repo.importDocumentFile(
        sourceFile: file,
        scope: auth.activeScope,
        dek: dek,
        albumId: state.selectedAlbumId,
      );
    }
    await refresh();
  }

  String? lastError;

  Future<bool> restoreItem(VaultMediaItem item) async {
    lastError = null;
    final authNotifier = ref.read(authProvider.notifier);
    final dek = ref.read(authProvider).activeDek;
    if (dek == null) {
      lastError = 'Vault is locked. Unlock and try again.';
      return false;
    }
    try {
      final ok = await authNotifier.runWithoutAutoLock(
        () => ref
            .read(vaultRepositoryProvider)
            .restoreToDeviceGallery(item: item, dek: dek),
      );
      if (ok) await refresh();
      return ok;
    } catch (e) {
      lastError = e.toString();
      return false;
    }
  }

  Future<void> moveToTrash(VaultMediaItem item) async {
    await ref.read(vaultRepositoryProvider).moveToTrash(item);
    await refresh();
  }

  Future<void> toggleFavourite(VaultMediaItem item) async {
    await ref.read(vaultRepositoryProvider).toggleFavourite(item);
    await refresh();
  }

  Future<void> createAlbum(String name, {String? pin}) async {
    final auth = ref.read(authProvider);
    await ref.read(vaultRepositoryProvider).createAlbum(
          name: name,
          scope: auth.activeScope,
          albumPin: pin,
        );
    await refresh();
  }

  Future<void> renameAlbum(String id, String name) async {
    await ref.read(vaultRepositoryProvider).renameAlbum(id, name);
    await refresh();
  }

  Future<void> deleteAlbum(String id) async {
    await ref.read(vaultRepositoryProvider).deleteAlbum(id);
    if (state.selectedAlbumId == id) {
      state = state.copyWith(clearAlbum: true);
    }
    await refresh();
  }

  void setSearchQuery(String q) => state = state.copyWith(searchQuery: q);

  void setTypeFilter(VaultMediaType? type) {
    if (type == null) {
      state = state.copyWith(clearType: true);
    } else {
      state = state.copyWith(selectedType: type);
    }
  }

  void setSelectedAlbum(String? albumId) {
    if (albumId == null) {
      state = state.copyWith(clearAlbum: true);
    } else {
      state = state.copyWith(selectedAlbumId: albumId);
    }
  }

  void setSortOrder(VaultSortOrder order) =>
      state = state.copyWith(sortOrder: order);

  void toggleSelection(String id) {
    final next = Set<String>.from(state.selectedIds);
    if (next.contains(id)) {
      next.remove(id);
    } else {
      next.add(id);
    }
    state = state.copyWith(selectedIds: next);
  }

  void clearSelection() => state = state.copyWith(selectedIds: const {});
}

final vaultProvider = NotifierProvider<VaultNotifier, VaultState>(
  VaultNotifier.new,
);
