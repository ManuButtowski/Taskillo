// Pantalla de estadísticas (spec 007, research R12, T016): `/perfil/estadisticas`, hija de la
// pestaña Perfil. Abre en la vista mensual del mes en curso y con todos los grupos. Arriba, el
// filtro de grupo y el selector Mes / Año; debajo, el gráfico de copas, la racha con su meta y el
// ranking de mis grupos. En compacto y medio, una columna (máx. 720 dp); en amplio, dos columnas.
// Todo se calcula con la base local, sin red.
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/breakpoints.dart';
import '../../core/theme.dart';
import '../../data/local/database.dart';
import '../../shared/ui/app_icons.dart';
import '../../shared/ui/app_notice.dart';
import '../../shared/ui/empty_state.dart';
import '../../shared/ui/group_chip.dart';
import '../../sync/offline_notice.dart';
import '../../sync/sync_indicator.dart';
import '../../shared/ui/top_bar.dart';
import '../tasks/pending_deletions.dart' show visibleGroupsProvider;
import 'cup_bar_chart.dart';
import '../auth/auth_providers.dart';
import 'gamification_repository.dart';
import 'group_ranking.dart';
import 'stats_providers.dart';
import 'stats_queries.dart';
import 'streak_goal_dialog.dart';

/// Texto del estado vacío (research R12).
const textoSinCopas =
    'Completa tareas para ganar copas. Cada tarea completada vale una copa, '
    'hasta 20 al día.';

class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  @override
  void initState() {
    super.initState();
    // Los providers no se pueden tocar mientras se construye el árbol.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Se abre en global, mes en curso y ranking de siempre, aunque se saliera
      // de aquí con otro filtro; y con los ajustes (meta y tope) al día.
      ref.read(statsGroupFilterProvider.notifier).set(const AllGroups());
      ref.read(statsChartModeProvider.notifier).set(StatsChartMode.month);
      ref.read(statsRankingPeriodProvider.notifier).set(StatsPeriod.allTime);
      ref.invalidate(statsMonthAnchorProvider);
      ref.invalidate(statsYearAnchorProvider);
      final yo = sessionUserIdOf(ref.read(sessionProvider));
      if (yo != null) {
        ref.read(gamificationSettingsProvider.notifier).refresh(yo);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final resumen = ref.watch(statsSummaryProvider);
    final amplio = windowClassOf(context) == WindowClass.expanded;
    final vacio =
        resumen.value != null &&
        resumen.value!.cups == 0 &&
        resumen.value!.completed == 0;
    return Scaffold(
      key: const Key('pantalla-estadisticas'),
      appBar: const TopBar(
        title: 'Estadísticas',
        leading: BackButton(),
        sync: SyncIndicator(),
      ),
      body: OfflineNoticeArea(
        child: SafeArea(
          child: vacio
              ? const _Vacio()
              : amplio
              ? const _Amplio()
              : const _UnaColumna(),
        ),
      ),
    );
  }
}

class _Vacio extends StatelessWidget {
  const _Vacio();

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: anchoMaximoDeLista),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const EmptyState(
              key: Key('estadisticas-vacio'),
              icon: AppIcons.trophy,
              title: 'Todavía no tienes copas',
              message: textoSinCopas,
            ),
            const SizedBox(height: 16),
            // La meta diaria se puede fijar antes de la primera copa.
            _tarjeta(const StreakCard()),
          ],
        ),
      ),
    ),
  );
}

Widget _tarjeta(Widget hijo) => Card(
  margin: EdgeInsets.zero,
  child: Padding(padding: const EdgeInsets.all(16), child: hijo),
);

/// Aviso de copas pendientes y de error de carga (arriba de todo).
class _Avisos extends ConsumerWidget {
  const _Avisos();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resumen = ref.watch(statsSummaryProvider);
    final pendiente = resumen.value?.provisional ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (resumen.hasError && resumen.value == null) ...[
          const AppNotice(
            key: Key('estadisticas-error'),
            kind: NoticeKind.error,
            message: 'No se han podido calcular las estadísticas.',
          ),
          const SizedBox(height: 12),
        ],
        if (pendiente) ...[
          const AppNotice(
            key: Key('estadisticas-pendientes'),
            kind: NoticeKind.info,
            title: 'Pendiente de confirmar',
            message:
                'Algunas copas se han calculado sin conexión. Se confirman '
                'cuando el servidor las revisa; hasta entonces cuentan como '
                'una estimación.',
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

/// Filtro de grupo y selector Mes / Año.
class _Controles extends ConsumerWidget {
  const _Controles();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modo = ref.watch(statsChartModeProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _FiltroDeGrupo(),
        const SizedBox(height: 12),
        SegmentedButton<StatsChartMode>(
          key: const Key('selector-mes-anio'),
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: StatsChartMode.month, label: Text('Mes')),
            ButtonSegment(value: StatsChartMode.year, label: Text('Año')),
          ],
          selected: {modo},
          onSelectionChanged: (s) =>
              ref.read(statsChartModeProvider.notifier).set(s.first),
        ),
      ],
    );
  }
}

class _FiltroDeGrupo extends ConsumerWidget {
  const _FiltroDeGrupo();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filtro = ref.watch(statsGroupFilterProvider);
    final grupos =
        ref.watch(visibleGroupsProvider).value ?? const <LocalTaskGroup>[];
    // Un grupo borrado no puede seguir de filtro.
    if (filtro is OneGroup && !grupos.any((g) => g.id == filtro.groupId)) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (ref.context.mounted) {
          ref.read(statsGroupFilterProvider.notifier).set(const AllGroups());
        }
      });
    }
    final brillo = Theme.of(context).brightness;
    void elegir(GroupFilter f) =>
        ref.read(statsGroupFilterProvider.notifier).set(f);
    return SingleChildScrollView(
      key: const Key('filtro-de-grupo'),
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _OpcionDeFiltro(
            key: const Key('filtro-todos'),
            nombre: 'Todos',
            seleccionado: filtro is AllGroups,
            onTap: () => elegir(const AllGroups()),
            chip: GroupChip(name: 'Todos', color: colorSinGrupo),
          ),
          for (final g in grupos)
            _OpcionDeFiltro(
              key: Key('filtro-grupo-${g.id}'),
              nombre: g.name,
              seleccionado: filtro == OneGroup(g.id),
              onTap: () => elegir(OneGroup(g.id)),
              chip: GroupChip.ofGroup(g, brightness: brillo),
            ),
          _OpcionDeFiltro(
            key: const Key('filtro-sin-grupo'),
            nombre: 'Sin grupo',
            seleccionado: filtro is NoGroup,
            onTap: () => elegir(const NoGroup()),
            chip: GroupChip.ofGroup(null, brightness: brillo),
          ),
        ],
      ),
    );
  }
}

class _OpcionDeFiltro extends StatelessWidget {
  const _OpcionDeFiltro({
    super.key,
    required this.nombre,
    required this.seleccionado,
    required this.onTap,
    required this.chip,
  });

  final String nombre;
  final bool seleccionado;
  final VoidCallback onTap;
  final Widget chip;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      selected: seleccionado,
      onTap: onTap,
      label: 'Filtrar por $nombre',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: seleccionado ? color : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (seleccionado) ...[
                        Icon(AppIcons.check, size: 16, color: color),
                        const SizedBox(width: 2),
                      ],
                      chip,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compacto y medio: una columna de ancho máximo 720 dp.
class _UnaColumna extends StatelessWidget {
  const _UnaColumna();

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: anchoMaximoDeLista),
      child: ListView(
        key: const Key('estadisticas-una-columna'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          const _Avisos(),
          const _Controles(),
          const SizedBox(height: 16),
          _tarjeta(const CupsChartSection()),
          const SizedBox(height: 16),
          _tarjeta(const StreakCard()),
          const SizedBox(height: 16),
          _tarjeta(const GroupRanking()),
        ],
      ),
    ),
  );
}

/// Amplio: el gráfico y las semanas a la izquierda; la racha, la meta y el
/// ranking a la derecha.
class _Amplio extends StatelessWidget {
  const _Amplio();

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(20),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Avisos(),
            const _Controles(),
            const SizedBox(height: 16),
            Row(
              key: const Key('estadisticas-dos-columnas'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: _tarjeta(const CupsChartSection())),
                const SizedBox(width: 16),
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _tarjeta(const StreakCard()),
                      const SizedBox(height: 16),
                      _tarjeta(const GroupRanking()),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
