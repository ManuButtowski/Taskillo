import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/features/tasks/task_actions.dart';
import 'package:taskillo/features/tasks/task_detail.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/empty_state.dart';
import 'package:taskillo/shared/ui/top_bar.dart';
import 'package:taskillo/sync/offline_notice.dart';
import 'package:taskillo/sync/sync_indicator.dart';

import 'day_layout.dart';
import 'day_timeline.dart';
import 'schedule_providers.dart';
import 'untimed_tray.dart';

export 'untimed_tray.dart' show anclaDeArrastre;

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

/// Periodo del Cuadrante en modo Día (lámina 8): "Miércoles, 9 de diciembre", con el
/// año si no es el de hoy ("Miércoles, 10 de marzo de 2027").
String textoDePeriodoDia(LocalDate d, LocalDate hoy) {
  final dia = nombresDeDia[d.isoWeekday - 1];
  final base =
      '${dia[0].toUpperCase()}${dia.substring(1)}, ${d.day} de '
      '${nombresDeMes[d.month - 1]}';
  return d.year == hoy.year ? base : '$base de ${d.year}';
}

/// Cuadrante (FR-013; lámina 8): selector Día/Semana, periodo con flechas y, en Día, la
/// bandeja "Sin hora" y el eje de 24 h con las tareas con hora como bloques
/// proporcionales, columnas si se solapan y marcas para las que no tienen duración.
/// Tocar un bloque abre su detalle (FR-010). Lee de la base local y nunca espera a la
/// red.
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

  /// Crear desde una franja libre (FR-009 de la 004): el formulario se abre con el día
  /// y la hora; con el botón +, solo con el día.
  void _nuevaEn(LocalDate dia, [int? minuto]) {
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

  /// Tocar un bloque o una marca abre su detalle (FR-010): hoja en compacto, panel en
  /// medio y amplio.
  void _abrirDetalle(TaskOccurrence o) => ref
      .read(selectedOccurrenceProvider(DetailDestination.schedule).notifier)
      .select(occurrenceKeyOf(o));

  @override
  Widget build(BuildContext context) {
    final modo = ref.watch(scheduleModeProvider);
    final dia = ref.watch(viewedDayProvider);
    final hoy = ref.watch(todayProvider)();
    final grupos = {
      for (final g
          in ref.watch(visibleGroupsProvider).value ?? const <LocalTaskGroup>[])
        g.id: g,
    };

    final selectorDeModo = SegmentedButton<ScheduleMode>(
      key: const Key('cuadrante-modo'),
      segments: const [
        ButtonSegment(value: ScheduleMode.day, label: Text('Día')),
        ButtonSegment(value: ScheduleMode.week, label: Text('Semana')),
      ],
      selected: {modo},
      onSelectionChanged: (s) =>
          ref.read(scheduleModeProvider.notifier).set(s.first),
    );

    return TaskDetailHost(
      destination: DetailDestination.schedule,
      child: Scaffold(
        key: const Key('pantalla-cuadrante'),
        appBar: TopBar(
          title: 'Cuadrante',
          onToday: () => ref.read(selectedDayProvider.notifier).select(null),
          todayKey: const Key('cuadrante-hoy'),
          sync: const SyncIndicator(),
        ),
        floatingActionButton: FloatingActionButton(
          key: const Key('cuadrante-nueva-tarea'),
          tooltip: 'Nueva tarea',
          onPressed: () => _nuevaEn(dia),
          child: const Icon(AppIcons.add),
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
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: selectorDeModo,
                  ),
                  _Periodo(
                    texto: textoDePeriodoDia(dia, hoy),
                    anterior: 'Día anterior',
                    siguiente: 'Día siguiente',
                    onAnterior: () => _elegirDia(dia.addDays(-1)),
                    onSiguiente: () => _elegirDia(dia.addDays(1)),
                    onTexto: () => _elegirFecha(dia),
                  ),
                  if (modo == ScheduleMode.day)
                    ..._dia(dia, hoy, grupos)
                  else
                    const Expanded(
                      child: EmptyState(
                        key: Key('cuadrante-semana'),
                        title: 'Semana',
                        message: 'Cambia a Día para ver el cuadrante.',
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

  /// Bandeja "Sin hora" y eje del día.
  List<Widget> _dia(
    LocalDate dia,
    LocalDate hoy,
    Map<String, LocalTaskGroup> grupos,
  ) {
    final esHoy = dia == hoy;
    final ocurrencias = ref.watch(dayOccurrencesProvider(dia));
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
    return [
      if (sinHora.isNotEmpty)
        UntimedTray(
          tareas: sinHora,
          grupos: grupos,
          onElegirHora: _elegirHora,
          onFin: _parar,
        ),
      const Divider(height: 1),
      Expanded(
        child: ocurrencias.hasError
            ? const Center(child: Text('No se pudieron leer las tareas.'))
            : DragTarget<TaskOccurrence>(
                onMove: _alMover,
                onLeave: (_) => _parar(),
                onAcceptWithDetails: _alSoltar,
                builder: (context, _, _) => SizedBox.expand(
                  key: _visorKey,
                  child: SingleChildScrollView(
                    key: const Key('cuadrante-scroll'),
                    controller: _scroll,
                    // Hueco para que el botón flotante no tape lo último.
                    padding: const EdgeInsets.only(top: 12, bottom: 88),
                    child: KeyedSubtree(
                      key: _ejeKey,
                      child: DayTimeline(
                        slices: tramos,
                        tareas: {for (final o in lista) o.task.id: o.task},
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
                          if (o != null) _abrirDetalle(o);
                        },
                      ),
                    ),
                  ),
                ),
              ),
      ),
    ];
  }
}

/// Selector de periodo (láminas 8 y 13): flechas y el texto del día o la semana;
/// tocar el texto abre el selector de fecha.
class _Periodo extends StatelessWidget {
  const _Periodo({
    required this.texto,
    required this.anterior,
    required this.siguiente,
    required this.onAnterior,
    required this.onSiguiente,
    required this.onTexto,
  });

  final String texto;
  final String anterior;
  final String siguiente;
  final VoidCallback onAnterior;
  final VoidCallback onSiguiente;
  final VoidCallback onTexto;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          IconButton(
            key: const Key('cuadrante-anterior'),
            tooltip: anterior,
            icon: const Icon(AppIcons.previous),
            onPressed: onAnterior,
          ),
          Expanded(
            child: TextButton(
              key: const Key('cuadrante-fecha'),
              onPressed: onTexto,
              style: TextButton.styleFrom(
                foregroundColor: tema.colorScheme.onSurface,
              ),
              child: Text(
                texto,
                key: const Key('cuadrante-periodo'),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: tema.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          IconButton(
            key: const Key('cuadrante-siguiente'),
            tooltip: siguiente,
            icon: const Icon(AppIcons.next),
            onPressed: onSiguiente,
          ),
        ],
      ),
    );
  }
}
