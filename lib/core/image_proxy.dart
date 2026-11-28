import 'package:flutter/foundation.dart' show kIsWeb;

import 'config.dart';

const _discogsHosts = {'i.discogs.com', 'img.discogs.com', 'st.discogs.com'};
const _localHosts = {'localhost', '127.0.0.1', '10.0.2.2'};

/// Devuelve la URL lista para pintar una portada.
///
/// En web las imágenes de Discogs no traen cabeceras CORS, así que pasan por
/// el proxy del BFF. En móvil se cargan directamente. Las imágenes propias
/// (subidas al BFF) ya se sirven con CORS y no necesitan proxy.
String proxiedImage(String? original, {bool? isWeb}) {
  final url = normalizeCoverUrl(original);
  if (url.isEmpty) return '';
  if (!(isWeb ?? kIsWeb)) return url;

  final host = Uri.tryParse(url)?.host ?? '';
  if (!_discogsHosts.contains(host)) return url;
  return '${AppConfig.bffUrl}/v1/img?u=${Uri.encodeQueryComponent(url)}';
}

/// Limpia las URLs de portada guardadas por versiones anteriores de la app.
///
/// - Deshace el antiguo proxy de Cloud Functions y recupera la URL original.
/// - Descarta rutas locales, `blob:` y enlaces a Firebase Storage, que ya no
///   existe: devuelve cadena vacía para que se muestre el marcador.
/// - Fuerza HTTPS salvo en hosts de desarrollo.
String normalizeCoverUrl(String? raw) {
  final url = raw?.trim() ?? '';
  if (url.isEmpty) return '';

  final uri = Uri.tryParse(url);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) return '';
  if (uri.host.isEmpty) return '';

  if (uri.host.endsWith('cloudfunctions.net') &&
      uri.path.endsWith('/imageProxy')) {
    return normalizeCoverUrl(uri.queryParameters['url']);
  }

  if (uri.host == 'firebasestorage.googleapis.com' ||
      uri.host.endsWith('.firebasestorage.app') ||
      uri.host.endsWith('.appspot.com')) {
    return '';
  }

  if (uri.scheme == 'http' && !_localHosts.contains(uri.host)) {
    return uri.replace(scheme: 'https').toString();
  }
  return url;
}
