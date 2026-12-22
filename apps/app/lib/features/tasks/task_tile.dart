import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/clock_time.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/completions/completion_marks.dart';
import 'package:taskillo/features/tasks/cup_marks.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/group_chip.dart';
import 'package:taskillo/sync/outbox.dart';

/// Duración legible: "45 min", "2 h", "1 h 30 min".
String textoDeDuracion(int minutos) {
  final h = minutos ~/ 60, m = minutos % 60;
  if (h == 0) return '$m min';
  if (m == 0) return '$h h';
  return '$h h $m min';
}

/// Horario de una ocurrencia como en las láminas: "09:00 – 11:00" (con
/// duración), "11:15" (sin duración) o "Sin hora".
String textoDeHorario(Occurrence o) {
  final start = o.startTime;
  if (start == null) return 'Sin hora';
  final end = o.endTime;
  if (o.durationMinutes == null || end == null) return formatClockTime(start);
  return '${formatClockTime(start)} – ${formatClockTime(end)}';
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

/// Fila de una tarea u ocurrencia (FR-009, láminas 6, 10 y 11): casilla de
/// completar de un toque, título, horario, etiqueta del grupo, iconos de
/// repetición y alarma, marca "Sin subir" y menú (Editar, "Saltar esta vez",
/// Borrar). Hecha, tachada y atenuada. El color del grupo nunca es la única
/// pista: la etiqueta lleva su nombre.
class TaskTile extends ConsumerStatefulWidget {
  const TaskTile({
    super.key,
    required this.task,
    required this.done,
    required this.onToggle,
    required this.acciones,
    this.grupo,
    this.occurrence,
    this.hoy,
    this.onTap,
    this.showNoGroup = false,
    this.selected = false,
    this.trailing,
    this.copa,
  });

  final LocalTask task;

  /// Copa del completado (spec 007, R12); solo se pinta si la fila está hecha
  /// y vale copa (confirmada o estimada). Sin copa por el tope no se ve nada.
  final CupMark? copa;

  /// Ocurrencia que muestra; `null` en la bandeja "Sin fecha" (sin horario).
  final Occurrence? occurrence;
  final bool done;
  final LocalTaskGroup? grupo;
  final VoidCallback onToggle;
  final AccionesDeTarea acciones;

  /// Hoy, para marcar lo que empezó antes y sigue en curso (una ocurrencia de
  /// 23:00 con 120 min vista a las 00:30).
  final LocalDate? hoy;

  /// Tocar la fila (abrir el detalle). Nulo: abre la edición, si la hay.
  final VoidCallback? onTap;

  /// Muestra "Sin grupo" si la tarea no tiene grupo (bandeja "Sin fecha").
  final bool showNoGroup;

  /// Fila elegida (su detalle está abierto en la vista amplia).
  final bool selected;

  /// Botón propio de la pantalla antes del menú (el de dar fecha en "Sin fecha").
  final Widget? trailing;

  /// Notas tras el horario: cruce de medianoche y ocurrencia movida.
  List<String> get _notas {
    final o = occurrence;
    if (o == null || o.startTime == null) {
      return [if (o?.moved ?? false) 'movida'];
    }
    final endDate = o.endDate;
    return [
      if (hoy != null && o.date.compareTo(hoy!) < 0)
        'empezó ayer'
      else if (endDate != null && endDate.compareTo(o.date) > 0)
        'termina al día siguiente',
      if (o.moved) 'movida',
    ];
  }

  @override
  ConsumerState<TaskTile> createState() => _TaskTileState();

  Widget _construir(
    BuildContext context,
    WidgetRef ref,
    GlobalKey<PopupMenuButtonState<String>> menu,
  ) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final sinSubir = ref.watch(
      pendingTaskIdsProvider.select((s) => s.value?.contains(task.id) ?? false),
    );
    // Publicado o pendiente de publicar (spec 009, FR-004).
    final publicacion = done
        ? ref.watch(
            completionIndexProvider.select((s) {
              final c = s.value?.forOccurrence(task, occurrence);
              return c == null ? PublishState.none : publishStateOf(c);
            }),
          )
        : PublishState.none;
    final atenuado = esquema.onSurfaceVariant;
    final secundario = tema.textTheme.bodySmall!.copyWith(color: atenuado);
    final recurrente = task.recurrenceType != null;
    final conAlarma = task.alarmOffsetMinutes != null || task.alarmTime != null;
    final o = occurrence;
    // Con la letra grande, los iconos bajan a la línea del horario para dejar
    // sitio al horario y a la etiqueta sin cortarlos (FR-025).
    final letraGrande = MediaQuery.textScalerOf(context).scale(14) > 14 * 1.15;
    final iconos = [
      if (recurrente)
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Icon(
            AppIcons.repeats,
            size: 18,
            color: atenuado,
            semanticLabel: 'Se repite',
          ),
        ),
      if (conAlarma)
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Icon(
            AppIcons.alarm,
            size: 18,
            color: atenuado,
            semanticLabel: 'Con alarma',
          ),
        ),
    ];

    final detalles = <Widget>[
      if (o != null) Text(textoDeHorario(o), style: secundario),
      for (final n in _notas) Text(n, style: secundario),
      if (done && (copa?.cup ?? false))
        CupBadge(provisional: copa!.provisional),
      if (publicacion != PublishState.none) PublishBadge(state: publicacion),
      if (grupo != null || showNoGroup)
        grupo == null
            ? Text('Sin grupo', style: secundario)
            : GroupChip.ofGroup(grupo, brightness: tema.brightness),
      if (sinSubir) const _SinSubir(),
      if (letraGrande) ...iconos,
    ];

    final fila = Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
      child: Row(
        children: [
          Checkbox(
            value: done,
            onChanged: (_) => onToggle(),
            semanticLabel: done
                ? 'Marcar como pendiente «${task.title}»'
                : 'Completar «${task.title}»',
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  task.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: tema.textTheme.bodyLarge!.copyWith(
                    fontWeight: FontWeight.w500,
                    decoration: done ? TextDecoration.lineThrough : null,
                    color: done ? atenuado : null,
                  ),
                ),
                if (detalles.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: detalles,
                  ),
                ],
              ],
            ),
          ),
          if (!letraGrande) ...iconos,
          ?trailing,
          PopupMenuButton<String>(
            key: menu,
            // Nombra la tarea: con un lector de pantalla, varias filas dirían
            // todas "Acciones".
            tooltip: 'Acciones de «${task.title}»',
            icon: Icon(AppIcons.more, color: atenuado),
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
                child: const _Opcion(AppIcons.edit, 'Editar'),
              ),
              if (acciones.onSaltar != null)
                const PopupMenuItem(
                  value: 'saltar',
                  child: _Opcion(AppIcons.skip, 'Saltar esta vez'),
                ),
              if (acciones.onAsignarFecha != null)
                const PopupMenuItem(
                  value: 'fecha',
                  child: _Opcion(AppIcons.setDate, 'Asignar fecha'),
                ),
              PopupMenuItem(
                value: 'borrar',
                child: _Opcion(AppIcons.delete, 'Borrar', color: esquema.error),
              ),
            ],
          ),
        ],
      ),
    );

    return Material(
      color: selected ? esquema.primaryContainer : Colors.transparent,
      child: InkWell(
        onTap: onTap ?? acciones.onEditar,
        // Mantener pulsado abre el mismo menú (lámina 11).
        onLongPress: () => menu.currentState?.showButtonMenu(),
        child: fila,
      ),
    );
  }
}

class _TaskTileState extends ConsumerState<TaskTile> {
  final _menu = GlobalKey<PopupMenuButtonState<String>>();

  @override
  Widget build(BuildContext context) => widget._construir(context, ref, _menu);
}

class _Opcion extends StatelessWidget {
  const _Opcion(this.icono, this.texto, {this.color});

  final IconData icono;
  final String texto;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icono, size: 20, color: color),
      const SizedBox(width: 12),
      Text(texto, style: color == null ? null : TextStyle(color: color)),
    ],
  );
}

/// Copa de una fila hecha (spec 007, research R12): trofeo relleno si el
/// servidor la confirmó; contorno y "pendiente" si aún no.
class CupBadge extends StatelessWidget {
  const CupBadge({super.key, required this.provisional});

  final bool provisional;

  @override
  Widget build(BuildContext context) {
    if (!provisional) {
      return Icon(
        AppIcons.trophy,
        key: const Key('copa-conseguida'),
        fill: 1,
        size: 18,
        color: context.tokens.warning,
        semanticLabel: 'Copa conseguida',
      );
    }
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Semantics(
      label: 'Copa pendiente de confirmar',
      excludeSemantics: true,
      child: Row(
        key: const Key('copa-pendiente'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(AppIcons.trophyPending, size: 16, color: color),
          const SizedBox(width: 2),
          Text(
            'pendiente',
            style: Theme.of(context).textTheme.labelMedium!
                .copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

/// Marca de publicado o de publicación pendiente (spec 009, FR-004).
class PublishBadge extends StatelessWidget {
  const PublishBadge({super.key, required this.state});

  final PublishState state;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    final publicado = state == PublishState.published;
    final color = publicado ? esquema.primary : esquema.onSurfaceVariant;
    return Semantics(
      label: publicado ? 'Publicado en el timeline' : 'Publicación pendiente',
      excludeSemantics: true,
      child: Row(
        key: Key('publicacion-${state.name}'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            publicado ? AppIcons.published : AppIcons.publishPending,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 2),
          Text(
            publicado ? 'publicado' : 'por publicar',
            style: Theme.of(context).textTheme.labelMedium!
                .copyWith(color: color),
          ),
        ],
      ),
    );
  }
}

/// Marca "Sin subir" (FR-021, research R13): la tarea tiene cambios en la cola
/// que el servidor aún no ha confirmado. Texto en `warningText` (4,5:1).
class _SinSubir extends StatelessWidget {
  const _SinSubir();

  @override
  Widget build(BuildContext context) {
    final color = context.tokens.warningText;
    return Semantics(
      label: 'Sin subir',
      excludeSemantics: true,
      child: Row(
        key: const Key('marca-sin-subir'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(AppIcons.notUploaded, size: 14, color: color),
          const SizedBox(width: 2),
          Text(
            'Sin subir',
            style: Theme.of(context).textTheme.labelMedium!
                .copyWith(color: color),
          ),
        ],
      ),
    );
  }
}
