// Caché de imágenes y sesión (spec 009, T016; research R9; FR-013). Las fotos del timeline se cargan con
// `Image.network`, que solo guarda en memoria; al cerrar o perder la sesión y al cambiar de cuenta se
// vacía la caché (también las imágenes vivas), para que una cuenta no vea fotos de otra ni queden en
// memoria. Lo vigila `TaskilloApp`; la sesión perdida en segundo plano (`endLostSession`) también la
// vacía.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/timeline/image_caches.dart';

String? _ownerOf(SessionState s) => s is SessionActive ? s.user.id : null;

/// Vacía la caché cada vez que cambia la cuenta de la sesión (cerrar, caducar
/// o entrar con otra).
final imageCacheSessionGuardProvider = Provider<void>((ref) {
  ref.listen<String?>(sessionProvider.select(_ownerOf), (previous, next) {
    if (previous != next) clearImageCaches();
  });
});
