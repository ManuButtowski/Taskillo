import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/groups/catalogo.dart';

import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/shared/ui/top_bar.dart';
import 'package:taskillo/sync/sync_indicator.dart';
import 'package:taskillo/sync/offline_notice.dart';

import 'calendar_grid.dart';
import 'calendar_week.dart';
import 'day_screen.dart' show nombresDeDia, nombresDeMes;
import 'schedule_providers.dart';

/// Ancho máximo del contenido en ventanas anchas.
const _anchoMaximo = 720.0;

/// Ancho de celda a partir del cual el desbordamiento del mes dice "+N" en vez de "+".
const anchoParaMasConNumero = 51.0;

const _inicialesDeDia = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];

String _mayuscula(String s) => s[0].toUpperCase() + s.substring(1);

/// Texto del periodo: "Marzo de 2027" (mes) o "7-13 de diciembre" (semana; con los
/// meses o el año si la semana los cruza).
String textoDePeriodo(CalendarMode modo, LocalDate ancla) {
  if (modo == CalendarMode.month) {
    return '${_mayuscula(nombresDeMes[ancla.month - 1])} de ${ancla.year}';
  }
  final dias = weekDays(ancla);
  final a = dias.first, b = dias.last;
  String corto(LocalDate d) =>
      '${d.day} ${nombresDeMes[d.month - 1].substring(0, 3)}';
  if (a.year != b.year) return '${corto(a)} ${a.year} – ${corto(b)} ${b.year}';
  if (a.month != b.month) return '${corto(a)} – ${corto(b)} ${b.year}';
  return '${a.day}-${b.day} de ${nombresDeMes[a.month - 1]}';
}

bool get _esEscritorio =>
    defaultTargetPlatform == TargetPlatform.windows ||
    defaultTargetPlatform == TargetPlatform.linux ||
    defaultTargetPlatform == TargetPlatform.macOS;

/// Calendario mensual (research R11): cuadrícula de 42 días de lunes a domingo con
/// hasta 4 puntos de color por día. Lee de la base local y nunca espera a la red.
class CalendarScreen extends ConsumerWidget {
  const CalendarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modo = ref.watch(calendarModeProvider);
    final ancla = ref.watch(calendarAnchorDayProvider);
    final hoy = ref.watch(todayProvider)();
    final datos = ref.watch(calendarDataProvider);
    final grupos = {
      for (final g
          in ref.watch(visibleGroupsProvider).value ?? const <LocalTaskGroup>[])
        g.id: g,
    };

    // Pulsar un día abre su cuadrante (US3-3, R2): fija el día y cambia de rama.
    void abrirDia(LocalDate d) {
      ref.read(selectedDayProvider.notifier).select(d);
      context.go('/cuadrante');
    }

    void mover(int paso) => ref
        .read(calendarAnchorProvider.notifier)
        .set(
          modo == CalendarMode.month
              ? addMonths(ancla, paso)
              : ancla.addDays(7 * paso),
        );

    return Scaffold(
      key: const Key('pantalla-calendario'),
      appBar: TopBar(
        title: 'Calendario',
        showLogo: true,
        onToday: () => ref.read(calendarAnchorProvider.notifier).set(null),
        todayKey: const Key('calendario-hoy'),
        sync: const SyncIndicator(),
      ),
      body: OfflineNoticeArea(
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                mover(-1),
            const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                mover(1),
          },
          child: Focus(
            autofocus: true,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _anchoMaximo),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        children: [
                          IconButton(
                            key: const Key('calendario-anterior'),
                            tooltip: modo == CalendarMode.month
                                ? 'Mes anterior'
                                : 'Semana anterior',
                            icon: const Icon(Icons.chevron_left),
                            onPressed: () => mover(-1),
                          ),
                          Expanded(
                            child: Text(
                              textoDePeriodo(modo, ancla),
                              key: const Key('calendario-periodo'),
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          IconButton(
                            key: const Key('calendario-siguiente'),
                            tooltip: modo == CalendarMode.month
                                ? 'Mes siguiente'
                                : 'Semana siguiente',
                            icon: const Icon(Icons.chevron_right),
                            onPressed: () => mover(1),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SegmentedButton<CalendarMode>(
                        key: const Key('calendario-modo'),
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: CalendarMode.month,
                            label: Text('Mes'),
                          ),
                          ButtonSegment(
                            value: CalendarMode.week,
                            label: Text('Semana'),
                          ),
                        ],
                        selected: {modo},
                        onSelectionChanged: (s) {
                          final nuevo = s.first;
                          if (nuevo == CalendarMode.week &&
                              modo == CalendarMode.month) {
                            // Mes -> Semana (V3): la semana de lo que se estaba mirando.
                            final a = anclaAlPasarASemana(
                              visible: ancla,
                              seleccionada: ref.read(selectedDayProvider),
                              hoy: hoy,
                            );
                            ref
                                .read(calendarAnchorProvider.notifier)
                                .set(a == hoy ? null : a);
                          }
                          ref.read(calendarModeProvider.notifier).set(nuevo);
                        },
                      ),
                    ),
                    Expanded(
                      child: datos.hasError
                          ? const Center(
                              child: Text('No se pudieron leer las tareas.'),
                            )
                          : modo == CalendarMode.week
                          ? SemanaView(
                              ancla: ancla,
                              hoy: hoy,
                              datos: datos.value,
                              grupos: grupos,
                              cargado: datos.hasValue,
                              onDia: abrirDia,
                            )
                          : _Mes(
                              ancla: ancla,
                              hoy: hoy,
                              datos: datos.value,
                              grupos: grupos,
                              cargado: datos.hasValue,
                              onDia: abrirDia,
                              onCambiarAncla: (d) => ref
                                  .read(calendarAnchorProvider.notifier)
                                  .set(d == hoy ? null : d),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Mes con un único grupo de foco (PU-25): Tab entra una sola vez; dentro, izquierda y
/// derecha mueven un día, arriba y abajo una semana, e Intro o Espacio abren el día. Al
/// salirse del mes se pasa al mes vecino. Las celdas no son paradas de tabulación.
class _Mes extends StatefulWidget {
  const _Mes({
    required this.ancla,
    required this.hoy,
    required this.datos,
    required this.grupos,
    required this.cargado,
    required this.onDia,
    required this.onCambiarAncla,
  });

  final LocalDate ancla;
  final LocalDate hoy;
  final CalendarData? datos;
  final Map<String, LocalTaskGroup> grupos;
  final bool cargado;
  final ValueChanged<LocalDate> onDia;

  /// Cambia el mes mostrado al de [LocalDate] (el foco pasó a un día de otro mes).
  final ValueChanged<LocalDate> onCambiarAncla;

  @override
  State<_Mes> createState() => _MesState();
}

class _MesState extends State<_Mes> {
  LocalDate? _foco;
  bool _conFoco = false;

  bool _delMes(LocalDate d) =>
      d.year == widget.ancla.year && d.month == widget.ancla.month;

  /// Día con el foco: el último movido si sigue en el mes mostrado; si no, hoy (si es
  /// de este mes) o el día 1.
  LocalDate get _diaConFoco {
    final f = _foco;
    if (f != null && _delMes(f)) return f;
    return _delMes(widget.hoy)
        ? widget.hoy
        : LocalDate(widget.ancla.year, widget.ancla.month, 1);
  }

  KeyEventResult _tecla(FocusNode nodo, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final actual = _diaConFoco;
    int? paso;
    if (k == LogicalKeyboardKey.arrowLeft) paso = -1;
    if (k == LogicalKeyboardKey.arrowRight) paso = 1;
    if (k == LogicalKeyboardKey.arrowUp) paso = -7;
    if (k == LogicalKeyboardKey.arrowDown) paso = 7;
    if (paso != null) {
      final nuevo = actual.addDays(paso);
      setState(() => _foco = nuevo);
      if (!_delMes(nuevo)) widget.onCambiarAncla(nuevo);
      return KeyEventResult.handled;
    }
    if (e is KeyDownEvent &&
        (k == LogicalKeyboardKey.enter ||
            k == LogicalKeyboardKey.numpadEnter ||
            k == LogicalKeyboardKey.space)) {
      widget.onDia(actual);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final dias = monthGrid(widget.ancla);
    final tema = Theme.of(context);
    final enFoco = _conFoco ? _diaConFoco : null;
    return SingleChildScrollView(
      child: Focus(
        key: const Key('mes-foco'),
        onKeyEvent: _tecla,
        onFocusChange: (v) => setState(() => _conFoco = v),
        child: Column(
          children: [
            ExcludeSemantics(
              child: Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          _inicialesDeDia[i],
                          textAlign: TextAlign.center,
                          semanticsLabel: nombresDeDia[i],
                          style: tema.textTheme.labelMedium?.copyWith(
                            color: tema.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            for (var f = 0; f < 6; f++)
              SizedBox(
                height: 72,
                child: Row(
                  children: [
                    for (var c = 0; c < 7; c++)
                      Expanded(
                        child: _Celda(
                          dia: dias[f * 7 + c],
                          delMes: dias[f * 7 + c].month == widget.ancla.month,
                          esHoy: dias[f * 7 + c] == widget.hoy,
                          conFoco: dias[f * 7 + c] == enFoco,
                          puntos: widget.datos?.dots[dias[f * 7 + c]],
                          onTap: () => widget.onDia(dias[f * 7 + c]),
                          grupos: widget.grupos,
                        ),
                      ),
                  ],
                ),
              ),
            if (widget.cargado && (widget.datos?.vacio ?? true))
              Padding(
                key: const Key('calendario-vacio'),
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No hay tareas en este mes.',
                  style: tema.textTheme.bodyMedium?.copyWith(
                    color: tema.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Celda extends StatelessWidget {
  const _Celda({
    required this.dia,
    required this.delMes,
    required this.esHoy,
    required this.conFoco,
    required this.puntos,
    required this.grupos,
    required this.onTap,
  });

  final LocalDate dia;
  final bool delMes;
  final bool esHoy;

  /// El grupo de foco del mes está en esta celda: se dibuja el aro.
  final bool conFoco;
  final DayDots? puntos;
  final Map<String, LocalTaskGroup> grupos;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final colores = tema.colorScheme;
    final resumen = puntos == null ? null : resumenDeDia(puntos!, grupos);
    final etiqueta =
        '${nombresDeDia[dia.isoWeekday - 1]} ${dia.day} de '
        '${nombresDeMes[dia.month - 1]}, ${resumen ?? 'sin tareas'}'
        '${esHoy ? ', hoy' : ''}';
    final numero = Text(
      '${dia.day}',
      style: tema.textTheme.bodyMedium?.copyWith(
        color: esHoy
            ? colores.onPrimary
            : delMes
            ? colores.onSurface
            : colores.onSurfaceVariant,
        fontWeight: esHoy ? FontWeight.w700 : null,
      ),
    );
    Widget celda = InkWell(
      key: Key('dia-$dia'),
      onTap: onTap,
      // El mes es un solo grupo de foco: la celda no es parada de tabulación.
      canRequestFocus: false,
      child: RepaintBoundary(
        child: Container(
          key: conFoco ? Key('foco-dia-$dia') : null,
          decoration: BoxDecoration(
            border: conFoco
                ? Border.all(color: colores.primary, width: 2)
                : Border(
                    top: BorderSide(color: colores.outlineVariant, width: 0.5),
                  ),
          ),
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            children: [
              esHoy
                  ? Container(
                      key: Key('hoy-$dia'),
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colores.primary,
                        shape: BoxShape.circle,
                      ),
                      child: numero,
                    )
                  : SizedBox(height: 28, child: Center(child: numero)),
              const SizedBox(height: 4),
              if (puntos != null)
                LayoutBuilder(
                  builder: (context, caja) => Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 3,
                    runSpacing: 3,
                    children: [
                      // Los de otro mes son más pequeños, no más pálidos: así
                      // conservan el contraste del color (también en oscuro).
                      for (var i = 0; i < puntos!.groupIds.length; i++)
                        Container(
                          key: Key('punto-$dia-$i'),
                          width: delMes ? 8 : 6,
                          height: delMes ? 8 : 6,
                          decoration: BoxDecoration(
                            color: colorDeGrupo(
                              grupos[puntos!.groupIds[i]],
                              brillo: tema.brightness,
                            ),
                            shape: BoxShape.circle,
                          ),
                        ),
                      if (puntos!.overflow > 0)
                        Text(
                          // Con celdas de 51 dp o más cabe el número.
                          caja.maxWidth >= anchoParaMasConNumero
                              ? '+${puntos!.overflow}'
                              : '+',
                          key: Key('mas-$dia'),
                          style: tema.textTheme.labelSmall?.copyWith(
                            height: 0.9,
                            color: tema.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (resumen != null && _esEscritorio) {
      celda = Tooltip(
        message: resumen,
        excludeFromSemantics: true,
        child: celda,
      );
    }
    return Semantics(
      label: etiqueta,
      button: true,
      excludeSemantics: true,
      child: celda,
    );
  }
}
