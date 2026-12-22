// Navegación de las pantallas sociales (spec 008, research R9).
//
// En amplio, el detalle del amigo va en la columna derecha de la pestaña Social (estado, no una
// ruta, como el detalle de una tarea); en compacto y medio, en su ruta `/social/amigos/:userId`.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/breakpoints.dart';
import 'package:taskillo/features/social/social_providers.dart';

/// Amigo abierto en la columna derecha (amplio). `null` = ninguno. Vuelve a
/// `null` al salir de la sesión o cambiar de cuenta (no pasa a otra cuenta).
final selectedFriendProvider = NotifierProvider<SelectedFriend, String?>(
  SelectedFriend.new,
);

class SelectedFriend extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(socialSessionProvider.select((s) => s?.userId));
    return null;
  }

  // sesión: no añade datos de cuenta (elección síncrona desde la interfaz de la sesión actual)
  void select(String? userId) => state = userId;
}

/// Abre el detalle de [userId].
void abrirAmigo(BuildContext context, String userId) {
  if (windowClassOf(context) == WindowClass.expanded) {
    ProviderScope.containerOf(
      context,
      listen: false,
    ).read(selectedFriendProvider.notifier).select(userId);
  } else {
    context.push('/social/amigos/${Uri.encodeComponent(userId)}');
  }
}

void abrirAnadirAmigo(BuildContext context) => context.push('/social/anadir');

void abrirSolicitudes(BuildContext context) =>
    context.push('/social/solicitudes');
