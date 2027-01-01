enum GallerySortOrder {
  newest('Newest First'),
  oldest('Oldest First'),
  nameAsc('Name (A–Z)'),
  nameDesc('Name (Z–A)'),
  sizeDesc('Largest First');

  const GallerySortOrder(this.label);
  final String label;
}

enum GalleryFilterType {
  all('All Media'),
  photos('Photos'),
  videos('Videos'),
  camera('Camera'),
  screenshots('Screenshots');

  const GalleryFilterType(this.label);
  final String label;
}

enum GalleryViewMode {
  grid,
  list,
}
