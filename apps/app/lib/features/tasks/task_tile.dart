import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/clock_time.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/groups/catalogo.dart';

/// Duración legible: "45 min", "2 h", "1 h 30 min".
String textoDeDuracion(int minutos) {
  final h = minutos ~/ 60, m = minutos % 60;
  if (h == 0) return '$m min';
  if (m == 0) return '$h h';
  return '$h h $m min';
}

/// Acciones del menú de una fila. `onEditar` nulo la desactiva; `onSaltar`
/// nulo la oculta (solo las recurrentes se pueden saltar); `onAsignarFecha`
/// nulo la oculta (solo las de "Sin fecha" la ofrecen).
class AccionesDeTarea {
  const AccionesDeTarea({
    this.onEditar,
    this.onSaltar,
    this.onAsignarFecha,
    required this.onBorrar,
  });

  final VoidCallback? onEditar;
  final VoidCallback? onSaltar;

  /// Solo en "Sin fecha": elegir la fecha de la tarea.
  final VoidCallback? onAsignarFecha;
  final VoidCallback onBorrar;
}

/// Fila de una tarea u ocurrencia: casilla de completar de un toque, título,
/// hora y duración, y grupo. El color del grupo nunca es la única pista: va
/// acompañado de su icono (o un círculo) y su nombre.
class TaskTile extends StatelessWidget {
  const TaskTile({
    super.key,
    required this.task,
    required this.done,
    required this.onToggle,
    required this.acciones,
    this.grupo,
    this.occurrence,
    this.hoy,
  });

  final LocalTask task;

  /// Ocurrencia que muestra; `null` en la bandeja "Sin fecha".
  final Occurrence? occurrence;
  final bool done;
  final LocalTaskGroup? grupo;
  final VoidCallback onToggle;
  final AccionesDeTarea acciones;

  /// Hoy, para marcar lo que empezó antes y sigue en curso (una ocurrencia de
  /// 23:00 con 120 min vista a las 00:30).
  final LocalDate? hoy;

  /// Hora, duración y, si cruza la medianoche, "termina al día siguiente".
  List<String> get _detalles {
    final o = occurrence;
    if (o == null) return const [];
    final start = o.startTime;
    if (start == null) return [if (o.moved) 'movida'];
    final end = o.endTime, endDate = o.endDate;
    final fin = end != null && end < 1440 ? '–${formatClockTime(end)}' : '';
    return [
      '${formatClockTime(start)}$fin',
      if (o.durationMinutes != null) textoDeDuracion(o.durationMinutes!),
      if (hoy != null && o.date.compareTo(hoy!) < 0)
        'empezó ayer'
      else if (endDate != null && endDate.compareTo(o.date) > 0)
        'termina al día siguiente',
      if (o.moved) 'movida',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final color = colorDeGrupo(grupo, brillo: Theme.of(context).brightness);
    final detalles = _detalles;
    final icono = iconoDeGrupo(grupo?.icon);
    final secundario = tema.textTheme.bodySmall?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );
    return ListTile(
      leading: Checkbox(
        value: done,
        onChanged: (_) => onToggle(),
        semanticLabel: done
            ? 'Marcar como pendiente «${task.title}»'
            : 'Completar «${task.title}»',
      ),
      title: Text(
        task.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: done
            ? TextStyle(
                decoration: TextDecoration.lineThrough,
                color: tema.colorScheme.onSurfaceVariant,
              )
            : null,
      ),
      subtitle: (detalles.isEmpty && grupo == null)
          ? null
          : Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final d in detalles) Text(d, style: secundario),
                if (grupo != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icono ?? Icons.circle, size: 14, color: color),
                      const SizedBox(width: 4),
                      Text(grupo!.name, style: secundario),
                    ],
                  ),
              ],
            ),
      trailing: PopupMenuButton<String>(
        // Nombra la tarea: con un lector de pantalla, varias filas dirían
        // todas "Acciones".
        tooltip: 'Acciones de «${task.title}»',
        onSelected: (v) => switch (v) {
          'editar' => acciones.onEditar?.call(),
          'saltar' => acciones.onSaltar?.call(),
          'fecha' => acciones.onAsignarFecha?.call(),
          _ => acciones.onBorrar(),
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'editar',
            enabled: acciones.onEditar != null,
            child: const Text('Editar'),
          ),
          if (acciones.onSaltar != null)
            const PopupMenuItem(
              value: 'saltar',
              child: Text('Saltar esta vez'),
            ),
          if (acciones.onAsignarFecha != null)
            const PopupMenuItem(value: 'fecha', child: Text('Asignar fecha')),
          const PopupMenuItem(value: 'borrar', child: Text('Borrar tarea')),
        ],
      ),
      onTap: acciones.onEditar,
    );
  }
}
