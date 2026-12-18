// Elegir la foto de un completado (spec 009, T017; research R9): galería en Android y Windows
// (en Windows, el selector de ficheros) y cámara solo en Android, con `image_picker`, tras una
// interfaz propia para que los tests no abran el selector del sistema. La foto elegida se
// comprime con `compressPhoto` antes de guardarla.
import 'package:flutter/foundation.dart'
    show TargetPlatform, Uint8List, defaultTargetPlatform, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'photo_compressor.dart';

/// De dónde sale la foto.
enum PhotoOrigin { gallery, camera }

/// Elige una foto y devuelve sus bytes sin tocar, o `null` si se cancela.
abstract interface class PhotoPicker {
  Future<Uint8List?> pick(PhotoOrigin origin);
}

/// [PhotoPicker] con `image_picker`. En Android limita el lado largo a
/// [kPhotoLongSide] (y convierte HEIC a JPEG); la compresión hace el resto.
class ImagePickerPhotoPicker implements PhotoPicker {
  ImagePickerPhotoPicker([ImagePicker? picker])
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<Uint8List?> pick(PhotoOrigin origin) async {
    final f = await _picker.pickImage(
      source: origin == PhotoOrigin.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxWidth: kPhotoLongSide.toDouble(),
      maxHeight: kPhotoLongSide.toDouble(),
    );
    return f?.readAsBytes();
  }
}

final photoPickerProvider = Provider<PhotoPicker>(
  (ref) => ImagePickerPhotoPicker(),
);

/// Compresor de la foto (WebP por debajo de [kPhotoMaxBytes]); lanza
/// [PhotoCompressionException] si no se puede usar.
final photoCompressorProvider = Provider<Future<Uint8List> Function(Uint8List)>(
  (ref) => compressPhoto,
);

/// La cámara solo se ofrece en Android.
final photoCameraAvailableProvider = Provider<bool>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android,
);

/// Texto de §6 cuando la imagen no se puede usar.
const textoImagenNoAdmitida = 'No se puede usar esta imagen. Prueba con otra.';
