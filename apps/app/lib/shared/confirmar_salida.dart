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
///
/// Un salto que no pasa por `pop` (`router.go`, como los enlaces del widget y
/// la notificación) tampoco pasa por aquí: quien lo da pregunta antes con
/// [confirmarSalidaPendiente].
class ConfirmarSalida extends StatefulWidget {
  const ConfirmarSalida({
    super.key,
    required this.hayCambios,
    required this.child,
    this.mensaje = 'Lo que has cambiado no se guardará.',
  });

  final bool hayCambios;
  final String mensaje;
  final Widget child;

  /// Formularios montados con cambios, del más antiguo al más reciente.
  static final _conCambios = <_ConfirmarSalidaState>{};

  @override
  State<ConfirmarSalida> createState() => _ConfirmarSalidaState();
}

class _ConfirmarSalidaState extends State<ConfirmarSalida> {
  void _anotar() {
    if (widget.hayCambios) {
      ConfirmarSalida._conCambios.add(this);
    } else {
      ConfirmarSalida._conCambios.remove(this);
    }
  }

  @override
  void initState() {
    super.initState();
    _anotar();
  }

  @override
  void didUpdateWidget(ConfirmarSalida oldWidget) {
    super.didUpdateWidget(oldWidget);
    _anotar();
  }

  @override
  void dispose() {
    ConfirmarSalida._conCambios.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: !widget.hayCambios,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        final descartar = await confirmarDescartar(
          context,
          mensaje: widget.mensaje,
        );
        if (descartar && navigator.mounted) navigator.pop();
      },
      child: widget.child,
    );
  }
}

/// Antes de un salto que no pasa por `pop` (`router.go` desde un enlace del
/// widget o la notificación): si hay un formulario con cambios, pregunta como
/// al salir de él. `true` = se puede seguir (no había cambios o se descartan);
/// `false` = el usuario sigue editando y no se navega (QA 006, bloque 5,
/// hallazgo 2).
Future<bool> confirmarSalidaPendiente() async {
  final formulario = ConfirmarSalida._conCambios.lastOrNull;
  if (formulario == null || !formulario.mounted) return true;
  return confirmarDescartar(
    formulario.context,
    mensaje: formulario.widget.mensaje,
  );
}
