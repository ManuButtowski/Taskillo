import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/breakpoints.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/clock_time.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/tasks/edit_scope_dialog.dart';
import 'package:taskillo/features/tasks/engine_rows.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/features/tasks/rule_text.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/empty_state.dart';
import 'package:taskillo/shared/ui/group_chip.dart';
import 'package:taskillo/shared/ui/top_bar.dart';
import 'package:taskillo/sync/offline_notice.dart';
import 'package:taskillo/sync/sync_indicator.dart';

/// Días que se miran hacia delante para "Próxima" (el mismo horizonte que
/// `nextPendingOccurrence`).
const _horizonte = 400;

/// Horario de una plantilla (lámina 6): "09:00 – 11:00", "10:00" sin duración o
/// "sin hora".
String horarioDePlantilla(LocalTask t) {
  final h = t.startTime;
  if (h == null) return 'sin hora';
  final d = t.durationMinutes;
  if (d == null) return formatClockTime(h);
  return '${formatClockTime(h)} – ${formatClockTime((h + d) % 1440)}';
}

/// Texto del atajo del Calendario en amplio: "4 tareas que se repiten" (US7-4).
String textoDePlantillas(int n) => switch (n) {
  0 => 'Ninguna tarea se repite',
  1 => '1 tarea que se repite',
  _ => '$n tareas que se repiten',
};

/// Plantillas (FR-015, research R12; lámina 6), dentro de la rama del Calendario:
/// las tareas que se repiten con su grupo, su regla en palabras, su horario y la
/// próxima ocurrencia pendiente. Tocar una abre su edición con "esta y las
/// siguientes" desde esa próxima ocurrencia (nunca se reescriben las pasadas). Una
/// plantilla terminada sale como "Terminada" y no se puede tocar.
class TemplatesScreen extends ConsumerWidget {
  const TemplatesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plantillas = ref.watch(visibleRecurringProvider);
    final listaDeGrupos =
        ref.watch(visibleGroupsProvider).value ?? const <LocalTaskGroup>[];
    final grupos = {for (final g in listaDeGrupos) g.id: g};
    final hoy = ref.watch(todayProvider)();
    final tema = Theme.of(context);
    final ayuda = tema.textTheme.bodyMedium?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );

    final List<Widget> tarjetas = plantillas.when(
      loading: () => const [SizedBox.shrink()],
      error: (_, _) => [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text('No se pudieron leer las tareas.', style: ayuda),
        ),
      ],
      data: (l) {
        if (l.isEmpty) {
          return const [
            EmptyState(
              key: Key('plantillas-vacio'),
              icon: Symbols.event_repeat_rounded,
              title: 'Nada se repite todavía',
              message:
                  'Aquí salen las tareas que se repiten. Crea una con + y '
                  'elige una regla en «Repetir».',
            ),
          ];
        }
        // Como la lámina: por el orden de los grupos; sin grupo, al final.
        int orden(RecurringTask r) =>
            grupos[r.task.groupId]?.sortOrder ?? 1 << 30;
        final ordenadas = [...l]
          ..sort((a, b) {
            final c = orden(a).compareTo(orden(b));
            return c != 0
                ? c
                : a.task.title.toLowerCase().compareTo(
                    b.task.title.toLowerCase(),
                  );
          });
        return [
          for (final r in ordenadas)
            _Plantilla(
              key: ValueKey('plantilla-${r.task.id}'),
              plantilla: r,
              grupo: grupos[r.task.groupId],
              hoy: hoy,
            ),
        ];
      },
    );

    return Scaffold(
      key: const Key('pantalla-plantillas'),
      appBar: const TopBar(
        title: 'Plantillas',
        leading: BackButton(),
        sync: SyncIndicator(),
      ),
      floatingActionButton: FloatingActionButton(
        key: const Key('plantillas-nueva-tarea'),
        // Sin vuelo Hero: el armazón de debajo tiene sus propios FAB.
        heroTag: null,
        tooltip: 'Nueva tarea que se repite',
        onPressed: () => context.push(
          '/tareas/nueva',
          extra: TaskValues(
            title: '',
            recurrenceType: RecurrenceType.daily,
            recurrenceStartDate: hoy,
          ),
        ),
        child: const Icon(AppIcons.add),
      ),
      body: OfflineNoticeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: anchoMaximoDeLista),
            child: ListView(
              // Hueco para que el botón flotante no tape la última tarjeta.
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                  child: Text(
                    'Tareas que se repiten. Toca una para cambiar su regla.',
                    style: ayuda,
                  ),
                ),
                ...tarjetas,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Plantilla extends StatelessWidget {
  const _Plantilla({
    super.key,
    required this.plantilla,
    required this.grupo,
    required this.hoy,
  });

  final RecurringTask plantilla;
  final LocalTaskGroup? grupo;
  final LocalDate hoy;

  @override
  Widget build(BuildContext context) {
    final t = plantilla.task;
    final tema = Theme.of(context);
    final e = tema.colorScheme;
    // Si la regla empieza más adelante, se busca desde su inicio: con más de
    // 400 días por delante la próxima caería fuera del horizonte del motor
    // (QA del bloque 5, leve 4). Sin ocurrencias pasadas no hay movidas.
    final inicio = t.recurrenceStartDate == null
        ? null
        : LocalDate.parse(t.recurrenceStartDate!);
    final desde = inicio != null && inicio.compareTo(hoy) > 0 ? inicio : hoy;
    final proxima = nextPendingOccurrence(
      engineTaskOf(t),
      desde,
      exceptions: plantilla.exceptions,
      completions: plantilla.completions,
      horizon: _horizonte,
    );
    // "Terminada" solo si la regla acaba dentro de lo buscado; si no tiene fin
    // (o acaba más allá), es que todo el próximo año está saltado o hecho.
    final fin = t.recurrenceEndDate == null
        ? null
        : LocalDate.parse(t.recurrenceEndDate!);
    final terminada =
        proxima == null &&
        fin != null &&
        fin.compareTo(desde.addDays(_horizonte)) < 0;
    // La edición se ancla en una ocurrencia con fecha original de hoy o posterior, que
    // no es la "Próxima" si una pasada se movió al futuro (hallazgo 1, QA bloque 5).
    final ancla = proxima == null
        ? null
        : editAnchorOccurrence(
            engineTaskOf(t),
            desde,
            exceptions: plantilla.exceptions,
            completions: plantilla.completions,
            horizon: _horizonte,
          );
    final editable = ancla != null;
    final nota = shortMonthNote(t);
    final regla = '${describeRule(t)} · ${horarioDePlantilla(t)}';
    final secundario = tema.textTheme.bodyMedium?.copyWith(
      color: e.onSurfaceVariant,
    );
    final pequeno = tema.textTheme.bodySmall?.copyWith(
      color: e.onSurfaceVariant,
    );
    final textoProxima = terminada
        ? null
        : proxima == null
        ? 'Ninguna pendiente en el próximo año'
        : 'Próxima: ${describeNext(proxima.date, hoy)}';

    final contenido = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    GroupChip.ofGroup(grupo, brightness: tema.brightness),
                    if (terminada)
                      Text(
                        'Terminada',
                        key: Key('plantilla-terminada-${t.id}'),
                        style: tema.textTheme.labelMedium?.copyWith(
                          color: e.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  t.title,
                  style: tema.textTheme.titleMedium?.copyWith(
                    color: terminada ? e.onSurfaceVariant : null,
                  ),
                ),
                const SizedBox(height: 2),
                Text(regla, style: secundario),
                if (textoProxima != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(textoProxima, style: pequeno),
                  ),
                if (nota != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(nota, style: pequeno),
                  ),
                // Solo queda una pasada movida: la tarjeta no reacciona, así que
                // se dice dónde editarla.
                if (!terminada && !editable)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('Edítala desde el Calendario', style: pequeno),
                  ),
              ],
            ),
          ),
          if (editable)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Icon(AppIcons.next, color: e.onSurfaceVariant),
            ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: terminada
            ? Semantics(
                label: '${t.title}, terminada',
                child: ExcludeSemantics(child: contenido),
              )
            // Solo queda una ocurrencia pasada movida al futuro: se ve, pero "esta y
            // las siguientes" no puede empezar en una fecha pasada (R6).
            : !editable
            ? contenido
            : InkWell(
                onTap: () => context.push(
                  '/tareas/editar',
                  extra: TaskEditRequest(
                    tarea: t,
                    ocurrencia: ancla,
                    alcance: EditScope.estaYSiguientes,
                  ),
                ),
                child: Semantics(
                  hint: 'Editar esta y las siguientes',
                  child: contenido,
                ),
              ),
      ),
    );
  }
}
