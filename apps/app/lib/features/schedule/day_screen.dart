import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/groups/catalogo.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/features/tasks/task_actions.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/shared/ui/top_bar.dart';
import 'package:taskillo/sync/sync_indicator.dart';
import 'package:taskillo/sync/offline_notice.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

import 'day_layout.dart';
import 'day_timeline.dart';
import 'schedule_providers.dart';

const nombresDeDia = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];

const nombresDeMes = [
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

/// "miércoles 10 de marzo de 2027".
String textoDeDia(LocalDate d) =>
    '${nombresDeDia[d.isoWeekday - 1]} ${d.day} de ${nombresDeMes[d.month - 1]} '
    'de ${d.year}';

/// Cuadrante del día seleccionado (FR-004 a FR-007): eje de 24 h con las tareas con
/// hora como bloques proporcionales, columnas si se solapan y marcas para las que no
/// tienen duración. Lee de la base local y nunca espera a la red.
class DayScreen extends ConsumerStatefulWidget {
  const DayScreen({super.key});

  @override
  ConsumerState<DayScreen> createState() => _DayScreenState();
}

class _DayScreenState extends ConsumerState<DayScreen> {
  final _scroll = ScrollController();
  Timer? _reloj;

  /// Día para el que ya se colocó el desplazamiento inicial.
  LocalDate? _colocadoPara;

  final _foco = FocusNode(debugLabel: 'cuadrante');
  final _ejeKey = GlobalKey();
  final _visorKey = GlobalKey();

  /// Minuto de la guía mientras se arrastra una tarea sin hora.
  int? _guia;

  /// Última posición global del puntero arrastrando, y autodesplazamiento (R7).
  Offset? _puntero;
  double _velocidad = 0;
  Timer? _autoScroll;

  @override
  void initState() {
    super.initState();
    // La línea de "ahora" avanza sola.
    _reloj = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _reloj?.cancel();
    _autoScroll?.cancel();
    _scroll.dispose();
    _foco.dispose();
    super.dispose();
  }

  TaskActions get _acc => TaskActions.of(context, ref.read);

  int _minutoAhora() =>
      localMinuteIn(ref.read(userTimeZoneProvider), ref.read(clockProvider)());

  /// El selector solo llega a 2000..2100 y la API rechaza fechas fuera de ese
  /// rango: las flechas de día tampoco salen de él.
  void _elegirDia(LocalDate d) {
    if (d.year < 2000 || d.year > 2100) return;
    ref.read(selectedDayProvider.notifier).select(d);
  }

  Future<void> _elegirFecha(LocalDate actual) async {
    final r = await showDatePicker(
      context: context,
      initialDate: DateTime(actual.year, actual.month, actual.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (r == null) return;
    _elegirDia(LocalDate(r.year, r.month, r.day));
  }

  /// Desplazamiento inicial (research R4): una hora antes de "ahora" si es hoy; si no,
  /// la primera tarea con hora del día o las 07:00.
  void _colocar(LocalDate dia, bool esHoy, List<DaySlice> tramos) {
    if (_colocadoPara == dia) return;
    _colocadoPara = dia;
    final int minuto;
    if (esHoy) {
      minuto = _minutoAhora() - 60;
    } else if (tramos.isNotEmpty) {
      minuto = tramos.map((s) => s.startMinute).reduce((a, b) => a < b ? a : b);
    } else {
      minuto = 7 * 60;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      _scroll.jumpTo((minuto / 60 * alturaDeHora).clamp(0.0, max));
    });
  }

  int? _minutoEn(Offset global) {
    final caja = _ejeKey.currentContext?.findRenderObject();
    if (caja is! RenderBox || !caja.hasSize) return null;
    return minuteFromDy(caja.globalToLocal(global).dy, alturaDeHora);
  }

  void _alMover(DragTargetDetails<TaskOccurrence> d) {
    _puntero = d.offset + anclaDeArrastre;
    _actualizarGuia();
    final visor = _visorKey.currentContext?.findRenderObject();
    if (visor is! RenderBox || !visor.hasSize) return;
    final y = visor.globalToLocal(_puntero!).dy;
    const borde = 56.0;
    var v = 0.0;
    if (y < borde) {
      v = -(borde - y) / borde;
    } else if (y > visor.size.height - borde) {
      v = (y - (visor.size.height - borde)) / borde;
    }
    _velocidad = v.clamp(-1.0, 1.0) * 12;
    if (_velocidad == 0) {
      _autoScroll?.cancel();
      _autoScroll = null;
    } else {
      _autoScroll ??= Timer.periodic(
        const Duration(milliseconds: 16),
        (_) => _pasoDeScroll(),
      );
    }
  }

  void _pasoDeScroll() {
    if (!_scroll.hasClients || _velocidad == 0) return;
    final p = _scroll.position;
    final nuevo = (p.pixels + _velocidad).clamp(0.0, p.maxScrollExtent);
    if (nuevo != p.pixels) {
      _scroll.jumpTo(nuevo);
      _actualizarGuia();
    }
  }

  void _actualizarGuia() {
    final minuto = _puntero == null ? null : _minutoEn(_puntero!);
    if (minuto != _guia && mounted) setState(() => _guia = minuto);
  }

  /// Fin del arrastre (soltado, cancelado o fuera del eje): quita la guía y el
  /// autodesplazamiento.
  void _parar() {
    _autoScroll?.cancel();
    _autoScroll = null;
    _velocidad = 0;
    _puntero = null;
    if (_guia != null && mounted) setState(() => _guia = null);
  }

  void _alSoltar(DragTargetDetails<TaskOccurrence> d) {
    final minuto = _minutoEn(d.offset + anclaDeArrastre);
    _parar();
    if (minuto != null) _acc.assignStartTime(d.data, minuto);
  }

  /// Crear desde una franja libre (FR-009): el formulario se abre con el día y la hora.
  void _nuevaEn(LocalDate dia, int minuto) {
    _acc.cerrarAvisos();
    context.push(
      '/tareas/nueva',
      extra: TaskValues(title: '', scheduledDate: dia, startTime: minuto),
    );
  }

  /// Alternativa sin arrastrar (accesibilidad y teclado): elegir la hora con el
  /// selector del sistema.
  Future<void> _elegirHora(TaskOccurrence o) async {
    final r = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
    );
    if (r == null || !mounted) return;
    await _acc.assignStartTime(o, r.hour * 60 + r.minute);
  }

  @override
  Widget build(BuildContext context) {
    final dia = ref.watch(viewedDayProvider);
    final hoy = ref.watch(todayProvider)();
    final esHoy = dia == hoy;
    final ocurrencias = ref.watch(dayOccurrencesProvider(dia));
    final grupos = {
      for (final g
          in ref.watch(visibleGroupsProvider).value ?? const <LocalTaskGroup>[])
        g.id: g,
    };

    final lista = ocurrencias.value ?? const <TaskOccurrence>[];
    final porClave = {
      for (final o in lista) '${o.task.id}|${o.occurrence.occurrenceDate}': o,
    };
    final tramos = <DaySlice>[];
    for (final o in lista) {
      final s = sliceForDay(o.occurrence, dia);
      if (s != null) tramos.add(s);
    }
    if (ocurrencias.hasValue) _colocar(dia, esHoy, tramos);
    final sinHora = [
      for (final o in lista)
        if (o.occurrence.startTime == null) o,
    ];

    return Scaffold(
      key: const Key('pantalla-cuadrante'),
      appBar: TopBar(
        title: 'Cuadrante',
        onToday: () => ref.read(selectedDayProvider.notifier).select(null),
        todayKey: const Key('cuadrante-hoy'),
        sync: const SyncIndicator(),
      ),
      body: OfflineNoticeArea(
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                _elegirDia(dia.addDays(-1)),
            const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                _elegirDia(dia.addDays(1)),
          },
          child: Focus(
            focusNode: _foco,
            autofocus: true,
            child: Column(
              children: [
                _Cabecera(
                  dia: dia,
                  onAnterior: () => _elegirDia(dia.addDays(-1)),
                  onSiguiente: () => _elegirDia(dia.addDays(1)),
                  onFecha: () => _elegirFecha(dia),
                ),
                if (sinHora.isNotEmpty)
                  _Bandeja(
                    tareas: sinHora,
                    grupos: grupos,
                    onElegirHora: _elegirHora,
                    onFin: _parar,
                  ),
                Expanded(
                  child: ocurrencias.hasError
                      ? const Center(
                          child: Text('No se pudieron leer las tareas.'),
                        )
                      : DragTarget<TaskOccurrence>(
                          onMove: _alMover,
                          onLeave: (_) => _parar(),
                          onAcceptWithDetails: _alSoltar,
                          builder: (context, _, _) => SizedBox.expand(
                            key: _visorKey,
                            child: SingleChildScrollView(
                              key: const Key('cuadrante-scroll'),
                              controller: _scroll,
                              padding: const EdgeInsets.only(
                                top: 8,
                                bottom: 24,
                              ),
                              child: KeyedSubtree(
                                key: _ejeKey,
                                child: DayTimeline(
                                  slices: tramos,
                                  tareas: {
                                    for (final o in lista) o.task.id: o.task,
                                  },
                                  grupos: grupos,
                                  ahora: esHoy ? _minutoAhora() : null,
                                  guia: _guia,
                                  onFondo: (minuto) {
                                    _foco.requestFocus();
                                    _nuevaEn(dia, minuto);
                                  },
                                  onAbrir: (s) {
                                    final o =
                                        porClave['${s.occurrence.taskId}|'
                                            '${s.occurrence.occurrenceDate}'];
                                    if (o != null) _abrirAcciones(o, grupos);
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Hoja de acciones de un bloque (editar, saltar, borrar) con las de `TaskActions`.
  void _abrirAcciones(TaskOccurrence o, Map<String, LocalTaskGroup> grupos) {
    final t = o.task;
    final recurrente = t.recurrenceType != null;
    final acciones = _acc.acciones(
      t,
      ocurrencia: recurrente ? o.occurrence.occurrenceDate : null,
      occ: recurrente ? o.occurrence : null,
      editar: _acc.editar,
    );
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (hoja) {
        void elegir(VoidCallback? accion) {
          Navigator.of(hoja).pop();
          accion?.call();
        }

        return SafeArea(
          child: Column(
            key: const Key('hoja-acciones'),
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text(t.title, maxLines: 2),
                subtitle: Text(grupos[t.groupId]?.name ?? 'Sin grupo'),
              ),
              ListTile(
                key: const Key('accion-editar'),
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Editar'),
                onTap: () => elegir(acciones.onEditar),
              ),
              if (acciones.onSaltar != null)
                ListTile(
                  key: const Key('accion-saltar'),
                  leading: const Icon(Icons.skip_next_outlined),
                  title: const Text('Saltar esta vez'),
                  onTap: () => elegir(acciones.onSaltar),
                ),
              ListTile(
                key: const Key('accion-borrar'),
                leading: const Icon(Icons.delete_outline),
                title: const Text('Borrar tarea'),
                onTap: () => elegir(acciones.onBorrar),
              ),
            ],
          ),
        );
      },
    ).then((_) {
      // El bloque pulsado pudo desaparecer con su foco: las flechas siguen actuando.
      if (mounted) _foco.requestFocus();
    });
  }
}

class _Cabecera extends StatelessWidget {
  const _Cabecera({
    required this.dia,
    required this.onAnterior,
    required this.onSiguiente,
    required this.onFecha,
  });

  final LocalDate dia;
  final VoidCallback onAnterior;
  final VoidCallback onSiguiente;
  final VoidCallback onFecha;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          IconButton(
            key: const Key('cuadrante-anterior'),
            tooltip: 'Día anterior',
            icon: const Icon(Icons.chevron_left),
            onPressed: onAnterior,
          ),
          Expanded(
            child: TextButton(
              key: const Key('cuadrante-fecha'),
              onPressed: onFecha,
              child: Text(
                textoDeDia(dia),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: tema.textTheme.titleSmall,
              ),
            ),
          ),
          IconButton(
            key: const Key('cuadrante-siguiente'),
            tooltip: 'Día siguiente',
            icon: const Icon(Icons.chevron_right),
            onPressed: onSiguiente,
          ),
        ],
      ),
    );
  }
}

/// Punto del feedback del arrastre donde queda el puntero: la posición soltada es la
/// del feedback más este desplazamiento.
const anclaDeArrastre = Offset(60, 20);

/// Bandeja fija "Sin hora" encima del eje (FR-008): las tareas del día sin hora. Cada
/// una se arrastra al eje (mantener pulsado en móvil, arrastrar en escritorio) o se toca
/// para elegir la hora. Las hechas se muestran pero no se mueven.
class _Bandeja extends StatelessWidget {
  const _Bandeja({
    required this.tareas,
    required this.grupos,
    required this.onElegirHora,
    required this.onFin,
  });

  final List<TaskOccurrence> tareas;
  final Map<String, LocalTaskGroup> grupos;
  final void Function(TaskOccurrence) onElegirHora;
  final VoidCallback onFin;

  bool get _esMovil =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Material(
      key: const Key('bandeja-sin-hora'),
      color: tema.colorScheme.surfaceContainerLow,
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text('Sin hora', style: tema.textTheme.labelLarge),
            ),
            Expanded(
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context)
                    .copyWith(dragDevices: PointerDeviceKind.values.toSet()),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(right: 8),
                  children: [for (final o in tareas) _chip(context, o)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(BuildContext context, TaskOccurrence o) {
    final tema = Theme.of(context);
    final puede = TaskActions.puedeAsignarHora(o);
    final color = colorDeGrupo(
      grupos[o.task.groupId],
      brillo: Theme.of(context).brightness,
    );
    final chip = ActionChip(
      avatar: Icon(Icons.circle, size: 14, color: color),
      label: Text(
        o.task.title,
        overflow: TextOverflow.ellipsis,
        style: o.occurrence.done
            ? const TextStyle(decoration: TextDecoration.lineThrough)
            : null,
      ),
      onPressed: puede ? () => onElegirHora(o) : null,
    );
    final feedback = Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(20),
      color: tema.colorScheme.surfaceContainerHighest,
      child: SizedBox(
        width: anclaDeArrastre.dx * 2,
        height: anclaDeArrastre.dy * 2,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              o.task.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tema.textTheme.labelLarge,
            ),
          ),
        ),
      ),
    );
    Offset ancla(Draggable<Object> d, BuildContext c, Offset p) =>
        anclaDeArrastre;
    return Padding(
      key: Key('sinhora-${o.task.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: !puede
          ? chip
          : _esMovil
          ? LongPressDraggable<TaskOccurrence>(
              data: o,
              dragAnchorStrategy: ancla,
              feedback: feedback,
              childWhenDragging: Opacity(opacity: 0.4, child: chip),
              onDragEnd: (_) => onFin(),
              child: chip,
            )
          : Draggable<TaskOccurrence>(
              data: o,
              // Con el ratón, un gesto horizontal desplaza la bandeja y solo el
              // vertical (hacia el eje) arrastra la tarea.
              affinity: Axis.vertical,
              dragAnchorStrategy: ancla,
              feedback: feedback,
              childWhenDragging: Opacity(opacity: 0.4, child: chip),
              onDragEnd: (_) => onFin(),
              child: chip,
            ),
    );
  }
}
