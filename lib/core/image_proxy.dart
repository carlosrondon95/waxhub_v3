import 'package:flutter/foundation.dart' show kIsWeb;

String proxiedImage(String? original) {
  if (original == null || original.isEmpty) {
    return '';
  }
  
  final secureUrl = original.replaceFirst(RegExp(r'^http:'), 'https:');

  if (kIsWeb) {
    const proxy = 'https://europe-west1-waxhub95.cloudfunctions.net/imageProxy';
    return '$proxy?url=${Uri.encodeComponent(secureUrl)}';
  }
  return secureUrl;
}
