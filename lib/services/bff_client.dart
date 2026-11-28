import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../core/config.dart';
import '../models/artist_result.dart';
import '../models/release_detail.dart';
import '../models/release_result.dart';
import '../models/shop.dart';

/// Error devuelto por el BFF o producido al intentar alcanzarlo.
class BffException implements Exception {
  final int status;
  final String code;
  final String message;

  const BffException(this.status, this.code, this.message);

  /// Mensaje apto para mostrar al usuario.
  String get userMessage {
    switch (code) {
      case 'network':
        return 'No se pudo conectar con el servidor. Revisa tu conexión.';
      case 'unauthorized':
      case 'forbidden':
        return 'Tu sesión no es válida. Vuelve a iniciar sesión.';
      case 'rate_limited':
        return 'Demasiadas peticiones. Espera un momento e inténtalo de nuevo.';
      case 'payload_too_large':
        return 'La imagen es demasiado grande.';
      case 'unsupported_media_type':
        return 'Formato de imagen no admitido. Usa JPG, PNG o WebP.';
      case 'upstream_error':
        return 'El servicio externo no responde. Inténtalo más tarde.';
      default:
        return 'Algo ha fallado. Inténtalo de nuevo.';
    }
  }

  @override
  String toString() => 'BffException($status, $code): $message';
}

typedef TokenProvider = Future<String?> Function();

/// Cliente HTTP del BFF (Cloudflare Worker). Es la única puerta de la app
/// hacia Discogs, OpenStreetMap y el almacén de imágenes.
class BffClient {
  BffClient({
    http.Client? httpClient,
    String? baseUrl,
    TokenProvider? tokenProvider,
  }) : _http = httpClient ?? http.Client(),
       _base = baseUrl ?? AppConfig.bffUrl,
       _token = tokenProvider ?? _firebaseToken;

  static const _timeout = Duration(seconds: 20);

  final http.Client _http;
  final String _base;
  final TokenProvider _token;

  static Future<String?> _firebaseToken() async =>
      FirebaseAuth.instance.currentUser?.getIdToken();

  // ───────────────────────────── Discogs ─────────────────────────────

  Future<List<ArtistResult>> searchArtists(String q) async {
    final json = await _getJson('/v1/discogs/artists', {'q': q.trim()});
    return _results(json, ArtistResult.fromJson);
  }

  Future<List<ReleaseResult>> searchReleases({
    required int artistId,
    required String q,
  }) async {
    final json = await _getJson('/v1/discogs/releases', {
      'artistId': '$artistId',
      'q': q.trim(),
    });
    return _results(json, ReleaseResult.fromJson);
  }

  Future<ReleaseDetail> fetchRelease(int id) async =>
      ReleaseDetail.fromJson(await _getJson('/v1/discogs/releases/$id'));

  // ───────────────────────────── Tiendas ─────────────────────────────

  Future<List<Shop>> nearbyShops({
    required double lat,
    required double lng,
    required int radius,
  }) async {
    final json = await _getJson('/v1/shops', {
      'lat': lat.toStringAsFixed(5),
      'lng': lng.toStringAsFixed(5),
      'radius': '$radius',
    });
    return _results(json, Shop.fromJson);
  }

  // ───────────────────────────── Imágenes ─────────────────────────────

  /// Sube el avatar y devuelve su URL pública.
  Future<String> uploadAvatar(Uint8List bytes, String contentType) =>
      _upload('PUT', '/v1/media/avatar', bytes, contentType);

  /// Sube una portada manual y devuelve su URL pública.
  Future<String> uploadCover(Uint8List bytes, String contentType) =>
      _upload('POST', '/v1/media/covers', bytes, contentType);

  /// `true` si la URL apunta a una imagen guardada en nuestro BFF. Se mira
  /// solo la ruta: la misma imagen puede haberse guardado con otro dominio
  /// (web en dominio propio, móvil con el de Netlify).
  bool isOwnMedia(String url) =>
      Uri.tryParse(url)?.path.startsWith('/v1/media/') ?? false;

  /// Borra una portada propia. No hace nada con URLs externas (Discogs).
  Future<void> deleteCover(String url) async {
    final path = Uri.tryParse(url)?.path ?? '';
    if (!path.startsWith('/v1/media/covers/')) return;
    await _send('DELETE', _uri(path));
  }

  /// Borra todas las imágenes del usuario (al eliminar la cuenta).
  Future<void> deleteAllMedia() => _send('DELETE', _uri('/v1/media'));

  // ───────────────────────────── Interno ─────────────────────────────

  Uri _uri(String path, [Map<String, String>? query]) {
    final uri = Uri.parse('$_base$path');
    return query == null ? uri : uri.replace(queryParameters: query);
  }

  List<T> _results<T>(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) parse,
  ) {
    final raw = json['results'];
    if (raw is! List) return const [];
    return [
      for (final e in raw)
        if (e is Map) parse(Map<String, dynamic>.from(e)),
    ];
  }

  Future<Map<String, dynamic>> _getJson(
    String path, [
    Map<String, String>? query,
  ]) async {
    final res = await _send('GET', _uri(path, query));
    return _decode(res);
  }

  Future<String> _upload(
    String method,
    String path,
    Uint8List bytes,
    String contentType,
  ) async {
    final res = await _send(
      method,
      _uri(path),
      body: bytes,
      contentType: contentType,
    );
    final url = _decode(res)['url'];
    if (url is! String || url.isEmpty) {
      throw const BffException(502, 'upstream_error', 'Respuesta sin URL');
    }
    return url;
  }

  Map<String, dynamic> _decode(http.Response res) {
    try {
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      if (body is Map<String, dynamic>) return body;
    } on FormatException {
      // Se trata abajo como respuesta inválida.
    }
    throw BffException(res.statusCode, 'upstream_error', 'Respuesta inválida');
  }

  Future<http.Response> _send(
    String method,
    Uri uri, {
    Uint8List? body,
    String? contentType,
  }) async {
    final token = await _token();
    final request = http.Request(method, uri);
    request.headers['Accept'] = 'application/json';
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (contentType != null) request.headers['Content-Type'] = contentType;
    if (body != null) request.bodyBytes = body;

    final http.Response res;
    try {
      res = await http.Response.fromStream(
        await _http.send(request).timeout(_timeout),
      );
    } on TimeoutException {
      throw const BffException(0, 'network', 'Tiempo de espera agotado');
    } on http.ClientException catch (e) {
      throw BffException(0, 'network', e.message);
    } on Exception catch (e) {
      // SocketException y similares (no existen en web, de ahí el genérico).
      throw BffException(0, 'network', e.toString());
    }

    if (res.statusCode >= 200 && res.statusCode < 300) return res;
    throw _error(res);
  }

  BffException _error(http.Response res) {
    try {
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      final error = body is Map ? body['error'] : null;
      if (error is Map) {
        return BffException(
          res.statusCode,
          error['code'] as String? ?? 'unknown',
          error['message'] as String? ?? '',
        );
      }
    } on FormatException {
      // Cuerpo no JSON: se usa el código genérico de abajo.
    }
    final code = switch (res.statusCode) {
      401 => 'unauthorized',
      403 => 'forbidden',
      404 => 'not_found',
      413 => 'payload_too_large',
      415 => 'unsupported_media_type',
      429 => 'rate_limited',
      _ => 'upstream_error',
    };
    return BffException(res.statusCode, code, 'HTTP ${res.statusCode}');
  }
}

/// Mensaje para el usuario a partir de cualquier error de red o del BFF.
String describeError(Object error) =>
    error is BffException
        ? error.userMessage
        : 'Algo ha fallado. Inténtalo de nuevo.';
