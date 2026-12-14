import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/core/breakpoints.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/features/tasks/task_actions.dart';
import 'package:taskillo/features/tasks/task_detail.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/top_bar.dart';
import 'package:taskillo/sync/offline_notice.dart';
import 'package:taskillo/sync/sync_indicator.dart';

import 'day_layout.dart';
import 'day_timeline.dart';
import 'schedule_providers.dart';
import 'untimed_tray.dart';
import 'week_layout.dart';
import 'week_timeline.dart';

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

/// Ancho de la bandeja "Sin hora" lateral (amplio, lámina 13).
const anchoBandejaLateral = 280.0;

/// Cuadrante (FR-013; láminas 8 y 13): selector Día/Semana y periodo con flechas. En
/// Día, la bandeja "Sin hora" y el eje de 24 h con las tareas con hora como bloques
/// proporcionales, columnas si se solapan y marcas para las que no tienen duración. En
/// Semana, siete columnas sobre un eje común (`week_timeline.dart`). Tocar un bloque
/// abre su detalle (FR-010). Lee de la base local y nunca espera a la red.
class DayScreen extends ConsumerStatefulWidget {
  const DayScreen({super.key});

  @override
  ConsumerState<DayScreen> createState() => _DayScreenState();
}

class _DayScreenState extends ConsumerState<DayScreen> {
  /// Un solo desplazamiento vertical para Día y Semana: el eje tiene el mismo alto y
  /// al cambiar de modo se conserva la hora que se estaba mirando.
  final _scroll = ScrollController();
  Timer? _reloj;

  /// Periodo (modo y día o lunes) para el que ya se colocó el desplazamiento inicial.
  (ScheduleMode, LocalDate)? _colocadoPara;

  final _foco = FocusNode(debugLabel: 'cuadrante');
  final _ejeKey = GlobalKey();
  final _visorKey = GlobalKey();

  /// Día (0-6, en Semana) y minuto de la guía mientras se arrastra una tarea sin hora.
  ({int dia, int minuto})? _guia;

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

  ScheduleMode get _modo => ref.read(scheduleModeProvider);

  int _minutoAhora() =>
      localMinuteIn(ref.read(userTimeZoneProvider), ref.read(clockProvider)());

  /// El selector solo llega a 2000..2100 y la API rechaza fechas fuera de ese
  /// rango: las flechas tampoco salen de él.
  void _elegirDia(LocalDate d) {
    if (d.year < 2000 || d.year > 2100) return;
    ref.read(selectedDayProvider.notifier).select(d);
  }

  /// Un paso de las flechas: un día en Día y una semana en Semana.
  void _mover(LocalDate dia, int paso) =>
      _elegirDia(dia.addDays(_modo == ScheduleMode.week ? 7 * paso : paso));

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

  (ScheduleMode, LocalDate) _periodo(ScheduleMode modo, LocalDate dia) =>
      (modo, modo == ScheduleMode.week ? weekRange(dia).$1 : dia);

  /// Cambia de modo conservando la hora que se estaba mirando (mismo eje).
  void _cambiarModo(ScheduleMode nuevo, {LocalDate? dia}) {
    if (dia != null) _elegirDia(dia);
    final LocalDate d = dia ?? ref.read(viewedDayProvider);
    final desplazado = _scroll.hasClients ? _scroll.offset : null;
    _colocadoPara = _periodo(nuevo, d);
    ref.read(scheduleModeProvider.notifier).set(nuevo);
    if (desplazado == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(desplazado.clamp(0.0, _scroll.position.maxScrollExtent));
    });
  }

  /// Desplazamiento inicial (research R4): una hora antes de "ahora" si el periodo
  /// incluye hoy; si no, la primera tarea con hora o las 07:00.
  void _colocar(
    (ScheduleMode, LocalDate) periodo,
    bool conHoy,
    Iterable<int> inicios,
  ) {
    if (_colocadoPara == periodo) return;
    _colocadoPara = periodo;
    final int minuto;
    if (conHoy) {
      minuto = _minutoAhora() - 60;
    } else if (inicios.isNotEmpty) {
      minuto = inicios.reduce((a, b) => a < b ? a : b);
    } else {
      minuto = 7 * 60;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      _scroll.jumpTo((minuto / 60 * alturaDeHora).clamp(0.0, max));
    });
  }

  /// Día (0-6; 0 en modo Día) y minuto de una posición global sobre el eje.
  ({int dia, int minuto})? _posicionEn(Offset global) {
    final caja = _ejeKey.currentContext?.findRenderObject();
    if (caja is! RenderBox || !caja.hasSize) return null;
    final p = caja.globalToLocal(global);
    final minuto = minuteFromDy(p.dy, alturaDeHora);
    if (_modo == ScheduleMode.day) return (dia: 0, minuto: minuto);
    final columna = (caja.size.width - anchoDeHoras) / 7;
    return (dia: dayFromDx(p.dx - anchoDeHoras, columna), minuto: minuto);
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
    final g = _puntero == null ? null : _posicionEn(_puntero!);
    if (g != _guia && mounted) setState(() => _guia = g);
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

  /// Soltar sobre el eje: en Día da la hora; en Semana, también el día (research
  /// R11): `dayFromDx` + `minuteFromDy` + `assignStartTime`.
  void _alSoltar(DragTargetDetails<TaskOccurrence> d) {
    final p = _posicionEn(d.offset + anclaDeArrastre);
    _parar();
    if (p == null) return;
    if (_modo == ScheduleMode.day) {
      _acc.assignStartTime(d.data, p.minuto);
      return;
    }
    final dias = weekOf(ref.read(viewedDayProvider));
    _acc.assignStartTime(d.data, p.minuto, fecha: dias[p.dia]);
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

  /// Alternativa sin arrastrar (accesibilidad y teclado): en Día, elegir la hora; en
  /// Semana, el día y la hora (research R11).
  Future<void> _elegirHora(TaskOccurrence o) async {
    LocalDate? fecha;
    if (_modo == ScheduleMode.week) {
      final d = o.occurrence.date;
      final r = await showDatePicker(
        context: context,
        initialDate: DateTime(d.year, d.month, d.day),
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
        helpText: 'Elige el día',
      );
      if (r == null || !mounted) return;
      fecha = LocalDate(r.year, r.month, r.day);
    }
    final r = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
    );
    if (r == null || !mounted) return;
    await _acc.assignStartTime(o, r.hour * 60 + r.minute, fecha: fecha);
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
    final clase = windowClassOf(context);
    final amplio = clase == WindowClass.expanded;
    final grupos = {
      for (final g
          in ref.watch(visibleGroupsProvider).value ?? const <LocalTaskGroup>[])
        g.id: g,
    };
    final semana = modo == ScheduleMode.week;
    // En la barra, el periodo necesita 1100 dp de ventana por cada 100 % de letra
    // (1265 al 115 %): si no, el título, el periodo, el modo y el indicador no
    // caben juntos y el periodo baja a su propia fila, como en compacto. El
    // factor se mide con un tamaño de letra real (16): en Android 14 o posterior
    // la escala no es lineal y `scale(1100)` devuelve 1100.
    final periodoEnBarra =
        amplio &&
        MediaQuery.sizeOf(context).width >=
            MediaQuery.textScalerOf(context).scale(16) / 16 * 1100;

    final selectorDeModo = SegmentedButton<ScheduleMode>(
      key: const Key('cuadrante-modo'),
      segments: const [
        ButtonSegment(value: ScheduleMode.day, label: Text('Día')),
        ButtonSegment(value: ScheduleMode.week, label: Text('Semana')),
      ],
      selected: {modo},
      onSelectionChanged: (s) => _cambiarModo(s.first),
    );

    final periodo = _Periodo(
      texto: semana
          ? textoDePeriodoSemana(weekOf(dia), hoy, conAnio: amplio)
          : textoDePeriodoDia(dia, hoy),
      anterior: semana ? 'Semana anterior' : 'Día anterior',
      siguiente: semana ? 'Semana siguiente' : 'Día siguiente',
      onAnterior: () => _mover(dia, -1),
      onSiguiente: () => _mover(dia, 1),
      onTexto: () => _elegirFecha(dia),
      unaLinea: periodoEnBarra,
    );

    final eje = semana
        ? _semana(dia, hoy, grupos, clase)
        : _dia(dia, hoy, grupos, bandejaArriba: !amplio);

    // En amplio la bandeja "Sin hora" va a la izquierda en Día y Semana (FR-014;
    // lámina 13).
    final cuerpo = amplio
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: anchoBandejaLateral,
                child: _BandejaLateral(
                  tareas: _sinHora(dia),
                  grupos: grupos,
                  onElegirHora: _elegirHora,
                  onFin: _parar,
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 16, 16, 16),
                  child: Card(
                    key: const Key('cuadrante-tarjeta'),
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: eje,
                    ),
                  ),
                ),
              ),
            ],
          )
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: eje);

    return TaskDetailHost(
      destination: DetailDestination.schedule,
      child: Scaffold(
        key: const Key('pantalla-cuadrante'),
        appBar: TopBar(
          title: 'Cuadrante',
          onToday: () => ref.read(selectedDayProvider.notifier).select(null),
          todayKey: const Key('cuadrante-hoy'),
          // En amplio, periodo y modo van en la barra (lámina 13).
          actions: [
            if (amplio) ...[
              if (periodoEnBarra) SizedBox(width: 400, child: periodo),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: selectorDeModo,
              ),
            ],
          ],
          sync: const SyncIndicator(),
        ),
        floatingActionButton: FloatingActionButton(
          key: const Key('cuadrante-nueva-tarea'),
          // Sin vuelo Hero: las ramas de las pestañas siguen montadas.
          heroTag: null,
          tooltip: 'Nueva tarea',
          onPressed: () => _nuevaEn(dia),
          child: const Icon(AppIcons.add),
        ),
        body: OfflineNoticeArea(
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                  _mover(dia, -1),
              const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                  _mover(dia, 1),
            },
            child: Focus(
              focusNode: _foco,
              autofocus: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!amplio) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: selectorDeModo,
                    ),
                  ],
                  if (!periodoEnBarra) periodo,
                  Expanded(child: cuerpo),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Ocurrencias sin hora del día [dia] (bandeja).
  List<TaskOccurrence> _sinHora(LocalDate dia) => [
    for (final o
        in ref.watch(dayOccurrencesProvider(dia)).value ??
            const <TaskOccurrence>[])
      if (o.occurrence.startTime == null) o,
  ];

  /// Visor con desplazamiento vertical y destino del arrastre alrededor de [eje].
  Widget _visor(Widget eje) => DragTarget<TaskOccurrence>(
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
        child: KeyedSubtree(key: _ejeKey, child: eje),
      ),
    ),
  );

  /// Bandeja "Sin hora" (arriba, salvo en amplio) y eje del día.
  List<Widget> _dia(
    LocalDate dia,
    LocalDate hoy,
    Map<String, LocalTaskGroup> grupos, {
    required bool bandejaArriba,
  }) {
    final esHoy = dia == hoy;
    final ocurrencias = ref.watch(dayOccurrencesProvider(dia));
    final lista = ocurrencias.value ?? const <TaskOccurrence>[];
    final porClave = {
      for (final o in lista) claveDeOcurrencia(o.occurrence): o,
    };
    final tramos = <DaySlice>[];
    for (final o in lista) {
      final s = sliceForDay(o.occurrence, dia);
      if (s != null) tramos.add(s);
    }
    if (ocurrencias.hasValue) {
      _colocar(
        _periodo(ScheduleMode.day, dia),
        esHoy,
        tramos.map((s) => s.startMinute),
      );
    }
    final sinHora = _sinHora(dia);
    return [
      if (bandejaArriba && sinHora.isNotEmpty)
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
            : _visor(
                DayTimeline(
                  slices: tramos,
                  tareas: {for (final o in lista) o.task.id: o.task},
                  grupos: grupos,
                  ahora: esHoy ? _minutoAhora() : null,
                  guia: _guia?.minuto,
                  onFondo: (minuto) {
                    _foco.requestFocus();
                    _nuevaEn(dia, minuto);
                  },
                  onAbrir: (s) {
                    final o = porClave[claveDeOcurrencia(s.occurrence)];
                    if (o != null) _abrirDetalle(o);
                  },
                ),
              ),
      ),
    ];
  }

  /// Cabecera fija de la semana y eje común (research R11).
  List<Widget> _semana(
    LocalDate dia,
    LocalDate hoy,
    Map<String, LocalTaskGroup> grupos,
    WindowClass clase,
  ) {
    final lunes = weekRange(dia).$1;
    final dias = weekOf(lunes);
    final datos = ref.watch(weekDataProvider(lunes));
    final conHoy = dias.contains(hoy);
    final d = datos.value;
    if (d != null) {
      _colocar(_periodo(ScheduleMode.week, dia), conHoy, [
        for (final r in d.porDia.values)
          for (final s in r.slices) s.startMinute,
      ]);
    }
    return [
      WeekHeader(
        dias: dias,
        hoy: hoy,
        detallada: clase == WindowClass.expanded,
        onDia: (x) => _cambiarModo(ScheduleMode.day, dia: x),
      ),
      const Divider(height: 1),
      Expanded(
        child: datos.hasError
            ? const Center(child: Text('No se pudieron leer las tareas.'))
            : _visor(
                WeekTimeline(
                  dias: dias,
                  hoy: hoy,
                  porDia: d?.porDia ?? const {},
                  tareas: d?.tareas ?? const {},
                  grupos: grupos,
                  detallada: clase != WindowClass.compact,
                  ahora: conHoy ? _minutoAhora() : null,
                  guia: _guia,
                  onFondo: (x, minuto) {
                    _foco.requestFocus();
                    _nuevaEn(x, minuto);
                  },
                  onAbrir: (s) {
                    final o = d?.porClave[claveDeOcurrencia(s.occurrence)];
                    if (o != null) _abrirDetalle(o);
                  },
                ),
              ),
      ),
    ];
  }
}

/// Bandeja "Sin hora" a la izquierda en amplio (FR-014; lámina 13): título, ayuda y
/// las tarjetas del día elegido en columna.
class _BandejaLateral extends StatelessWidget {
  const _BandejaLateral({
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
      padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
      child: Align(
        alignment: Alignment.topCenter,
        child: Card(
          key: const Key('bandeja-sin-hora'),
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text('Sin hora', style: tema.textTheme.titleMedium),
                ),
                const SizedBox(height: 4),
                Text(
                  'Arrastra una tarea a una franja para darle hora.',
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: tema.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                if (tareas.isEmpty)
                  Text(
                    'No hay tareas sin hora este día.',
                    key: const Key('bandeja-vacia'),
                    style: tema.textTheme.bodyMedium,
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: tareas.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => UntimedTaskCard(
                        ocurrencia: tareas[i],
                        grupo: grupos[tareas[i].task.groupId],
                        onElegirHora: onElegirHora,
                        onFin: onFin,
                        vertical: true,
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
    this.unaLinea = false,
  });

  /// En la barra superior (alto fijo) el texto va en una sola línea y se reduce
  /// si no cabe; fuera de ella puede partirse en varias líneas y la fila crece.
  /// En ningún caso se recorta: una fecha nunca se ve cortada.
  final bool unaLinea;
  final String texto;
  final String anterior;
  final String siguiente;
  final VoidCallback onAnterior;
  final VoidCallback onSiguiente;
  final VoidCallback onTexto;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final etiqueta = Text(
      texto,
      key: const Key('cuadrante-periodo'),
      textAlign: TextAlign.center,
      maxLines: unaLinea ? 1 : null,
      softWrap: !unaLinea,
      style: tema.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500),
    );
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
              child: unaLinea
                  ? FittedBox(fit: BoxFit.scaleDown, child: etiqueta)
                  : etiqueta,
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
