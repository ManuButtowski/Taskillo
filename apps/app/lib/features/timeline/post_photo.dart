// Foto de una publicación o de un completado propio (spec 009, T016, T017 y T019; research R9). La
// URL es la firmada que da la API (300 s) y se pide con `NetworkImage` (caché solo en memoria, ver
// `image_cache_guard.dart`). Guardias:
//  - la petición **nunca** lleva el token de la API (`Authorization`): la URL ya autoriza y el
//    almacenamiento es de otro origen. En release solo se admite `https`;
//  - la foto se pinta **siempre** con `errorBuilder` ([SignedPhoto]): sin él, Flutter informa del
//    fallo con `FlutterError.reportError` y el informe lleva la URL firmada (`X-Amz-Signature`),
//    que llegaría al log también en release (QA del bloque 4, nota).
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/shared/ui/app_icons.dart';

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

/// Imagen de las fotos del timeline en lugar de `postPhotoImage`. Solo para
/// las láminas y los tests (una `MemoryImage`); en la app es `null`.
final postPhotoImageSourceProvider =
    Provider<ImageProvider Function(String url)?>((_) => null);

/// Texto de la foto que no se pudo cargar.
const textoFotoNoCargada = 'No se pudo cargar la foto';

/// Foto firmada en un recuadro 4:3 con fallo propio ("No se pudo cargar la foto"
/// y, con [onRetry], "Reintentar"). Una URL no admitida cuenta como fallo.
class SignedPhoto extends StatelessWidget {
  const SignedPhoto({
    super.key,
    required this.url,
    this.onRetry,
    this.semanticLabel = 'Foto',
    this.image,
    this.onError,
  });

  final String url;
  final VoidCallback? onRetry;

  /// Se llama al pintar el fallo (sin datos del error: llevaría la URL).
  final VoidCallback? onError;
  final String semanticLabel;

  /// Imagen ya resuelta (tests y láminas); si no, [postPhotoImage] de [url].
  final ImageProvider? image;

  @override
  Widget build(BuildContext context) {
    ImageProvider? proveedor = image;
    if (proveedor == null) {
      try {
        proveedor = postPhotoImage(url);
      } on ArgumentError {
        proveedor = null;
      }
    }
    final fallo = PhotoFailure(onRetry: onRetry);
    if (proveedor == null) onError?.call();
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: proveedor == null
            ? fallo
            : Image(
                image: proveedor,
                fit: BoxFit.cover,
                semanticLabel: semanticLabel,
                gaplessPlayback: true,
                loadingBuilder: (context, child, progreso) => progreso == null
                    ? child
                    : ColoredBox(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest,
                        child: const Center(
                          child: SizedBox.square(
                            dimension: 24,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      ),
                // Obligatorio: sin él, el fallo se informa con la URL firmada.
                errorBuilder: (_, _, _) {
                  onError?.call();
                  return fallo;
                },
              ),
      ),
    );
  }
}

/// Recuadro de la foto que no se pudo cargar.
class PhotoFailure extends StatelessWidget {
  const PhotoFailure({super.key, this.onRetry, this.text = textoFotoNoCargada});

  final VoidCallback? onRetry;
  final String text;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return ColoredBox(
      key: const Key('foto-fallo'),
      color: esquema.surfaceContainerHighest,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(AppIcons.photo, color: esquema.onSurfaceVariant),
              const SizedBox(height: 4),
              Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(color: esquema.onSurfaceVariant),
              ),
              if (onRetry != null)
                TextButton(
                  key: const Key('foto-reintentar'),
                  onPressed: onRetry,
                  child: const Text('Reintentar'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Foto de una publicación del timeline: si no carga (p. ej. la URL firmada
/// caducó), avisa una vez con [onFailed] para renovarla, y "Reintentar" la
/// vuelve a pedir (renovando también la URL).
class PostPhoto extends StatefulWidget {
  const PostPhoto({
    super.key,
    required this.url,
    required this.onFailed,
    this.image,
  });

  final String url;

  /// Pide la publicación otra vez para renovar la URL (una vez por URL: lo
  /// controla la fuente, T034).
  final VoidCallback onFailed;

  /// Imagen ya resuelta (tests y láminas).
  final ImageProvider? image;

  @override
  State<PostPhoto> createState() => _PostPhotoState();
}

class _PostPhotoState extends State<PostPhoto> {
  var _intento = 0;
  String? _avisada;

  void _fallo() {
    if (_avisada == widget.url) return;
    _avisada = widget.url;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onFailed();
    });
  }

  void _reintentar() {
    _avisada = null;
    widget.onFailed();
    try {
      PaintingBinding.instance.imageCache.evict(postPhotoImage(widget.url));
    } on ArgumentError {
      // URL no admitida: no hay nada en la caché.
    }
    setState(() => _intento++);
  }

  @override
  Widget build(BuildContext context) => SignedPhoto(
    key: ValueKey((widget.url, _intento)),
    url: widget.url,
    image: widget.image,
    onRetry: _reintentar,
    onError: _fallo,
  );
}
