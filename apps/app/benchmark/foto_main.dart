// Banco de la compresión de la foto (spec 009, T014; research R9). No forma parte de la app ni de la CI.
//
//   flutter run -d windows --profile -t benchmark/foto_main.dart
//   flutter run -d <android> --profile -t benchmark/foto_main.dart
//
// Genera en memoria fotos sintéticas (un degradado con detalle, como una foto de móvil, y ruido puro,
// el peor caso), las comprime con `compressPhoto` varias veces y escribe líneas `BENCH|...` con la
// mediana y el peor tiempo, el tamaño y las dimensiones. Termina el proceso al acabar. Sin red.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:image/image.dart' as img;
import 'package:taskillo/features/completions/photo_compressor.dart';

// ignore: avoid_print
void _p(String linea) => print('BENCH|$linea');

Uint8List _foto(int ancho, int alto, {required bool ruido}) {
  final rnd = Random(7);
  final im = img.Image(width: ancho, height: alto);
  for (final p in im) {
    if (ruido) {
      p
        ..r = rnd.nextInt(256)
        ..g = rnd.nextInt(256)
        ..b = rnd.nextInt(256);
    } else {
      final grano = rnd.nextInt(24) - 12;
      p
        ..r = (p.x * 255 ~/ ancho + grano).clamp(0, 255)
        ..g = (p.y * 255 ~/ alto + grano).clamp(0, 255)
        ..b = ((sin(p.x / 40) * cos(p.y / 55) + 1) * 127 + grano).clamp(0, 255)
            .toInt();
    }
  }
  return img.encodeJpg(im, quality: 92);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _p('plataforma|${Platform.operatingSystem}|${Platform.numberOfProcessors} núcleos');
  for (final (nombre, ancho, alto, ruido) in [
    ('foto 4000x3000', 4000, 3000, false),
    ('foto 3000x4000', 3000, 4000, false),
    ('ruido 4000x3000', 4000, 3000, true),
  ]) {
    final entrada = _foto(ancho, alto, ruido: ruido);
    final tiempos = <int>[];
    Uint8List? salida;
    for (var i = 0; i < 5; i++) {
      final reloj = Stopwatch()..start();
      salida = await compressPhoto(entrada);
      tiempos.add(reloj.elapsedMilliseconds);
    }
    tiempos.sort();
    final dims = img.decodeWebP(salida!)!;
    _p(
      '$nombre|entrada ${entrada.length} B|salida ${salida.length} B|'
      '${dims.width}x${dims.height}|mediana ${tiempos[2]} ms|peor ${tiempos.last} ms',
    );
  }
  _p('fin');
  exit(0);
}
