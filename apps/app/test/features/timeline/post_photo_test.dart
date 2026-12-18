// Guardia de la foto de una publicación (spec 009, T016; research R9): la imagen se pide sin el token
// de la API (sin cabeceras propias: la URL firmada ya autoriza y el almacenamiento es de otro origen)
// y en release solo con `https`.
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/features/timeline/post_photo.dart';

void main() {
  const firmada =
      'https://cuenta.r2.cloudflarestorage.com/fotos/p/1.webp?X-Amz-Signature=abc';

  test('la imagen no lleva Authorization ni ninguna otra cabecera', () {
    final img = postPhotoImage(firmada, release: true);
    expect(img, isA<NetworkImage>());
    final net = img as NetworkImage;
    expect(net.headers, isNull);
    expect(net.url, firmada);
  });

  group('esquema', () {
    test('https vale siempre', () {
      expect(validatePhotoUrl(firmada, release: true).scheme, 'https');
    });

    test('http solo fuera de release', () {
      const local = 'http://localhost:9000/fotos/1.webp';
      expect(validatePhotoUrl(local, release: false).scheme, 'http');
      expect(() => validatePhotoUrl(local, release: true), throwsArgumentError);
      expect(() => postPhotoImage(local, release: true), throwsArgumentError);
    });

    for (final mala in [
      'ftp://r2.test/1.webp',
      'file:///C:/fotos/1.webp',
      'data:image/webp;base64,AAAA',
      '/fotos/1.webp',
      'no es una url',
    ]) {
      test('rechaza "$mala"', () {
        expect(
          () => validatePhotoUrl(mala, release: false),
          throwsArgumentError,
        );
      });
    }
  });
}
