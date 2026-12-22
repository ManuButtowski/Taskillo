// Vaciado de la caché de imágenes del motor (spec 009, T016; research R9). Sin dependencias de la
// app: lo usan el vigilante de la sesión (`image_cache_guard.dart`) y la sesión perdida en segundo
// plano (`BackgroundServices.endLostSession`).
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/painting.dart';

/// Vacía la caché de imágenes, también las imágenes vivas. Sin binding (un
/// aislado de segundo plano que no pinta) no hay nada que vaciar.
void clearImageCaches() {
  try {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
  } on Object catch (e) {
    debugPrint('imágenes: no hay caché que vaciar (${e.runtimeType})');
  }
}
