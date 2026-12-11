import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';

/// Alcance de una edición sobre una tarea que se repite (research R6). No
/// existe "todas": reescribiría ocurrencias pasadas (US3-5).
enum EditScope { soloEsta, estaYSiguientes }

/// Lo que el formulario necesita para editar una ocurrencia de una
/// recurrente: la tarea, la ocurrencia y el alcance elegido.
class TaskEditRequest {
  const TaskEditRequest({
    required this.tarea,
    required this.ocurrencia,
    required this.alcance,
  });

  final LocalTask tarea;
  final Occurrence ocurrencia;
  final EditScope alcance;
}

/// Pregunta qué se edita de una ocurrencia. "Esta y las siguientes" solo se
/// ofrece si [permiteSiguientes] (la ocurrencia es de hoy o posterior); si no, se
/// explica por qué con [sinSiguientes] (por defecto, que ya pasó).
/// Devuelve `null` si se cancela.
Future<EditScope?> showEditScopeDialog(
  BuildContext context, {
  required bool permiteSiguientes,
  String titulo = '¿Qué quieres editar?',
  String? sinSiguientes,
}) => showDialog<EditScope>(
  context: context,
  builder: (context) => SimpleDialog(
    title: Text(titulo),
    children: [
      SimpleDialogOption(
        key: const Key('alcance-solo-esta'),
        onPressed: () => Navigator.of(context).pop(EditScope.soloEsta),
        child: const _Opcion(
          'Solo esta',
          'Cambia la fecha, la hora o la duración de esta ocurrencia.',
        ),
      ),
      if (permiteSiguientes)
        SimpleDialogOption(
          key: const Key('alcance-siguientes'),
          onPressed: () => Navigator.of(context).pop(EditScope.estaYSiguientes),
          child: const _Opcion(
            'Esta y las siguientes',
            'Cambia la tarea desde esta ocurrencia en adelante.',
          ),
        )
      else
        Padding(
          key: const Key('alcance-pasada'),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Text(
            sinSiguientes ??
                'Esta ocurrencia ya pasó: solo se puede cambiar ella. '
                    'Las siguientes se editan desde una de hoy o posterior.',
          ),
        ),
      Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextButton(
            key: const Key('alcance-cancelar'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
        ),
      ),
    ],
  ),
);

/// Pide el alcance de editar [ocurrencia] y devuelve la petición para el
/// formulario, o `null` si se cancela. [hoy] decide si se ofrece "esta y las
/// siguientes" (research R6: la fecha original ≥ hoy).
Future<TaskEditRequest?> pedirAlcanceDeEdicion(
  BuildContext context, {
  required LocalTask tarea,
  required Occurrence ocurrencia,
  required LocalDate hoy,
}) async {
  final alcance = await showEditScopeDialog(
    context,
    permiteSiguientes: ocurrencia.occurrenceDate.compareTo(hoy) >= 0,
  );
  if (alcance == null) return null;
  return TaskEditRequest(
    tarea: tarea,
    ocurrencia: ocurrencia,
    alcance: alcance,
  );
}

class _Opcion extends StatelessWidget {
  const _Opcion(this.titulo, this.detalle);

  final String titulo;
  final String detalle;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titulo, style: tema.titleMedium),
        Text(detalle, style: tema.bodyMedium),
      ],
    );
  }
}
