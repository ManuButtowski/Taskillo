// Bandeja "Sin hora" del Cuadrante (FR-008 de la 004, FR-014; láminas 8 y 13): tarjetas
// con la barra del color del grupo, su etiqueta y un asa. Cada una se arrastra al eje
// (mantener pulsado en móvil, arrastrar en escritorio) o se toca para elegir la hora.
// Las hechas se muestran pero no se mueven.
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/groups/catalogo.dart';
import 'package:taskillo/features/tasks/task_actions.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/group_chip.dart';

/// Punto del feedback del arrastre donde queda el puntero: la posición soltada es la
/// del feedback más este desplazamiento.
const anclaDeArrastre = Offset(60, 20);

/// Ancho de una tarjeta de la bandeja horizontal cuando hay más de una.
const _anchoDeTarjeta = 248.0;

/// Bandeja horizontal encima del eje (Cuadrante Día en compacto y medio; lámina 8):
/// "SIN HORA · N" y las tarjetas en fila. Con una sola tarea, la tarjeta ocupa el
/// ancho entero.
class UntimedTray extends StatelessWidget {
  const UntimedTray({
    super.key,
    required this.tareas,
    required this.grupos,
    required this.onElegirHora,
    required this.onFin,
  });

  final List<TaskOccurrence> tareas;
  final Map<String, LocalTaskGroup> grupos;
  final void Function(TaskOccurrence) onElegirHora;
  final VoidCallback onFin;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      key: const Key('bandeja-sin-hora'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Semantics(
              header: true,
              child: Text(
                'SIN HORA · ${tareas.length}',
                key: const Key('bandeja-titulo'),
                style: tema.textTheme.labelMedium?.copyWith(
                  color: tema.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
          LayoutBuilder(
            builder: (context, c) {
              final uno = tareas.length == 1;
              return ScrollConfiguration(
                behavior: ScrollConfiguration.of(
                  context,
                ).copyWith(dragDevices: PointerDeviceKind.values.toSet()),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < tareas.length; i++) ...[
                          if (i > 0) const SizedBox(width: 8),
                          SizedBox(
                            width: uno ? c.maxWidth : _anchoDeTarjeta,
                            child: UntimedTaskCard(
                              ocurrencia: tareas[i],
                              grupo: grupos[tareas[i].task.groupId],
                              onElegirHora: onElegirHora,
                              onFin: onFin,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Tarjeta de una tarea sin hora: barra del color del grupo, título, `GroupChip` y
/// asa. [vertical] la pone en la bandeja lateral (amplio, lámina 13), con la
/// etiqueta del grupo debajo del título.
class UntimedTaskCard extends StatelessWidget {
  const UntimedTaskCard({
    super.key,
    required this.ocurrencia,
    required this.grupo,
    required this.onElegirHora,
    required this.onFin,
    this.vertical = false,
  });

  final TaskOccurrence ocurrencia;
  final LocalTaskGroup? grupo;
  final void Function(TaskOccurrence) onElegirHora;
  final VoidCallback onFin;
  final bool vertical;

  static bool get _esMovil =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Widget build(BuildContext context) {
    final o = ocurrencia;
    final puede = TaskActions.puedeAsignarHora(o);
    final tarjeta = _tarjeta(context, puede);
    final feedback = _feedback(context);
    Offset ancla(Draggable<Object> d, BuildContext c, Offset p) =>
        anclaDeArrastre;
    return KeyedSubtree(
      key: Key('sinhora-${o.task.id}'),
      child: !puede
          ? tarjeta
          : _esMovil
          ? LongPressDraggable<TaskOccurrence>(
              data: o,
              dragAnchorStrategy: ancla,
              feedback: feedback,
              childWhenDragging: Opacity(opacity: 0.4, child: tarjeta),
              onDragEnd: (_) => onFin(),
              child: tarjeta,
            )
          : Draggable<TaskOccurrence>(
              data: o,
              // Con el ratón, en la bandeja horizontal un gesto horizontal la
              // desplaza y solo el vertical (hacia el eje) arrastra la tarea.
              affinity: vertical ? null : Axis.vertical,
              dragAnchorStrategy: ancla,
              feedback: feedback,
              childWhenDragging: Opacity(opacity: 0.4, child: tarjeta),
              onDragEnd: (_) => onFin(),
              child: tarjeta,
            ),
    );
  }

  Widget _tarjeta(BuildContext context, bool puede) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final o = ocurrencia;
    final hecha = o.occurrence.done;
    final color = colorDeGrupo(grupo, brillo: tema.brightness);
    // Con la letra a más del 115 %, la tarjeta de la bandeja horizontal pasa
    // a la forma de la lateral: título en dos líneas y etiqueta debajo, para
    // que un título corto no se corte a 360 dp (QA del bloque 4, leve 4).
    final apilada =
        vertical || MediaQuery.textScalerOf(context).scale(10) > 11.5;
    final titulo = Text(
      o.task.title,
      maxLines: apilada ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: tema.textTheme.bodyMedium?.copyWith(
        fontWeight: FontWeight.w500,
        color: hecha ? esquema.onSurfaceVariant : esquema.onSurface,
        decoration: hecha ? TextDecoration.lineThrough : null,
      ),
    );
    final chip = grupo == null
        ? null
        : GroupChip.ofGroup(grupo, brightness: tema.brightness);
    final asa = puede
        ? Icon(AppIcons.dragHandle, size: 20, color: esquema.onSurfaceVariant)
        : null;
    final contenido = apilada
        ? Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    titulo,
                    if (chip != null) ...[const SizedBox(height: 6), chip],
                  ],
                ),
              ),
              ?asa,
            ],
          )
        : Row(
            children: [
              Expanded(child: titulo),
              if (chip != null) ...[
                const SizedBox(width: 8),
                // La etiqueta va a la derecha (lámina 8) y se corta si el
                // nombre del grupo es largo.
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 128),
                  child: chip,
                ),
              ],
              if (asa != null) ...[const SizedBox(width: 4), asa],
            ],
          );
    return Semantics(
      button: puede,
      excludeSemantics: true,
      label: [
        o.task.title,
        'sin hora',
        if (grupo != null) 'grupo ${grupo!.name}',
        if (hecha) 'hecha',
      ].join(', '),
      hint: puede ? 'Toca para elegir la hora o arrástrala al eje' : null,
      onTap: puede ? () => onElegirHora(o) : null,
      child: Material(
        color: esquema.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: esquema.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: puede ? () => onElegirHora(o) : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ColoredBox(color: color, child: const SizedBox(width: 4)),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        12,
                        vertical ? 12 : 8,
                        8,
                        vertical ? 12 : 8,
                      ),
                      child: contenido,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _feedback(BuildContext context) {
    final tema = Theme.of(context);
    final color = colorDeGrupo(grupo, brillo: tema.brightness);
    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(8),
      color: tema.colorScheme.surfaceContainerHighest,
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: anclaDeArrastre.dx * 2,
        height: anclaDeArrastre.dy * 2,
        child: Row(
          children: [
            ColoredBox(color: color, child: const SizedBox(width: 4)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  ocurrencia.task.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tema.textTheme.labelLarge,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
