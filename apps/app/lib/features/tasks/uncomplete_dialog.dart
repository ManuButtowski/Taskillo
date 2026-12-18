// Confirmar el desmarcado de un completado con parte social (spec 009, T017; FR-005; texto de
// contracts/api.md §6): desmarcar retira la publicación y borra sus me gusta, comentarios, el
// comentario y la foto.
import 'package:material_ui/material_ui.dart';

const textoConfirmarDesmarcar =
    'Desmarcarla retira la publicación y borra sus me gusta, comentarios, '
    'el comentario y la foto.';

/// `true` si se confirma.
Future<bool> confirmarDesmarcar(BuildContext context, String titulo) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('desmarcar-dialogo'),
        title: Text('¿Desmarcar «$titulo»?'),
        content: const Text(textoConfirmarDesmarcar),
        actions: [
          TextButton(
            key: const Key('desmarcar-cancelar'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            key: const Key('desmarcar-confirmar'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Desmarcar'),
          ),
        ],
      ),
    ) ??
    false;
