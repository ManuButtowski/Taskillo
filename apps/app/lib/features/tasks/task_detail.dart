// Detalle de tarea (FR-010, research R4; láminas 8 y 12): estado por destino, no ruta. En
// compacto es una hoja inferior propia; en medio y amplio, un panel lateral. Al cruzar
// 600 dp la selección se conserva y el detalle cambia de forma solo.
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/breakpoints.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/clock_time.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/domain/social/publish_rule.dart';
import 'package:taskillo/features/completions/completion_composer.dart';
import 'package:taskillo/features/completions/completion_done_section.dart';
import 'package:taskillo/features/completions/completion_marks.dart';
import 'package:taskillo/features/completions/completion_sheet.dart';
import 'package:taskillo/features/schedule/schedule_providers.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/empty_state.dart';
import 'package:taskillo/shared/ui/group_chip.dart';

import 'cup_marks.dart';
import 'engine_rows.dart';
import 'pending_deletions.dart';
import 'rule_text.dart';
import 'task_actions.dart';
import 'task_tile.dart';
import 'tasks_repository.dart';

/// Destinos con detalle propio: cada uno conserva el suyo (SC-003). "Sin fecha"
/// lleva el suyo para que, al volver al Calendario, no quede abierta una tarea
/// sin fecha en su detalle.
enum DetailDestination { calendar, undated, schedule }

/// Ocurrencia elegida: la tarea, la fecha original de la ocurrencia y el día en que
/// se ve (para encontrarla sin recorrer meses si está movida). Con las dos fechas
/// nulas es una tarea de "Sin fecha".
typedef OccurrenceKey = ({
  String taskId,
  LocalDate? occurrenceDate,
  LocalDate? date,
});

OccurrenceKey occurrenceKeyOf(TaskOccurrence o) => (
  taskId: o.task.id,
  occurrenceDate: o.occurrence.occurrenceDate,
  date: o.occurrence.date,
);

OccurrenceKey undatedKeyOf(LocalTask t) =>
    (taskId: t.id, occurrenceDate: null, date: null);

/// Detalle abierto en cada destino (research R4). `null` = cerrado.
final selectedOccurrenceProvider =
    NotifierProvider.family<
      SelectedOccurrence,
      OccurrenceKey?,
      DetailDestination
    >(SelectedOccurrence.new);

class SelectedOccurrence extends Notifier<OccurrenceKey?> {
  SelectedOccurrence(this.destination);

  final DetailDestination destination;

  @override
  OccurrenceKey? build() => null;

  void select(OccurrenceKey? k) => state = k;
}

/// Lo que muestra el detalle: la tarea, su ocurrencia (nula en "Sin fecha") y si
/// está hecha.
class DetailTarget {
  const DetailTarget(this.task, this.occurrence, {required this.done});

  final LocalTask task;
  final Occurrence? occurrence;
  final bool done;
}

/// La ocurrencia elegida, leída de la base local. `AsyncData(null)` si no hay
/// selección o si ya no existe (borrada, también por sincronización, o pendiente
/// de borrar): el detalle se cierra.
final selectedTargetProvider = Provider.autoDispose
    .family<AsyncValue<DetailTarget?>, DetailDestination>((ref, destino) {
      final k = ref.watch(selectedOccurrenceProvider(destino));
      if (k == null) return const AsyncData(null);
      final dia = k.date;
      if (dia == null) {
        return ref.watch(visibleUndatedProvider).whenData((l) {
          for (final u in l) {
            if (u.task.id == k.taskId) {
              return DetailTarget(u.task, null, done: u.done);
            }
          }
          return null;
        });
      }
      return ref.watch(dayOccurrencesProvider(dia)).whenData((l) {
        for (final o in l) {
          if (o.task.id == k.taskId &&
              o.occurrence.occurrenceDate == k.occurrenceDate) {
            return DetailTarget(o.task, o.occurrence, done: o.occurrence.done);
          }
        }
        return null;
      });
    });

/// Ancho del panel lateral en medio y amplio.
const anchoPanelDeDetalle = 380.0;

/// Envuelve la pantalla de un destino y pinta su detalle según el ancho (research
/// R4): hoja inferior en compacto (velo, arrastre y botón atrás cierran), panel
/// lateral sobre el contenido en medio y panel fijo a la derecha en amplio.
class TaskDetailHost extends ConsumerStatefulWidget {
  const TaskDetailHost({
    super.key,
    required this.destination,
    required this.child,
    this.inlineWhenExpanded = false,
  });

  final DetailDestination destination;
  final Widget child;

  /// En amplio, la pantalla pinta el detalle en una columna suya con
  /// [TaskDetailPanel] (Calendario, lámina 12) y el anfitrión no añade panel.
  final bool inlineWhenExpanded;

  @override
  ConsumerState<TaskDetailHost> createState() => _TaskDetailHostState();
}

class _TaskDetailHostState extends ConsumerState<TaskDetailHost> {
  /// Desplazamiento de la hoja mientras se arrastra hacia abajo.
  double _arrastre = 0;

  /// La pantalla conserva su estado (y sus nodos de foco) al pasar de sola a
  /// pila o fila cuando se abre o se cierra el detalle.
  final _clavePantalla = GlobalKey(debugLabel: 'pantalla-con-detalle');

  /// La hoja de compacto estaba abierta en el último `build`.
  bool _modal = false;

  /// Lo que tenía el foco al abrirse la hoja: lo recupera al cerrarse.
  FocusNode? _focoPrevio;

  /// Alcance de foco de la hoja: el foco entra al abrirse y Tab no sale.
  final _alcanceHoja = FocusScopeNode(debugLabel: 'hoja-de-detalle');

  @override
  void dispose() {
    _alcanceHoja.dispose();
    super.dispose();
  }

  void _cerrar() {
    ref
        .read(selectedOccurrenceProvider(widget.destination).notifier)
        .select(null);
    if (_arrastre != 0) setState(() => _arrastre = 0);
  }

  /// La hoja de compacto es modal (QA del bloque 3, hallazgo 2): al abrirse
  /// guarda el foco de la pantalla; al cerrarse, se lo devuelve.
  void _cambioModal(bool modal) {
    if (modal == _modal) return;
    _modal = modal;
    if (modal) {
      _focoPrevio = FocusManager.instance.primaryFocus;
      // Tras montarse la hoja: el foco va a su primer control (la X).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_modal) return;
        _alcanceHoja.requestFocus();
        _alcanceHoja.nextFocus();
      });
      return;
    }
    final previo = _focoPrevio;
    _focoPrevio = null;
    if (previo == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || previo.context == null || !previo.canRequestFocus) {
        return;
      }
      previo.requestFocus();
    });
  }

  /// Escape cierra el detalle cuando el foco está dentro.
  Widget _conEscape(Widget hijo) => CallbackShortcuts(
    bindings: {const SingleActivator(LogicalKeyboardKey.escape): _cerrar},
    child: hijo,
  );

  @override
  Widget build(BuildContext context) {
    final destino = widget.destination;
    final clave = ref.watch(selectedOccurrenceProvider(destino));
    final objetivo = ref.watch(selectedTargetProvider(destino));
    // Seleccionada pero ya no existe: se limpia la selección.
    if (clave != null && objetivo is AsyncData && objetivo.value == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (ref.read(selectedOccurrenceProvider(destino)) == clave) {
          ref.read(selectedOccurrenceProvider(destino).notifier).select(null);
        }
      });
    }
    final t = objetivo.value;
    final abierto = clave != null && t != null;
    final clase = windowClassOf(context);
    final modal = abierto && clase == WindowClass.compact;
    _cambioModal(modal);

    Widget contenido(bool hoja) => _conEscape(
      TaskDetailContent(
        key: const Key('detalle-tarea'),
        target: t!,
        onClose: _cerrar,
        sheet: hoja,
      ),
    );

    // Con la hoja abierta, la pantalla de detrás no recibe el foco ni se lee
    // con el lector de pantalla (FR-025).
    final pantalla = KeyedSubtree(
      key: _clavePantalla,
      child: ExcludeFocus(
        excluding: modal,
        child: ExcludeSemantics(excluding: modal, child: widget.child),
      ),
    );

    final Widget cuerpo;
    if (!abierto) {
      cuerpo = pantalla;
    } else if (clase == WindowClass.compact) {
      final alto = MediaQuery.sizeOf(context).height;
      cuerpo = Stack(
        children: [
          pantalla,
          Positioned.fill(
            child: Semantics(
              label: 'Cerrar el detalle',
              button: true,
              child: GestureDetector(
                key: const Key('detalle-velo'),
                behavior: HitTestBehavior.opaque,
                onTap: _cerrar,
                child: ColoredBox(
                  color: Theme.of(context).colorScheme.scrim
                      .withValues(alpha: 0.4),
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Transform.translate(
              offset: Offset(0, _arrastre),
              child: GestureDetector(
                key: const Key('detalle-hoja'),
                onVerticalDragUpdate: (d) => setState(
                  () => _arrastre = (_arrastre + d.delta.dy).clamp(0, alto),
                ),
                onVerticalDragEnd: (d) {
                  if (_arrastre > 96 || (d.primaryVelocity ?? 0) > 700) {
                    _cerrar();
                  } else {
                    setState(() => _arrastre = 0);
                  }
                },
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: alto * 0.85),
                  // Modal para el teclado: el foco entra al abrirse y Tab da la
                  // vuelta dentro (lo de detrás está en `ExcludeFocus`).
                  child: FocusScope(
                    node: _alcanceHoja,
                    autofocus: true,
                    child: Material(
                      elevation: 8,
                      color: Theme.of(context).colorScheme.surface,
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(28),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: contenido(true),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    } else if (clase == WindowClass.medium) {
      cuerpo = Stack(
        children: [
          pantalla,
          Positioned(
            top: 0,
            bottom: 0,
            right: 0,
            width: anchoPanelDeDetalle,
            child: Material(
              key: const Key('detalle-panel'),
              elevation: 8,
              color: Theme.of(context).colorScheme.surface,
              child: contenido(false),
            ),
          ),
        ],
      );
    } else if (widget.inlineWhenExpanded) {
      // La pantalla pone el detalle en su propia columna (`TaskDetailPanel`).
      cuerpo = pantalla;
    } else {
      final borde = Theme.of(context).colorScheme.outlineVariant;
      cuerpo = Row(
        children: [
          Expanded(child: pantalla),
          DecoratedBox(
            key: const Key('detalle-panel'),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: borde)),
            ),
            child: SizedBox(
              width: anchoPanelDeDetalle,
              child: Material(
                color: Theme.of(context).colorScheme.surface,
                child: contenido(false),
              ),
            ),
          ),
        ],
      );
    }
    // Con el detalle abierto, "atrás" lo cierra en vez de salir de la pantalla.
    return PopScope(
      canPop: !abierto,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && abierto) _cerrar();
      },
      child: cuerpo,
    );
  }
}

/// Detalle fijo de una columna (Calendario en amplio, lámina 12): el de la
/// ocurrencia elegida o, sin ninguna, una indicación para elegirla.
class TaskDetailPanel extends ConsumerWidget {
  const TaskDetailPanel({super.key, required this.destination});

  final DetailDestination destination;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(selectedTargetProvider(destination)).value;
    if (t == null) {
      return const Center(
        key: Key('detalle-vacio'),
        child: SingleChildScrollView(
          child: EmptyState(
            icon: Symbols.touch_app_rounded,
            title: 'Ninguna tarea elegida',
            message: 'Toca una tarea de la lista para ver su detalle.',
          ),
        ),
      );
    }
    void cerrar() =>
        ref.read(selectedOccurrenceProvider(destination).notifier).select(null);
    // Escape cierra el detalle en todos los anchos, también en esta columna
    // fija (QA del bloque 3, leve 1).
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): cerrar},
      child: TaskDetailContent(
        key: const Key('detalle-tarea'),
        target: t,
        onClose: cerrar,
      ),
    );
  }
}

String _dmy(LocalDate d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/'
    '${d.year}';

const _diasLargos = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

const _meses = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// "Miércoles, 9 de diciembre de 2026".
String textoDeFechaCompleta(LocalDate d) =>
    '${_diasLargos[d.isoWeekday - 1]}, ${d.day} de ${_meses[d.month - 1]} '
    'de ${d.year}';

/// "09:00 – 11:00 (2 h)", "11:15" o "Sin hora".
String textoDeHorarioConDuracion(Occurrence o) {
  final base = textoDeHorario(o);
  final m = o.durationMinutes;
  if (o.startTime == null || m == null) return base;
  return '$base (${textoDeDuracion(m)})';
}

/// Alarma de la tarea: "15 minutos antes (08:45)", "A la hora de inicio (09:00)",
/// "1 hora antes (08:00)" o, fija, "A las 08:00". `null` sin alarma.
String? textoDeAlarma(LocalTask t, {int? startTime}) {
  final fija = t.alarmTime;
  if (fija != null) return 'A las ${formatClockTime(fija)}';
  final antes = t.alarmOffsetMinutes;
  if (antes == null) return null;
  final etiqueta = switch (antes) {
    0 => 'A la hora de inicio',
    60 => '1 hora antes',
    120 => '2 horas antes',
    1440 => '1 día antes',
    1 => '1 minuto antes',
    _ => '$antes minutos antes',
  };
  final inicio = startTime ?? t.startTime;
  if (inicio == null) return etiqueta;
  final suena = ((inicio - antes) % 1440 + 1440) % 1440;
  return '$etiqueta (${formatClockTime(suena)})';
}

/// Contenido del detalle (láminas 8 y 12): grupo, título, fecha y horario, regla,
/// alarma y notas, con Completar (o "Desmarcar"), Editar y Borrar.
class TaskDetailContent extends ConsumerWidget {
  const TaskDetailContent({
    super.key,
    required this.target,
    required this.onClose,
    this.sheet = false,
  });

  final DetailTarget target;
  final VoidCallback onClose;

  /// En la hoja inferior lleva el asa de arrastre arriba.
  final bool sheet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final t = target.task;
    final o = target.occurrence;
    final grupos = ref.watch(visibleGroupsProvider).value ?? const [];
    LocalTaskGroup? grupo;
    for (final g in grupos) {
      if (g.id == t.groupId) grupo = g;
    }
    final acc = TaskActions.of(context, ref.read);
    final recurrente = t.recurrenceType != null;
    final ocurrencia = recurrente ? o?.occurrenceDate : null;
    final secundario = tema.textTheme.bodyMedium!.copyWith(
      color: esquema.onSurfaceVariant,
    );

    // [relleno]: el icono va relleno y en ámbar (la copa conseguida).
    Widget linea(
      IconData icono,
      String texto, [
      String? sub,
      String? sub2,
      bool relleno = false,
    ]) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icono,
            size: 22,
            fill: relleno ? 1 : null,
            color: relleno ? context.tokens.warning : esquema.onSurfaceVariant,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(texto, style: tema.textTheme.bodyLarge),
                if (sub != null) Text(sub, style: secundario),
                if (sub2 != null) Text(sub2, style: secundario),
              ],
            ),
          ),
        ],
      ),
    );

    final desde = parseLocalDate(t.recurrenceStartDate);
    final hasta = parseLocalDate(t.recurrenceEndDate);
    final alarma = textoDeAlarma(t, startTime: o?.startTime);
    final notas = t.notes?.trim();
    // Copa del completado (spec 007, data-model.md "Estado de una copa").
    final copa = target.done
        ? ref.watch(
            cupMarksProvider.select((m) => m.value?.forOccurrence(t, o)),
          )
        : null;
    // Parte social del completado (spec 009, T017).
    final completado = target.done
        ? ref.watch(
            completionIndexProvider.select((s) => s.value?.forOccurrence(t, o)),
          )
        : null;
    // Solo se ofrece publicar con un grupo vivo y visible (FR-001). Un grupo
    // que no está en la lista (borrado o borrándose) cuenta como no vivo.
    final ofrecerPublicar = canOfferPublish(
      PublishFacts(
        taskAlive: true,
        group: t.groupId == null
            ? null
            : PublishGroup(
                alive: grupo != null,
                visible: grupo?.isVisibleToFriends ?? false,
              ),
      ),
    );

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: 'Detalle de «${t.title}»',
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, sheet ? 8 : 16, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (sheet)
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: esquema.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            Row(
              children: [
                if (grupo != null)
                  Flexible(
                    child: GroupChip.ofGroup(
                      grupo,
                      brightness: tema.brightness,
                    ),
                  )
                else
                  const Spacer(),
                if (grupo != null) const Spacer(),
                IconButton(
                  key: const Key('detalle-editar-icono'),
                  tooltip: 'Editar',
                  icon: const Icon(AppIcons.edit),
                  onPressed: () {
                    acc.cerrarAvisos();
                    acc.editar(t, o);
                  },
                ),
                IconButton(
                  key: const Key('detalle-cerrar'),
                  tooltip: 'Cerrar',
                  icon: const Icon(Symbols.close_rounded),
                  onPressed: onClose,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Semantics(
              header: true,
              child: Text(
                t.title,
                style: tema.textTheme.headlineSmall?.copyWith(
                  decoration: target.done ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (o == null)
              linea(Symbols.calendar_today_rounded, 'Sin fecha')
            else
              linea(
                Symbols.calendar_today_rounded,
                textoDeFechaCompleta(o.date),
                textoDeHorarioConDuracion(o),
              ),
            if (recurrente)
              linea(
                AppIcons.repeats,
                describeRule(t),
                desde == null
                    ? null
                    : hasta == null
                    ? 'Desde el ${_dmy(desde)}, sin fin'
                    : 'Desde el ${_dmy(desde)} hasta el ${_dmy(hasta)}',
                shortMonthNote(t),
              ),
            if (alarma != null) linea(AppIcons.alarm, alarma),
            if (notas != null && notas.isNotEmpty)
              linea(Symbols.notes_rounded, notas),
            if (copa != null)
              KeyedSubtree(
                key: const Key('detalle-copa'),
                child: switch (copa) {
                  (cup: true, provisional: false) => linea(
                    AppIcons.trophy,
                    'Copa conseguida',
                    null,
                    null,
                    true,
                  ),
                  (cup: true, provisional: true) => linea(
                    AppIcons.trophyPending,
                    'Copa pendiente de confirmar',
                  ),
                  (cup: false, :final provisional) => linea(
                    AppIcons.trophyPending,
                    'Sin copa: tope diario alcanzado',
                    provisional ? 'Pendiente de confirmar' : null,
                  ),
                },
              ),
            if (completado != null) ...[
              CompletionDoneSection(completion: completado),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const Key('detalle-opciones-completado'),
                  onPressed: () => showCompletionSheet(context, completado.id),
                  icon: const Icon(AppIcons.more),
                  label: const Text('Publicar, comentario y foto'),
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (target.done)
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('detalle-completar'),
                  onPressed: () =>
                      acc.alternarHecha(t, hecha: true, ocurrencia: ocurrencia),
                  icon: const Icon(Symbols.undo_rounded),
                  label: const Text('Desmarcar'),
                ),
              )
            else
              CompletionComposer(
                // Uno por ocurrencia: lo escrito no pasa a otra tarea.
                key: ValueKey((t.id, ocurrencia)),
                taskTitle: t.title,
                publishGroupName: ofrecerPublicar ? grupo!.name : null,
                onComplete: (x) => acc.completarDesdeLaFicha(
                  t,
                  ocurrencia: ocurrencia,
                  comentario: x.comment,
                  publicar: x.publish,
                  foto: x.photo,
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('detalle-editar'),
                    onPressed: () {
                      acc.cerrarAvisos();
                      acc.editar(t, o);
                    },
                    icon: const Icon(AppIcons.edit),
                    label: const Text('Editar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('detalle-borrar'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: esquema.error,
                      side: BorderSide(color: esquema.error),
                    ),
                    onPressed: () => acc.borrar(t),
                    icon: const Icon(AppIcons.delete),
                    label: const Text('Borrar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
