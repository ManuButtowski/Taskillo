import 'package:material_ui/material_ui.dart';

/// Pregunta si se descartan los cambios sin guardar. `true` = descartar.
Future<bool> confirmarDescartar(
  BuildContext context, {
  String mensaje = 'Lo que has cambiado no se guardará.',
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('¿Descartar los cambios?'),
      content: Text(mensaje),
      actions: [
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Seguir editando'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Descartar'),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Envuelve un formulario: con [hayCambios], salir (Esc, Atrás del sistema o
/// `maybePop`) pregunta antes de descartar. Un `Navigator.pop` directo (tras
/// guardar) no pregunta.
class ConfirmarSalida extends StatelessWidget {
  const ConfirmarSalida({
    super.key,
    required this.hayCambios,
    required this.child,
    this.mensaje = 'Lo que has cambiado no se guardará.',
  });

  final bool hayCambios;
  final String mensaje;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: !hayCambios,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        final descartar = await confirmarDescartar(context, mensaje: mensaje);
        if (descartar && navigator.mounted) navigator.pop();
      },
      child: child,
    );
  }
}
