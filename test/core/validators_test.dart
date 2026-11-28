import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:waxhub_v3/core/auth_errors.dart';
import 'package:waxhub_v3/core/image_utils.dart';
import 'package:waxhub_v3/core/validators.dart';

void main() {
  group('Validators', () {
    test('email', () {
      expect(Validators.email('ana@example.com'), isNull);
      expect(Validators.email('  ana@example.com  '), isNull);
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('ana@'), isNotNull);
      expect(Validators.email('ana example.com'), isNotNull);
    });

    test('password exige 7 caracteres, mayúscula y número', () {
      expect(Validators.password('Abcdef1'), isNull);
      expect(Validators.password('Abc1'), isNotNull);
      expect(Validators.password('abcdefg1'), isNotNull);
      expect(Validators.password('Abcdefgh'), isNotNull);
      expect(Validators.password(null), isNotNull);
    });

    test('username: longitud y caracteres permitidos', () {
      expect(Validators.username('Ana'), isNull);
      expect(Validators.username('DJ Ñu_1.-'), isNull);
      expect(Validators.username('ab'), isNotNull);
      expect(Validators.username('a' * 31), isNotNull);
      expect(Validators.username('ana/luis'), isNotNull);
      expect(Validators.username('ana@home'), isNotNull);
    });

    test('year es opcional pero debe tener cuatro cifras', () {
      expect(Validators.year(''), isNull);
      expect(Validators.year('1981'), isNull);
      expect(Validators.year('81'), isNotNull);
      expect(Validators.year('19a1'), isNotNull);
    });

    test('usernameKey normaliza igual que las reglas de Firestore', () {
      expect(usernameKey('  Ana López '), 'ana lópez');
    });
  });

  test('authErrorMessage traduce los códigos conocidos', () {
    expect(authErrorMessage('wrong-password'), contains('incorrectos'));
    expect(authErrorMessage('email-already-in-use'), contains('registrado'));
    expect(authErrorMessage('algo-raro'), isNotEmpty);
  });

  group('sniffImageType', () {
    Uint8List bytes(List<int> head) =>
        Uint8List.fromList([...head, ...List.filled(16, 0)]);

    test('reconoce JPEG, PNG y WebP por su cabecera', () {
      expect(sniffImageType(bytes([0xFF, 0xD8, 0xFF, 0xE0])), 'image/jpeg');
      expect(
        sniffImageType(bytes([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])),
        'image/png',
      );
      expect(
        sniffImageType(
          Uint8List.fromList([
            0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50, //
          ]),
        ),
        'image/webp',
      );
    });

    test('devuelve null para otros formatos', () {
      expect(sniffImageType(bytes([0x47, 0x49, 0x46, 0x38])), isNull);
      expect(sniffImageType(Uint8List(0)), isNull);
    });
  });
}
