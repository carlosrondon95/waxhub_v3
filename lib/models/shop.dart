/// Tienda de discos obtenida de OpenStreetMap a través del BFF.
class Shop {
  final String id;
  final String name;
  final double lat;
  final double lng;
  final String? address;
  final String? phone;
  final String? website;
  final String? openingHours;

  /// OSM indica expresamente que vende vinilo.
  final bool vinyl;

  const Shop({
    required this.id,
    required this.name,
    required this.lat,
    required this.lng,
    this.address,
    this.phone,
    this.website,
    this.openingHours,
    this.vinyl = false,
  });

  factory Shop.fromJson(Map<String, dynamic> j) => Shop(
    id: j['id'] as String,
    name: j['name'] as String? ?? 'Tienda de música',
    lat: (j['lat'] as num).toDouble(),
    lng: (j['lng'] as num).toDouble(),
    address: _text(j['address']),
    phone: _text(j['phone']),
    website: _text(j['website']),
    openingHours: _text(j['openingHours']),
    vinyl: j['vinyl'] as bool? ?? false,
  );

  static String? _text(Object? v) =>
      (v is String && v.trim().isNotEmpty) ? v.trim() : null;
}
