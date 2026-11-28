import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import 'constants.dart';

/// Imagen lista para subir al BFF: dentro del límite de tamaño y con su tipo.
class PreparedImage {
  final Uint8List bytes;
  final String contentType;

  const PreparedImage(this.bytes, this.contentType);
}

/// La imagen no se pudo dejar por debajo del tamaño máximo o no es válida.
class ImageException implements Exception {
  final String message;
  const ImageException(this.message);
}

/// Detecta el tipo real de una imagen por sus primeros bytes.
String? sniffImageType(Uint8List b) {
  if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
    return 'image/jpeg';
  }
  if (b.length >= 8 &&
      b[0] == 0x89 &&
      b[1] == 0x50 &&
      b[2] == 0x4E &&
      b[3] == 0x47) {
    return 'image/png';
  }
  if (b.length >= 12 &&
      b[0] == 0x52 &&
      b[1] == 0x49 &&
      b[2] == 0x46 &&
      b[3] == 0x46 &&
      b[8] == 0x57 &&
      b[9] == 0x45 &&
      b[10] == 0x42 &&
      b[11] == 0x50) {
    return 'image/webp';
  }
  return null;
}

/// Abre la galería y devuelve la imagen ya reducida, o `null` si se cancela.
Future<PreparedImage?> pickPreparedImage({required int maxSide}) async {
  final file = await ImagePicker().pickImage(
    source: ImageSource.gallery,
    maxWidth: maxSide.toDouble(),
    maxHeight: maxSide.toDouble(),
    imageQuality: 85,
  );
  if (file == null) return null;
  return prepareImage(await file.readAsBytes(), maxSide: maxSide);
}

/// Deja la imagen por debajo de [maxBytes]. Si ya cumple, se sube tal cual;
/// si no, se reduce y se recodifica como JPEG.
Future<PreparedImage> prepareImage(
  Uint8List bytes, {
  required int maxSide,
  int maxBytes = Limits.imageMaxBytes,
}) async {
  final type = sniffImageType(bytes);
  if (type != null && bytes.length <= maxBytes) {
    return PreparedImage(bytes, type);
  }

  final result = await compute(_reencode, (bytes, maxSide, maxBytes));
  if (result == null) {
    throw const ImageException(
      'No se pudo leer la imagen. Usa un archivo JPG, PNG o WebP.',
    );
  }
  if (result.isEmpty) {
    throw const ImageException('La imagen es demasiado grande.');
  }
  return PreparedImage(result, 'image/jpeg');
}

/// Devuelve `null` si no se puede decodificar y vacío si no cabe en el límite.
Uint8List? _reencode((Uint8List, int, int) job) {
  final (bytes, maxSide, maxBytes) = job;
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;

  var side = maxSide;
  for (var attempt = 0; attempt < 4; attempt++) {
    final longest =
        decoded.width > decoded.height ? decoded.width : decoded.height;
    final image =
        longest > side
            ? img.copyResize(
              decoded,
              width: decoded.width >= decoded.height ? side : null,
              height: decoded.height > decoded.width ? side : null,
              interpolation: img.Interpolation.average,
            )
            : decoded;
    for (final quality in const [82, 68, 55]) {
      final out = img.encodeJpg(image, quality: quality);
      if (out.length <= maxBytes) return out;
    }
    side = (side * 0.75).round();
  }
  return Uint8List(0);
}
