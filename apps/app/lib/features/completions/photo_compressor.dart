// Compresión de la foto de un completado (spec 009, research R9). La foto sale del dispositivo ya
// reducida y sin metadatos:
//
// 1. El códec del motor de Flutter (`ui.instantiateImageCodecWithSize`) decodifica, aplica la
//    orientación EXIF y reduce el lado largo a 1600 px. Devuelve píxeles: el EXIF (GPS, cámara), el
//    XMP y el perfil de color se quedan en el fichero original.
// 2. `image` (Dart puro) codifica WebP con pérdida y sin alfa (lo transparente queda blanco) en un
//    aislado (`Isolate.run`). Si no baja de [kPhotoMaxBytes], prueba calidad 80 → 60 → 40 y, después,
//    lado largo 1280 y 1024.
//
// El servidor vuelve a validar y sanear (`apps/api/src/photos/`), con un tope de 300 000 bytes.
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

/// Tope de la foto comprimida: margen sobre los 300 000 bytes del servidor.
const int kPhotoMaxBytes = 280000;

/// Lado largo máximo de la foto.
const int kPhotoLongSide = 1600;

/// Lados largos y calidades que se prueban, en orden, hasta bajar del tope.
const List<int> _sides = [kPhotoLongSide, 1280, 1024];
const List<int> _qualities = [80, 60, 40];

enum PhotoCompressionFailure {
  /// El formato no se puede decodificar (HEIC en Windows, un fichero que no
  /// es una imagen…): "No se puede usar esta imagen".
  undecodable,

  /// Ni con el menor tamaño y la menor calidad baja del tope.
  tooLarge,
}

class PhotoCompressionException implements Exception {
  const PhotoCompressionException(this.reason);

  final PhotoCompressionFailure reason;

  @override
  String toString() => 'PhotoCompressionException(${reason.name})';
}

/// Comprime [input] (JPEG, PNG, WebP…) a un WebP simple (`VP8 `) de menos de
/// [kPhotoMaxBytes]. Lanza [PhotoCompressionException].
Future<Uint8List> compressPhoto(Uint8List input) async {
  final pixels = await _decode(input);
  final result = await Isolate.run(() => _encode(pixels));
  if (result == null) {
    throw const PhotoCompressionException(PhotoCompressionFailure.tooLarge);
  }
  return result;
}

/// Tamaño de [width]×[height] con el lado largo en [longSide], proporcional y
/// con un mínimo de 1 px en cada lado.
(int, int) fitLongSide(int width, int height, int longSide) {
  if (width >= height) {
    return (longSide, max(1, (height * longSide / width).round()));
  }
  return (max(1, (width * longSide / height).round()), longSide);
}

/// Píxeles RGB sin alfa, ya orientados y con el lado largo en
/// [kPhotoLongSide] como mucho.
class _Pixels {
  const _Pixels(this.width, this.height, this.rgb);

  final int width;
  final int height;
  final Uint8List rgb;
}

Future<_Pixels> _decode(Uint8List input) async {
  if (input.isEmpty) {
    throw const PhotoCompressionException(PhotoCompressionFailure.undecodable);
  }
  ui.Codec? codec;
  ui.Image? image;
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(input);
    codec = await ui.instantiateImageCodecWithSize(
      buffer,
      // Los dos lados, con un mínimo de 1 px (T034): con un solo lado, una
      // imagen muy alargada (20000×10) se quedaba en 0 px de alto.
      getTargetSize: (width, height) {
        if (max(width, height) <= kPhotoLongSide) return ui.TargetImageSize();
        final (w, h) = fitLongSide(width, height, kPhotoLongSide);
        return ui.TargetImageSize(width: w, height: h);
      },
    );
    image = (await codec.getNextFrame()).image;
    // Premultiplicado: componer sobre blanco es sumar lo que falta de alfa.
    final data = await image.toByteData();
    if (data == null) throw StateError('sin píxeles');
    final rgba = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    final rgb = Uint8List(image.width * image.height * 3);
    for (var i = 0, j = 0; i < rgba.length; i += 4, j += 3) {
      final transparent = 255 - rgba[i + 3];
      rgb[j] = rgba[i] + transparent;
      rgb[j + 1] = rgba[i + 1] + transparent;
      rgb[j + 2] = rgba[i + 2] + transparent;
    }
    return _Pixels(image.width, image.height, rgb);
  } on PhotoCompressionException {
    rethrow;
  } catch (_) {
    throw const PhotoCompressionException(PhotoCompressionFailure.undecodable);
  } finally {
    image?.dispose();
    codec?.dispose();
  }
}

/// En el aislado: WebP con pérdida, bajando calidad y tamaño hasta el tope.
/// `null` si ni así.
Uint8List? _encode(_Pixels pixels) {
  final original = img.Image.fromBytes(
    width: pixels.width,
    height: pixels.height,
    bytes: pixels.rgb.buffer,
    numChannels: 3,
  );
  final long = max(original.width, original.height);
  for (final side in _sides) {
    if (side < long || side == _sides.first) {
      final (w, h) = fitLongSide(original.width, original.height, side);
      final im = side >= long
          ? original
          : img.copyResize(
              original,
              width: w,
              height: h,
              interpolation: img.Interpolation.average,
            );
      for (final quality in _qualities) {
        final webp = img.encodeWebP(im, lossless: false, quality: quality);
        if (webp.length < kPhotoMaxBytes) return webp;
      }
    }
  }
  return null;
}
