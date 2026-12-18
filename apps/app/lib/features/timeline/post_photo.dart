// Foto de una publicación (spec 009, T016; research R9). La URL es la firmada que da la API (300 s) y
// se pide con `NetworkImage` (caché solo en memoria, ver `image_cache_guard.dart`). Guardia: la
// petición **nunca** lleva el token de la API (`Authorization`): la URL ya autoriza y el almacenamiento
// es de otro origen. En release solo se admite `https`.
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/painting.dart';

/// [url] si se puede pedir: `https`, o `http` fuera de release (almacenamiento
/// local de desarrollo). Si no, `ArgumentError`.
Uri validatePhotoUrl(String url, {bool release = kReleaseMode}) {
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasAuthority) {
    throw ArgumentError('URL de la foto no válida');
  }
  final ok = uri.scheme == 'https' || (!release && uri.scheme == 'http');
  if (!ok) throw ArgumentError('URL de la foto sin https');
  return uri;
}

/// Imagen de la foto, sin cabeceras propias.
ImageProvider postPhotoImage(String url, {bool release = kReleaseMode}) =>
    NetworkImage(validatePhotoUrl(url, release: release).toString());
