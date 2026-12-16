import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/breakpoints.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/tasks/cup_marks.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/features/tasks/task_actions.dart';
import 'package:taskillo/features/tasks/task_detail.dart';
import 'package:taskillo/features/tasks/task_tile.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';
import 'package:taskillo/features/templates/templates_screen.dart'
    show textoDePlantillas;
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/empty_state.dart';
import 'package:taskillo/shared/ui/section_header.dart';
import 'package:taskillo/shared/ui/top_bar.dart';
import 'package:taskillo/sync/offline_notice.dart';
import 'package:taskillo/sync/sync_indicator.dart';

import 'calendar_grid.dart';
import 'day_screen.dart' show nombresDeDia, nombresDeMes;
import 'schedule_providers.dart';
import 'week_strip.dart';

String _mayuscula(String s) => s[0].toUpperCase() + s.substring(1);

/// Texto del periodo (lámina 6): "Diciembre 2026". En Semana, el mes de sus días;
/// si cruza de mes, "Noviembre – diciembre 2026", y si cruza de año,
/// "Diciembre 2026 – enero 2027".
String textoDePeriodo(CalendarMode modo, LocalDate ancla) {
  String mes(LocalDate d) => nombresDeMes[d.month - 1];
  if (modo == CalendarMode.month) {
    return '${_mayuscula(mes(ancla))} ${ancla.year}';
  }
  final dias = weekDays(ancla);
  final a = dias.first, b = dias.last;
  if (a.month == b.month) return '${_mayuscula(mes(a))} ${a.year}';
  if (a.year == b.year) return '${_mayuscula(mes(a))} – ${mes(b)} ${b.year}';
  return '${_mayuscula(mes(a))} ${a.year} – ${mes(b)} ${b.year}';
}

/// Cabecera de la lista: "Hoy · miércoles 9 de diciembre" o "domingo 13 de
/// diciembre" (con el año si no es el de hoy). `SectionHeader` la pone en versalitas.
String textoDeCabeceraDeDia(LocalDate dia, LocalDate hoy) {
  final base =
      '${nombresDeDia[dia.isoWeekday - 1]} ${dia.day} de '
      '${nombresDeMes[dia.month - 1]}'
      '${dia.year == hoy.year ? '' : ' de ${dia.year}'}';
  return dia == hoy ? 'Hoy · $base' : base;
}

/// Calendario, la pestaña de inicio (FR-005, FR-007, FR-008, research R2; lámina 6):
/// selector Mes/Semana, flechas de periodo, tira de días, atajos a Plantillas y
/// "Sin fecha", y la lista del día elegido. Lee de la base local y nunca espera a la
/// red.
class CalendarScreen extends ConsumerWidget {
  const CalendarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modo = ref.watch(calendarModeProvider);
    final ancla = ref.watch(calendarAnchorDayProvider);
    final hoy = ref.watch(todayProvider)();
    final dia = ref.watch(calendarDayProvider);
    final datos = ref.watch(calendarDataProvider);
    final grupos = {
      for (final g
          in ref.watch(visibleGroupsProvider).value ?? const <LocalTaskGroup>[])
        g.id: g,
    };
    final sinFecha = ref.watch(
      visibleUndatedProvider.select(
        (a) => a.value?.where((u) => !u.done).length ?? 0,
      ),
    );
    // Recuento del atajo de Plantillas en amplio (US7-4); null mientras carga.
    final plantillas = ref.watch(
      visibleRecurringProvider.select((a) => a.value?.length),
    );

    void mover(int paso) => ref
        .read(calendarAnchorProvider.notifier)
        .set(
          modo == CalendarMode.month
              ? addMonths(ancla, paso)
              : ancla.addDays(7 * paso),
        );

    // Elegir un día (tocarlo o con las flechas). Si queda fuera del periodo
    // visible, el periodo lo sigue.
    void elegir(LocalDate d) {
      ref
          .read(calendarSelectedDayProvider.notifier)
          .select(d == hoy ? null : d);
      final visible = modo == CalendarMode.month
          ? d.year == ancla.year && d.month == ancla.month
          : weekDays(ancla).contains(d);
      if (!visible) {
        ref.read(calendarAnchorProvider.notifier).set(d == hoy ? null : d);
      }
    }

    void cambiarModo(CalendarMode nuevo) {
      if (nuevo == CalendarMode.week && modo == CalendarMode.month) {
        // Mes -> Semana (V3 de la 004): la semana de lo que se estaba mirando.
        final a = anclaAlPasarASemana(
          visible: ancla,
          seleccionada: ref.read(calendarSelectedDayProvider) ?? hoy,
          hoy: hoy,
        );
        ref.read(calendarAnchorProvider.notifier).set(a == hoy ? null : a);
      }
      ref.read(calendarModeProvider.notifier).set(nuevo);
    }

    void nueva() {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      context.push(
        '/tareas/nueva',
        extra: TaskValues(title: '', scheduledDate: dia),
      );
    }

    final tema = Theme.of(context);
    final clase = windowClassOf(context);
    final amplio = clase == WindowClass.expanded;

    final selectorDeModo = SegmentedButton<CalendarMode>(
      key: const Key('calendario-modo'),
      segments: const [
        ButtonSegment(value: CalendarMode.month, label: Text('Mes')),
        ButtonSegment(value: CalendarMode.week, label: Text('Semana')),
      ],
      selected: {modo},
      onSelectionChanged: (s) => cambiarModo(s.first),
    );

    final periodo = Row(
      children: [
        IconButton(
          key: const Key('calendario-anterior'),
          tooltip: modo == CalendarMode.month
              ? 'Mes anterior'
              : 'Semana anterior',
          icon: const Icon(AppIcons.previous),
          onPressed: () => mover(-1),
        ),
        Expanded(
          child: Text(
            textoDePeriodo(modo, ancla),
            key: const Key('calendario-periodo'),
            textAlign: TextAlign.center,
            style: tema.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        IconButton(
          key: const Key('calendario-siguiente'),
          tooltip: modo == CalendarMode.month
              ? 'Mes siguiente'
              : 'Semana siguiente',
          icon: const Icon(AppIcons.next),
          onPressed: () => mover(1),
        ),
      ],
    );

    final tira = WeekStrip(
      mode: modo,
      anchor: ancla,
      today: hoy,
      selected: dia,
      dots: datos.value?.dots ?? const {},
      groups: grupos,
      onSelect: elegir,
    );

    final lista = datos.hasError
        ? const Padding(
            padding: EdgeInsets.all(16),
            child: Text('No se pudieron leer las tareas.'),
          )
        : DayTaskList(dia: dia, hoy: hoy, grupos: grupos);

    void onToday() {
      ref.read(calendarAnchorProvider.notifier).set(null);
      ref.read(calendarSelectedDayProvider.notifier).select(null);
    }

    if (amplio) {
      return TaskDetailHost(
        destination: DetailDestination.calendar,
        inlineWhenExpanded: true,
        child: Scaffold(
          key: const Key('pantalla-calendario'),
          appBar: TopBar(
            title: 'Calendario',
            onToday: onToday,
            todayKey: const Key('calendario-hoy'),
            actions: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: selectorDeModo,
              ),
            ],
            sync: const SyncIndicator(),
          ),
          body: OfflineNoticeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    key: const Key('calendario-col-periodo'),
                    width: 300,
                    child: SingleChildScrollView(
                      // Deja sitio a la barra de scroll junto a la tarjeta.
                      padding: const EdgeInsets.only(right: 12),
                      child: Column(
                        children: [
                          Card(
                            margin: EdgeInsets.zero,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Column(children: [periodo, tira]),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Card(
                            margin: EdgeInsets.zero,
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              children: [
                                ListTile(
                                  key: const Key('atajo-plantillas'),
                                  leading: const Icon(
                                    Symbols.event_repeat_rounded,
                                  ),
                                  title: const Text('Plantillas'),
                                  subtitle: Text(
                                    plantillas == null
                                        ? 'Tareas que se repiten'
                                        : textoDePlantillas(plantillas),
                                    key: const Key('atajo-plantillas-recuento'),
                                  ),
                                  trailing: const Icon(AppIcons.next),
                                  onTap: () => context.push('/plantillas'),
                                ),
                                const Divider(
                                  height: 1,
                                  indent: 16,
                                  endIndent: 16,
                                ),
                                ListTile(
                                  key: const Key('atajo-sin-fecha'),
                                  leading: const Icon(Symbols.inbox_rounded),
                                  title: const Text('Sin fecha'),
                                  subtitle: Text(
                                    sinFecha == 1
                                        ? '1 tarea'
                                        : '$sinFecha tareas',
                                  ),
                                  trailing: const Icon(AppIcons.next),
                                  onTap: () => context.push('/sin-fecha'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Card(
                      key: const Key('calendario-col-lista'),
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: LayoutBuilder(
                        builder: (context, limites) {
                          // Con letra grande "Nueva tarea" baja de línea, para que
                          // la fecha no se parta por la mitad de una palabra; la
                          // cabecera pasa entonces a desplazarse con la lista y
                          // nunca queda oculta.
                          final enFila =
                              limites.maxWidth >=
                              MediaQuery.textScalerOf(context).scale(16) /
                                  16 *
                                  _anchoDeCabeceraEnFila;
                          final cabecera = Padding(
                            padding: const EdgeInsets.fromLTRB(20, 16, 16, 8),
                            child: _CabeceraAmplia(
                              dia: dia,
                              hoy: hoy,
                              onNueva: nueva,
                              enFila: enFila,
                            ),
                          );
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (enFila) cabecera,
                              Expanded(
                                child: ListView(
                                  padding: const EdgeInsets.only(bottom: 16),
                                  children: [if (!enFila) cabecera, lista],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  const SizedBox(
                    key: Key('calendario-col-detalle'),
                    width: 320,
                    child: Card(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: TaskDetailPanel(
                        destination: DetailDestination.calendar,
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

    return TaskDetailHost(
      destination: DetailDestination.calendar,
      child: Scaffold(
        key: const Key('pantalla-calendario'),
        appBar: TopBar(
          title: 'Calendario',
          showLogo: true,
          onToday: onToday,
          todayKey: const Key('calendario-hoy'),
          sync: const SyncIndicator(),
        ),
        floatingActionButton: FloatingActionButton(
          key: const Key('calendario-nueva-tarea'),
          // Sin vuelo Hero: las ramas de las pestañas siguen montadas.
          heroTag: null,
          tooltip: 'Nueva tarea',
          onPressed: nueva,
          child: const Icon(AppIcons.add),
        ),
        body: OfflineNoticeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: anchoMaximoDeLista),
              child: ListView(
                // Hueco para que el botón flotante no tape la última fila.
                padding: const EdgeInsets.only(bottom: 88),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: selectorDeModo,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: periodo,
                  ),
                  tira,
                  const Divider(height: 17),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          key: const Key('atajo-plantillas'),
                          onPressed: () => context.push('/plantillas'),
                          icon: const Icon(Symbols.event_repeat_rounded),
                          label: const Text('Plantillas'),
                        ),
                        OutlinedButton.icon(
                          key: const Key('atajo-sin-fecha'),
                          onPressed: () => context.push('/sin-fecha'),
                          icon: const Icon(Symbols.inbox_rounded),
                          label: Text('Sin fecha · $sinFecha'),
                        ),
                      ],
                    ),
                  ),
                  SectionHeader(
                    textoDeCabeceraDeDia(dia, hoy),
                    trailing: DayCupTotal(dia: dia),
                  ),
                  lista,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ancho mínimo de la columna central, al 100 % de letra, para que la fecha y
/// "Nueva tarea" compartan fila (a 1100 dp mide 336).
const _anchoDeCabeceraEnFila = 320.0;

/// "Hoy · miércoles, 9 de diciembre", "7 tareas · 1 hecha" y "Nueva tarea"
/// (lámina 12). Sin [enFila], el botón va debajo de la fecha.
class _CabeceraAmplia extends ConsumerWidget {
  const _CabeceraAmplia({
    required this.dia,
    required this.hoy,
    required this.onNueva,
    required this.enFila,
  });

  final LocalDate dia;
  final LocalDate hoy;
  final VoidCallback onNueva;
  final bool enFila;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context);
    final l = ref.watch(dayOccurrencesProvider(dia)).value ?? const [];
    final hechas = l.where((o) => o.occurrence.done).length;
    final base =
        '${nombresDeDia[dia.isoWeekday - 1]}, ${dia.day} de '
        '${nombresDeMes[dia.month - 1]}'
        '${dia.year == hoy.year ? '' : ' de ${dia.year}'}';
    final titulo = dia == hoy ? 'Hoy · $base' : _mayuscula(base);
    final cuenta = l.length == 1 ? '1 tarea' : '${l.length} tareas';
    final hecho = hechas == 1 ? '1 hecha' : '$hechas hechas';
    final textos = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            titulo,
            key: const Key('calendario-titulo-dia'),
            style: tema.textTheme.titleLarge,
          ),
        ),
        Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '$cuenta · $hecho',
              key: const Key('calendario-recuento'),
              style: tema.textTheme.bodyMedium?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
            ),
            DayCupTotal(dia: dia),
          ],
        ),
      ],
    );
    final boton = FilledButton.icon(
      key: const Key('calendario-nueva-tarea'),
      onPressed: onNueva,
      icon: const Icon(AppIcons.add),
      label: const Text('Nueva tarea'),
    );
    return enFila
        ? Row(
            children: [
              Expanded(child: textos),
              boton,
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [textos, const SizedBox(height: 8), boton],
          );
  }
}

/// Lista de tareas de [dia] con sus filas (`TaskTile`), o "Día libre".
class DayTaskList extends ConsumerWidget {
  const DayTaskList({
    super.key,
    required this.dia,
    required this.hoy,
    required this.grupos,
  });

  final LocalDate dia;
  final LocalDate hoy;
  final Map<String, LocalTaskGroup> grupos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ocurrencias = ref.watch(dayOccurrencesProvider(dia));
    final copas = ref.watch(cupMarksProvider).value ?? CupMarks.empty;
    final acc = TaskActions.of(context, ref.read);
    final elegida = windowClassOf(context) == WindowClass.compact
        ? null
        : ref.watch(selectedOccurrenceProvider(DetailDestination.calendar));
    return ocurrencias.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const Padding(
        padding: EdgeInsets.all(16),
        child: Text('No se pudieron leer las tareas.'),
      ),
      data: (l) {
        if (l.isEmpty) {
          return const EmptyState(
            key: Key('dia-libre'),
            title: 'Día libre',
            message: 'No tienes tareas este día. Pulsa + para crear una.',
          );
        }
        return Column(
          children: [
            for (var i = 0; i < l.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              _fila(ref, acc, l[i], elegida, copas),
            ],
          ],
        );
      },
    );
  }

  Widget _fila(
    WidgetRef ref,
    TaskActions acc,
    TaskOccurrence o,
    OccurrenceKey? elegida,
    CupMarks copas,
  ) {
    final t = o.task;
    final fecha = o.occurrence.occurrenceDate;
    final recurrente = t.recurrenceType != null;
    final od = recurrente ? fecha : null;
    return TaskTile(
      key: ValueKey('fila-${t.id}-$fecha'),
      // Tocar la fila abre su detalle (FR-010).
      onTap: () => ref
          .read(selectedOccurrenceProvider(DetailDestination.calendar).notifier)
          .select(occurrenceKeyOf(o)),
      task: t,
      occurrence: o.occurrence,
      hoy: dia,
      // Fila elegida resaltada cuando el detalle está al lado (lámina 12).
      selected: elegida != null && elegida == occurrenceKeyOf(o),
      done: o.occurrence.done,
      copa: copas.forOccurrence(t, o.occurrence),
      grupo: grupos[t.groupId],
      onToggle: () =>
          acc.alternarHecha(t, hecha: o.occurrence.done, ocurrencia: od),
      acciones: acc.acciones(
        t,
        ocurrencia: od,
        occ: recurrente ? o.occurrence : null,
        editar: acc.editar,
      ),
    );
  }
}

/// "N copas" ganadas en [dia] (spec 007, research R12): las de su día de copas,
/// no las de las tareas del día; las provisionales cuentan con la estimación y
/// se marcan "pendiente". Sin copas no ocupa nada.
class DayCupTotal extends ConsumerWidget {
  const DayCupTotal({super.key, required this.dia});

  final LocalDate dia;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = ref.watch(
      cupMarksProvider.select((m) => m.value?.dayTotal(dia)),
    );
    if (total == null || total.cups == 0) return const SizedBox.shrink();
    final tema = Theme.of(context);
    final color = tema.colorScheme.onSurfaceVariant;
    final texto = total.cups == 1 ? '1 copa' : '${total.cups} copas';
    return Semantics(
      label:
          '${total.cups == 1 ? '1 copa ganada' : '${total.cups} copas ganadas'}'
          ' este día${total.provisional ? ', pendiente de confirmar' : ''}',
      excludeSemantics: true,
      child: Row(
        key: const Key('copas-del-dia'),
        mainAxisSize: MainAxisSize.min,
        children: [
          if (total.provisional)
            Icon(AppIcons.trophyPending, size: 16, color: color)
          else
            Icon(
              AppIcons.trophy,
              fill: 1,
              size: 16,
              color: context.tokens.warning,
            ),
          const SizedBox(width: 4),
          Text(
            total.provisional ? '$texto · pendiente' : texto,
            style: tema.textTheme.labelMedium!.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}
