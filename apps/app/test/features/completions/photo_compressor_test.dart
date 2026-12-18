// Compresión de la foto de un completado (spec 009, T014; research R9). Se decodifica con el códec
// de Flutter (aplica la orientación EXIF y devuelve píxeles sin metadatos) y se codifica a WebP con
// pérdida y sin alfa con `image`, por debajo de 280 000 bytes (margen sobre los 300 000 del
// servidor). El códec del motor solo corre en tiempo real: cada caso va en `tester.runAsync`.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:taskillo/features/completions/photo_compressor.dart';

final _contrato = '${Directory.current.path}/../../packages/contrato/casos';

/// Trozos RIFF de un WebP (sin validar más: eso lo hace el servidor).
List<String> _trozos(Uint8List webp) {
  expect(ascii.decode(webp.sublist(0, 4)), 'RIFF');
  expect(ascii.decode(webp.sublist(8, 12)), 'WEBP');
  final datos = ByteData.sublistView(webp);
  final trozos = <String>[];
  var i = 12;
  while (i + 8 <= webp.length) {
    trozos.add(latin1.decode(webp.sublist(i, i + 4)));
    final tam = datos.getUint32(i + 4, Endian.little);
    i += 8 + tam + (tam.isOdd ? 1 : 0);
  }
  expect(i, webp.length, reason: 'los trozos cubren el fichero entero');
  return trozos;
}

/// JPEG de [ancho]×[alto] con la mitad izquierda roja y la derecha azul, con
/// EXIF de cámara, GPS y orientación 6 (girar 90° a la derecha para verla).
Uint8List _jpegConExif(int ancho, int alto) {
  final im = img.Image(width: ancho, height: alto);
  for (final p in im) {
    final izquierda = p.x < ancho ~/ 2;
    p
      ..r = izquierda ? 220 : 20
      ..g = 20
      ..b = izquierda ? 20 : 220;
  }
  im.exif.imageIfd
    ..orientation = 6
    ..make = 'SECRETO-CAMARA'
    ..model = 'SECRETO-MODELO';
  im.exif.gpsIfd
    ..gpsLatitudeRef = 'N'
    ..gpsLatitude = 40.4168
    ..gpsLongitudeRef = 'W'
    ..gpsLongitude = 3.7038;
  final jpeg = img.encodeJpg(im, quality: 90);
  expect(
    latin1.decode(jpeg).contains('SECRETO-CAMARA'),
    isTrue,
    reason: 'el JPEG de partida lleva el EXIF',
  );
  return jpeg;
}

img.Image _decodificar(Uint8List webp) => img.decodeWebP(webp)!;

/// Sin alfa: el bitstream es `VP8 ` sin trozo `ALPH` (lo mira [_trozos]) y
/// todos los píxeles decodificados son opacos.
void _opaca(img.Image im) {
  expect(im.every((p) => p.a == p.maxChannelValue), isTrue);
}

void main() {
  testWidgets(
    'JPEG con EXIF de GPS y orientación 6: WebP simple sin metadatos, '
    'girado y con el lado largo en 1600',
    (tester) async {
      final jpeg = _jpegConExif(2400, 1200);
      final webp = (await tester.runAsync(() => compressPhoto(jpeg)))!;

      expect(webp.length, lessThan(kPhotoMaxBytes));
      expect(kPhotoMaxBytes, 280000);
      expect(_trozos(webp), ['VP8 ']);
      final texto = latin1.decode(webp);
      for (final prohibido in [
        'EXIF',
        'Exif',
        'XMP ',
        'ICCP',
        'SECRETO-CAMARA',
        'SECRETO-MODELO',
      ]) {
        expect(texto.contains(prohibido), isFalse, reason: prohibido);
      }

      final im = _decodificar(webp);
      // Girada: 1200×2400 con el lado largo reducido a 1600.
      expect((im.width, im.height), (800, 1600));
      _opaca(im);
      // La mitad izquierda (roja) queda arriba tras girar 90° a la derecha.
      final arriba = im.getPixel(400, 200);
      final abajo = im.getPixel(400, 1400);
      expect(arriba.r, greaterThan(150), reason: 'arriba es rojo: $arriba');
      expect(arriba.b, lessThan(100));
      expect(abajo.b, greaterThan(150), reason: 'abajo es azul: $abajo');
      expect(abajo.r, lessThan(100));
    },
  );

  testWidgets('una imagen pequeña no se agranda', (tester) async {
    final im = img.Image(width: 300, height: 200);
    img.fill(im, color: img.ColorRgb8(10, 200, 10));
    final webp = (await tester.runAsync(
      () => compressPhoto(img.encodePng(im)),
    ))!;
    final salida = _decodificar(webp);
    expect((salida.width, salida.height), (300, 200));
  });

  // Spec 009, T034 (punto 5): el destino se calcula con los dos lados y un
  // mínimo de 1 px; una imagen muy alargada no se queda en 0 px.
  for (final (ancho, alto, esperado) in [
    (20000, 10, (1600, 1)),
    (10, 20000, (1, 1600)),
  ]) {
    testWidgets('$ancho×$alto → ${esperado.$1}×${esperado.$2}, WebP simple', (
      tester,
    ) async {
      final im = img.Image(width: ancho, height: alto);
      img.fill(im, color: img.ColorRgb8(200, 30, 30));
      final webp = (await tester.runAsync(
        () => compressPhoto(img.encodePng(im)),
      ))!;
      expect(_trozos(webp), ['VP8 ']);
      final salida = _decodificar(webp);
      expect((salida.width, salida.height), esperado);
    });
  }

  test('fitLongSide: proporcional y con un mínimo de 1 px', () {
    expect(fitLongSide(20000, 10, 1600), (1600, 1));
    expect(fitLongSide(40000, 10, 1600), (1600, 1)); // 0,4 px sin el mínimo
    expect(fitLongSide(10, 20000, 1600), (1, 1600));
    expect(fitLongSide(2400, 1200, 1600), (1600, 800));
    expect(fitLongSide(1200, 2400, 1280), (640, 1280));
  });

  testWidgets('PNG con transparencia: sin alfa, sobre blanco', (tester) async {
    final im = img.Image(width: 400, height: 400, numChannels: 4);
    for (final p in im) {
      final opaco = p.x < 200;
      p
        ..r = opaco ? 10 : 0
        ..g = opaco ? 10 : 0
        ..b = opaco ? 200 : 0
        ..a = opaco ? 255 : 0;
    }
    final png = img.encodePng(im);
    final webp = (await tester.runAsync(() => compressPhoto(png)))!;

    expect(_trozos(webp), ['VP8 ']);
    final salida = _decodificar(webp);
    _opaca(salida);
    final transparente = salida.getPixel(300, 200);
    expect(
      [transparente.r, transparente.g, transparente.b].every((c) => c > 230),
      isTrue,
      reason: 'lo transparente queda blanco: $transparente',
    );
    final opaco = salida.getPixel(100, 200);
    expect(opaco.b, greaterThan(150));
  });

  testWidgets('ruido de 4000×3000: baja calidad y tamaño hasta quedar por '
      'debajo de 280 000 bytes', (tester) async {
    final rnd = Random(9);
    final im = img.Image(width: 4000, height: 3000);
    for (final p in im) {
      p
        ..r = rnd.nextInt(256)
        ..g = rnd.nextInt(256)
        ..b = rnd.nextInt(256);
    }
    final jpeg = img.encodeJpg(im, quality: 95);
    final webp = (await tester.runAsync(() => compressPhoto(jpeg)))!;

    expect(webp.length, lessThan(kPhotoMaxBytes));
    expect(_trozos(webp), ['VP8 ']);
    final salida = _decodificar(webp);
    expect(max(salida.width, salida.height), lessThanOrEqualTo(1600));
    expect(salida.width / salida.height, closeTo(4 / 3, 0.01));
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('bytes que no son una imagen: error tipado', (tester) async {
    for (final bytes in [
      Uint8List(0),
      Uint8List.fromList(utf8.encode('no soy una imagen')),
      // Un JPEG cortado: solo la cabecera.
      _jpegConExif(64, 32).sublist(0, 40),
    ]) {
      final error = await tester.runAsync(() async {
        try {
          await compressPhoto(bytes);
          return null;
        } on PhotoCompressionException catch (e) {
          return e;
        }
      });
      expect(error, isA<PhotoCompressionException>());
      expect(error!.reason, PhotoCompressionFailure.undecodable);
    }
  });

  // La foto de muestra del contrato (`packages/contrato/casos/fotos/app-comprimida.webp`) la generó
  // este compresor y el servidor la acepta (test de la API de T005, `fotos.json`). Aquí se comprueba
  // que el compresor sigue produciendo la misma estructura. Para regenerarla:
  // `ACTUALIZAR_FOTO_CONTRATO=1 flutter test test/features/completions/photo_compressor_test.dart`.
  testWidgets('produce la estructura de la foto de muestra del contrato', (
    tester,
  ) async {
    final muestra = File('$_contrato/fotos/app-comprimida.webp');
    final webp = (await tester.runAsync(
      () => compressPhoto(_jpegConExif(1200, 900)),
    ))!;
    if (Platform.environment['ACTUALIZAR_FOTO_CONTRATO'] == '1') {
      muestra.writeAsBytesSync(webp);
    }

    final casos =
        (jsonDecode(File('$_contrato/fotos.json').readAsStringSync())
                as Map<String, Object?>)['casos']!
            as List;
    final caso = casos.cast<Map<String, Object?>>().singleWhere(
      (c) => c['fichero'] == 'app-comprimida.webp',
    );
    expect(caso['esperado'], 'valida');
    expect(caso['trozosTrasSanear'], ['VP8 ']);

    final guardada = muestra.readAsBytesSync();
    expect(_trozos(guardada), ['VP8 ']);
    expect(_trozos(webp), _trozos(guardada));
    final a = _decodificar(webp);
    final b = _decodificar(guardada);
    expect((a.width, a.height), (b.width, b.height));
  });
}
