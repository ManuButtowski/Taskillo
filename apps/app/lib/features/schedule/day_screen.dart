import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/features/tasks/task_actions.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

import 'day_layout.dart';
import 'day_timeline.dart';
import 'schedule_providers.dart';

const _diasSemana = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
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

/// "miércoles 10 de marzo de 2027".
String textoDeDia(LocalDate d) =>
    '${_diasSemana[d.isoWeekday - 1]} ${d.day} de ${_meses[d.month - 1]} '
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
    _scroll.dispose();
    super.dispose();
  }

  TaskActions get _acc => TaskActions.of(context, ref.read);

  int _minutoAhora() =>
      localMinuteIn(ref.read(userTimeZoneProvider), ref.read(clockProvider)());

  void _elegirDia(LocalDate d) =>
      ref.read(selectedDayProvider.notifier).select(d);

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

    return Scaffold(
      key: const Key('pantalla-cuadrante'),
      body: Column(
        children: [
          _Cabecera(
            dia: dia,
            esHoy: esHoy,
            onAnterior: () => _elegirDia(dia.addDays(-1)),
            onSiguiente: () => _elegirDia(dia.addDays(1)),
            onHoy: () => ref.read(selectedDayProvider.notifier).select(null),
            onFecha: () => _elegirFecha(dia),
          ),
          Expanded(
            child: ocurrencias.hasError
                ? const Center(child: Text('No se pudieron leer las tareas.'))
                : SingleChildScrollView(
                    key: const Key('cuadrante-scroll'),
                    controller: _scroll,
                    padding: const EdgeInsets.only(top: 8, bottom: 24),
                    child: DayTimeline(
                      slices: tramos,
                      tareas: {for (final o in lista) o.task.id: o.task},
                      grupos: grupos,
                      ahora: esHoy ? _minutoAhora() : null,
                      onAbrir: (s) {
                        final o =
                            porClave['${s.occurrence.taskId}|'
                                '${s.occurrence.occurrenceDate}'];
                        if (o != null) _abrirAcciones(o, grupos);
                      },
                    ),
                  ),
          ),
        ],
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
    );
  }
}

class _Cabecera extends StatelessWidget {
  const _Cabecera({
    required this.dia,
    required this.esHoy,
    required this.onAnterior,
    required this.onSiguiente,
    required this.onHoy,
    required this.onFecha,
  });

  final LocalDate dia;
  final bool esHoy;
  final VoidCallback onAnterior;
  final VoidCallback onSiguiente;
  final VoidCallback onHoy;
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
          TextButton(
            key: const Key('cuadrante-hoy'),
            onPressed: esHoy ? null : onHoy,
            child: const Text('Hoy'),
          ),
        ],
      ),
    );
  }
}
