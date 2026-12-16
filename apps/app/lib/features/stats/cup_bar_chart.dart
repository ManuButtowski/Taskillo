// Gráfico de barras de copas (spec 007, research R12, T017): hecho con widgets, sin paquetes de
// gráficos. Barras proporcionales a las copas del día (vista mensual) o del mes (vista anual) con
// un eje de valores a la izquierda, etiquetas de eje legibles a 360 dp con la letra al 130 %, la
// parte provisional de cada barra al 50 % con borde (y su leyenda) y una etiqueta de lector de
// pantalla por barra ("15 de diciembre: 4 copas, 5 completadas").
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/occurrences/local_date.dart';
import '../../shared/ui/app_icons.dart';
import 'stats_format.dart';
import 'stats_providers.dart';
import 'stats_queries.dart';

/// Una barra: lo que se pinta, su etiqueta de eje (vacía si no la lleva) y lo
/// que lee el lector de pantalla.
@immutable
class CupBar {
  const CupBar({
    required this.label,
    required this.semantics,
    required this.stats,
    this.highlighted = false,
  });

  final String label;
  final String semantics;
  final CupStats stats;

  /// Hoy (vista mensual) o el mes en curso (vista anual).
  final bool highlighted;

  /// Parte de las copas que aún no confirmó el servidor.
  int get pendingCups => stats.cups - stats.confirmedCups;
}

/// "15 de diciembre: 4 copas, 5 completadas" (y ", pendiente de confirmar").
String semanticaDeBarra(String periodo, CupStats s) {
  if (s.cups == 0 && s.completed == 0) return '$periodo: sin copas';
  final cola = s.provisional ? ', pendiente de confirmar' : '';
  return '$periodo: ${textoDeCopas(s.cups)}, '
      '${textoDeCompletadas(s.completed)}$cola';
}

/// Barras de un mes: una por día (con ceros en los días sin completados).
List<CupBar> barrasDelMes(MonthStats mes, LocalDate hoy) {
  final dias = LocalDate.daysInMonth(mes.year, mes.month);
  return [
    for (var d = 1; d <= dias; d++)
      () {
        final dia = LocalDate(mes.year, mes.month, d);
        final s = mes.days[dia] ?? CupStats.zero;
        return CupBar(
          // Etiqueta el 1 y los múltiplos de 5.
          label: (d == 1 || d % 5 == 0) ? '$d' : '',
          semantics: semanticaDeBarra(diaYMes(dia), s),
          stats: s,
          highlighted: dia == hoy,
        );
      }(),
  ];
}

/// Barras de un año: una por mes. Con [inicial] la etiqueta es la inicial del
/// mes (cuando no caben tres letras).
List<CupBar> barrasDelAnio(
  YearStats anio,
  LocalDate hoy, {
  bool inicial = false,
}) {
  return [
    for (var m = 1; m <= 12; m++)
      CupBar(
        label: inicial ? nombreDeMes(m)[0].toUpperCase() : mesCorto(m),
        semantics: semanticaDeBarra(
          '${nombreDeMes(m)[0].toUpperCase()}${nombreDeMes(m).substring(1)}',
          anio.months[m - 1],
        ),
        stats: anio.months[m - 1],
        highlighted: anio.year == hoy.year && m == hoy.month,
      ),
  ];
}

/// Escala del eje: `(tope, paso)` con a lo sumo cuatro marcas (0, paso, ...).
/// Sin copas, 0 a 4. Con 20 copas, 0 / 10 / 20.
(int tope, int paso) escalaDelEje(int maximo) {
  if (maximo <= 0) return (4, 1);
  var paso = 1;
  var magnitud = 1;
  while (true) {
    var encontrado = false;
    for (final base in const [1, 2, 5]) {
      paso = base * magnitud;
      if (maximo / paso <= 3) {
        encontrado = true;
        break;
      }
    }
    if (encontrado) break;
    magnitud *= 10;
  }
  return ((maximo / paso).ceil() * paso, paso);
}

const _altoDelGrafico = 160.0;
const _tamanoDeEtiqueta = 11.0;

class CupBarChart extends StatelessWidget {
  const CupBarChart({super.key, required this.bars, this.gap = 1.5});

  final List<CupBar> bars;

  /// Hueco a cada lado de una barra.
  final double gap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final escala = MediaQuery.textScalerOf(context);
    final maximo = bars.fold<int>(0, (a, b) => math.max(a, b.stats.cups));
    final (tope, paso) = escalaDelEje(maximo);
    final estiloEje = tema.textTheme.labelSmall!.copyWith(
      color: esquema.onSurfaceVariant,
      fontSize: _tamanoDeEtiqueta,
    );
    final altoDeEtiqueta = escala.scale(_tamanoDeEtiqueta) * 1.5;
    final anchoDelEje =
        escala.scale(_tamanoDeEtiqueta) * 0.62 * '$tope'.length + 10;
    final marcas = [for (var v = 0; v <= tope; v += paso) v];
    final hayPendientes = bars.any((b) => b.pendingCups > 0);
    final lineas = Theme.of(context).dividerColor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Eje de valores.
            SizedBox(
              width: anchoDelEje,
              height: _altoDelGrafico + altoDeEtiqueta / 2,
              child: ExcludeSemantics(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (final v in marcas)
                      Positioned(
                        right: 6,
                        bottom: v / tope * _altoDelGrafico - altoDeEtiqueta / 2,
                        child: Text('$v', style: estiloEje),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: altoDeEtiqueta / 2),
                child: SizedBox(
                  height: _altoDelGrafico,
                  child: Stack(
                    children: [
                      for (final v in marcas)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: v / tope * _altoDelGrafico - 0.5,
                          child: ExcludeSemantics(
                            child: Container(height: 1, color: lineas),
                          ),
                        ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (final b in bars)
                            Expanded(
                              child: Semantics(
                                label: b.semantics,
                                container: true,
                                excludeSemantics: true,
                                child: Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: gap,
                                  ),
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: _Barra(bar: b, tope: tope),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        // Etiquetas del eje horizontal.
        Padding(
          padding: EdgeInsets.only(left: anchoDelEje, top: 4),
          child: SizedBox(
            height: altoDeEtiqueta,
            child: ExcludeSemantics(
              child: Row(
                children: [
                  for (final b in bars)
                    Expanded(
                      child: Center(
                        child: OverflowBox(
                          maxWidth: 56,
                          child: Text(
                            b.label,
                            maxLines: 1,
                            softWrap: false,
                            style: estiloEje.copyWith(
                              color: b.highlighted
                                  ? esquema.primary
                                  : esquema.onSurfaceVariant,
                              fontWeight: b.highlighted
                                  ? FontWeight.w700
                                  : FontWeight.w400,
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
        if (hayPendientes)
          Padding(
            padding: EdgeInsets.only(left: anchoDelEje, top: 8),
            child: const _Leyenda(key: Key('leyenda-pendientes')),
          ),
      ],
    );
  }
}

class _Barra extends StatelessWidget {
  const _Barra({required this.bar, required this.tope});

  final CupBar bar;
  final int tope;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    final confirmadas = bar.stats.confirmedCups;
    final pendientes = bar.pendingCups;
    if (confirmadas == 0 && pendientes == 0) return const SizedBox.shrink();
    final altoConfirmadas = confirmadas / tope * _altoDelGrafico;
    final altoPendientes = pendientes / tope * _altoDelGrafico;
    const arriba = BorderRadius.vertical(top: Radius.circular(3));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (pendientes > 0)
          Container(
            key: const Key('barra-pendiente'),
            height: math.max(altoPendientes, 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.5),
              border: Border.all(color: color, width: 1.5),
              borderRadius: confirmadas == 0 ? arriba : BorderRadius.zero,
            ),
          ),
        if (confirmadas > 0)
          Container(
            key: const Key('barra-confirmada'),
            height: math.max(altoConfirmadas, 2),
            decoration: BoxDecoration(
              color: color,
              borderRadius: pendientes == 0 ? arriba : BorderRadius.zero,
            ),
          ),
      ],
    );
  }
}

class _Leyenda extends StatelessWidget {
  const _Leyenda({super.key});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final color = tema.colorScheme.primary;
    Widget muestra(Widget caja, String texto) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        caja,
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            texto,
            style: tema.textTheme.labelMedium!.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
    return ExcludeSemantics(
      child: Wrap(
        spacing: 16,
        runSpacing: 4,
        children: [
          muestra(
            Container(width: 12, height: 12, color: color),
            'Confirmadas',
          ),
          muestra(
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.5),
                border: Border.all(color: color, width: 1.5),
              ),
            ),
            'Pendientes de confirmar',
          ),
        ],
      ),
    );
  }
}

/// Título de un periodo con las flechas de anterior y siguiente (48 dp).
class PeriodNavigator extends StatelessWidget {
  const PeriodNavigator({
    super.key,
    required this.title,
    required this.onPrevious,
    required this.onNext,
    required this.previousLabel,
    required this.nextLabel,
  });

  final String title;
  final VoidCallback onPrevious;

  /// Nulo en el periodo actual: no se pasa del presente.
  final VoidCallback? onNext;
  final String previousLabel;
  final String nextLabel;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton(
        key: const Key('periodo-anterior'),
        tooltip: previousLabel,
        onPressed: onPrevious,
        icon: const Icon(AppIcons.previous),
      ),
      Expanded(
        child: Semantics(
          header: true,
          liveRegion: true,
          child: Text(
            title,
            key: const Key('periodo-titulo'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ),
      IconButton(
        key: const Key('periodo-siguiente'),
        tooltip: nextLabel,
        onPressed: onNext,
        icon: const Icon(AppIcons.next),
      ),
    ],
  );
}

/// Gráfico del modo elegido (mes o año) con su navegación y sus totales, con los
/// datos de la base local.
class CupsChartSection extends ConsumerWidget {
  const CupsChartSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modo = ref.watch(statsChartModeProvider);
    final hoy = ref.watch(statsTodayProvider);
    return modo == StatsChartMode.month
        ? _GraficoMensual(hoy: hoy)
        : _GraficoAnual(hoy: hoy);
  }
}

/// Marca de pendiente de los totales con algún día sin confirmar.
String _cola(CupStats t) => t.provisional ? ', pendiente de confirmar' : '';

String _colaVisible(CupStats t) => t.provisional ? ' · pendiente' : '';

String _totales(CupStats t) =>
    '${textoDeCopas(t.cups)} · ${textoDeCompletadas(t.completed)}';

class _GraficoMensual extends ConsumerWidget {
  const _GraficoMensual({required this.hoy});

  final LocalDate hoy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ancla = ref.watch(statsMonthAnchorProvider);
    final datos = ref.watch(statsMonthProvider);
    final enCurso = ancla.year == hoy.year && ancla.month == hoy.month;
    final mes = datos.value;
    final titulo = mesYAnio(ancla.year, ancla.month);
    final tema = Theme.of(context);
    return Column(
      key: const Key('grafico-mensual'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PeriodNavigator(
          title: titulo,
          previousLabel: 'Mes anterior',
          nextLabel: 'Mes siguiente',
          onPrevious: ref.read(statsMonthAnchorProvider.notifier).previous,
          onNext: enCurso
              ? null
              : ref.read(statsMonthAnchorProvider.notifier).next,
        ),
        const SizedBox(height: 8),
        if (mes == null)
          const _Cargando()
        else ...[
          CupBarChart(bars: barrasDelMes(mes, hoy), gap: 1),
          const SizedBox(height: 12),
          Semantics(
            container: true,
            label: 'Total del mes: ${_totales(mes.total)}${_cola(mes.total)}',
            excludeSemantics: true,
            child: Text(
              'Total del mes · ${_totales(mes.total)}${_colaVisible(mes.total)}',
              key: const Key('total-del-mes'),
              style: tema.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 4),
          for (final s in mes.weeks)
            _FilaDeSemana(
              key: ValueKey('semana-${s.range.from}'),
              rango: textoDeSemana(s.range),
              totales: _totales(s.stats),
              pendiente: s.stats.provisional,
            ),
        ],
      ],
    );
  }
}

class _FilaDeSemana extends StatelessWidget {
  const _FilaDeSemana({
    super.key,
    required this.rango,
    required this.totales,
    required this.pendiente,
  });

  final String rango;
  final String totales;
  final bool pendiente;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final suave = tema.colorScheme.onSurfaceVariant;
    return Semantics(
      container: true,
      label:
          'Semana del $rango: $totales'
          '${pendiente ? ', pendiente de confirmar' : ''}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: MediaQuery.textScalerOf(context).scale(92),
              child: Text(rango, style: tema.textTheme.bodyMedium),
            ),
            Expanded(
              child: Text(
                pendiente ? '$totales · pendiente' : totales,
                textAlign: TextAlign.end,
                style: tema.textTheme.bodyMedium?.copyWith(color: suave),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GraficoAnual extends ConsumerWidget {
  const _GraficoAnual({required this.hoy});

  final LocalDate hoy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final anio = ref.watch(statsYearAnchorProvider);
    final datos = ref.watch(statsYearProvider);
    final anual = datos.value;
    final tema = Theme.of(context);
    return LayoutBuilder(
      builder: (context, c) {
        // Tres letras por mes si caben en cada columna; si no, la inicial.
        final columna = (c.maxWidth - 40) / 12;
        final cabenTres =
            columna >= MediaQuery.textScalerOf(context).scale(11) * 2.4;
        return Column(
          key: const Key('grafico-anual'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PeriodNavigator(
              title: '$anio',
              previousLabel: 'Año anterior',
              nextLabel: 'Año siguiente',
              onPrevious: ref.read(statsYearAnchorProvider.notifier).previous,
              onNext: anio >= hoy.year
                  ? null
                  : ref.read(statsYearAnchorProvider.notifier).next,
            ),
            const SizedBox(height: 8),
            if (anual == null)
              const _Cargando()
            else ...[
              CupBarChart(
                bars: barrasDelAnio(anual, hoy, inicial: !cabenTres),
                gap: 3,
              ),
              const SizedBox(height: 12),
              Semantics(
                container: true,
                label:
                    'Total del año: ${_totales(anual.total)}${_cola(anual.total)}',
                excludeSemantics: true,
                child: Text(
                  'Total del año · ${_totales(anual.total)}${_colaVisible(anual.total)}',
                  key: const Key('total-del-anio'),
                  style: tema.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _Cargando extends StatelessWidget {
  const _Cargando();

  @override
  Widget build(BuildContext context) => const SizedBox(
    height: _altoDelGrafico,
    child: Center(child: CircularProgressIndicator()),
  );
}
