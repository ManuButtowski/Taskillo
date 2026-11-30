import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/clock_time.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/groups/catalogo.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

import 'calendar_grid.dart';
import 'day_screen.dart' show nombresDeDia, nombresDeMes;
import 'schedule_providers.dart';

/// Tareas que se listan por día en la semana; el resto se resume en "+N".
const tareasPorDiaEnSemana = 3;

/// Semana (research R11): lista de 7 filas con el día, los puntos de grupo y hasta
/// 3 tareas (hora y título) más "+N". No es un segundo cuadrante.
class SemanaView extends StatelessWidget {
  const SemanaView({
    super.key,
    required this.ancla,
    required this.hoy,
    required this.datos,
    required this.grupos,
    required this.cargado,
    required this.onDia,
  });

  final LocalDate ancla;
  final LocalDate hoy;
  final CalendarData? datos;
  final Map<String, LocalTaskGroup> grupos;
  final bool cargado;
  final ValueChanged<LocalDate> onDia;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        for (final d in weekDays(ancla))
          _FilaDeSemana(
            dia: d,
            esHoy: d == hoy,
            puntos: datos?.dots[d],
            tareas: datos?.porDia[d] ?? const [],
            grupos: grupos,
            onTap: () => onDia(d),
          ),
        if (cargado && (datos?.vacio ?? true))
          Padding(
            key: const Key('calendario-vacio'),
            padding: const EdgeInsets.all(24),
            child: Text(
              'No hay tareas esta semana.',
              textAlign: TextAlign.center,
              style: tema.textTheme.bodyMedium?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

class _FilaDeSemana extends StatelessWidget {
  const _FilaDeSemana({
    required this.dia,
    required this.esHoy,
    required this.puntos,
    required this.tareas,
    required this.grupos,
    required this.onTap,
  });

  final LocalDate dia;
  final bool esHoy;
  final DayDots? puntos;
  final List<TaskOccurrence> tareas;
  final Map<String, LocalTaskGroup> grupos;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final colores = tema.colorScheme;
    final visibles = tareas.take(tareasPorDiaEnSemana).toList();
    final resto = tareas.length - visibles.length;
    final resumen = puntos == null ? null : resumenDeDia(puntos!, grupos);
    final titulos = [for (final t in visibles) t.task.title].join(', ');
    final etiqueta =
        '${nombresDeDia[dia.isoWeekday - 1]} ${dia.day} de '
        '${nombresDeMes[dia.month - 1]}, ${resumen ?? 'sin tareas'}'
        '${esHoy ? ', hoy' : ''}'
        '${visibles.isEmpty ? '' : '. $titulos'}'
        '${resto > 0 ? ' y $resto más' : ''}';
    return Semantics(
      label: etiqueta,
      button: true,
      excludeSemantics: true,
      child: InkWell(
        key: Key('semana-$dia'),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: colores.outlineVariant, width: 0.5),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 48,
                child: Column(
                  children: [
                    Text(
                      nombresDeDia[dia.isoWeekday - 1]
                          .substring(0, 3)
                          .toUpperCase(),
                      style: tema.textTheme.labelSmall?.copyWith(
                        color: colores.onSurfaceVariant,
                      ),
                    ),
                    Container(
                      key: esHoy ? Key('hoy-$dia') : null,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      alignment: Alignment.center,
                      decoration: esHoy
                          ? BoxDecoration(
                              color: colores.primary,
                              shape: BoxShape.circle,
                            )
                          : null,
                      child: Text(
                        '${dia.day}',
                        style: tema.textTheme.titleMedium?.copyWith(
                          color: esHoy ? colores.onPrimary : colores.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (puntos != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            for (var i = 0; i < puntos!.groupIds.length; i++)
                              Container(
                                key: Key('punto-$dia-$i'),
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: colorDeGrupo(
                                    grupos[puntos!.groupIds[i]],
                                    brillo: Theme.of(context).brightness,
                                  ),
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                      ),
                    for (final t in visibles) _LineaDeTarea(t, dia),
                    if (resto > 0)
                      Text(
                        '+$resto',
                        key: Key('semana-mas-$dia'),
                        style: tema.textTheme.labelMedium?.copyWith(
                          color: colores.onSurfaceVariant,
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
  }
}

class _LineaDeTarea extends StatelessWidget {
  const _LineaDeTarea(this.t, this.dia);

  final TaskOccurrence t;
  final LocalDate dia;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final hora = t.occurrence.startTime;
    final hecha = t.occurrence.done;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: [
          if (hora != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                // Una que empezó otro día sigue aquí: no repite su hora de inicio.
                t.occurrence.date.compareTo(dia) < 0
                    ? 'continúa'
                    : formatClockTime(hora),
                style: tema.textTheme.bodySmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: tema.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          Expanded(
            child: Text(
              t.task.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tema.textTheme.bodyMedium?.copyWith(
                decoration: hecha ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
