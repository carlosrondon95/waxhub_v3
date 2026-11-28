/// Constantes compartidas de la aplicación.
library;

abstract final class FirestoreCollections {
  static const discos = 'discos';
  static const usuarios = 'usuarios';
  static const usernames = 'usernames';

  /// Subcolección de cada usuario: `usuarios/{uid}/listas`.
  static const listas = 'listas';
}

abstract final class Limits {
  static const nombreMin = 3;
  static const nombreMax = 30;
  static const maxNameChanges = 2;
  static const listaNombreMax = 40;

  /// Tamaño máximo de una imagen subida al BFF (avatar o portada).
  static const imageMaxBytes = 400 * 1024;

  /// Lado máximo, en píxeles, al redimensionar antes de subir.
  static const avatarMaxSide = 512;
  static const coverMaxSide = 1000;

  /// Distancia a la que una tienda se considera "cercana" para avisar.
  static const nearbyShopMeters = 1000.0;
}

abstract final class PrefsKeys {
  static const themeMode = 'theme_mode';
  static const mapRadius = 'map_radius';
  static const mapStyle = 'map_style';
  static const notifyNearbyShops = 'notify_nearby_shops';
  static const notifiedShops = 'notified_shops';
  static const collectionView = 'collection_view';
  static const collectionSort = 'collection_sort';
  static const collectionSortAsc = 'collection_sort_asc';
}
