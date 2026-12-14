// Cuadrante semanal (FR-013, research R11; láminas 8 y 13): cabecera fija de lunes a
// domingo y un eje común de 24 h con siete columnas. Solo pinta: el reparto por día sale
// de `week_layout.dart` y los minutos y el día de una posición, de `day_layout.dart` y
// `dayFromDx`.
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/groups/catalogo.dart';

import 'day_layout.dart';
import 'day_screen.dart' show nombresDeDia, nombresDeMes;
import 'day_timeline.dart';
import 'week_layout.dart';

/// Letras de la cabecera compacta (lámina 8).
const _letras = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];

/// Nombres de la cabecera amplia (lámina 13).
const _nombres = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

/// Separación entre bloques y lo que hay debajo o al lado, en dp.
const _hueco = 2.0;

/// Alto mínimo de un bloque con sitio libre debajo (como en el día).
const _altoMinimo = 32.0 + _hueco;

/// Periodo del Cuadrante en modo Semana (láminas 8 y 13): "7 – 13 de diciembre",
/// "30 de noviembre – 6 de diciembre" si cruza de mes y "28 de diciembre de 2026 – 3
/// de enero de 2027" si cruza de año. Con el año si no es el de hoy o si [conAnio].
String textoDePeriodoSemana(
  List<LocalDate> dias,
  LocalDate hoy, {
  bool conAnio = false,
}) {
  final a = dias.first, b = dias.last;
  String mes(LocalDate d) => nombresDeMes[d.month - 1];
  if (a.year != b.year) {
    return '${a.day} de ${mes(a)} de ${a.year} – ${b.day} de ${mes(b)} de '
        '${b.year}';
  }
  final anio = conAnio || b.year != hoy.year ? ' de ${b.year}' : '';
  if (a.month != b.month) {
    return '${a.day} de ${mes(a)} – ${b.day} de ${mes(b)}$anio';
  }
  return '${a.day} – ${b.day} de ${mes(b)}$anio';
}

/// Cabecera fija de la semana: letra y número de cada día (compacto) o "Lunes 7"
/// (amplio), con hoy resaltado. Tocar un día lo abre en modo Día.
class WeekHeader extends StatelessWidget {
  const WeekHeader({
    super.key,
    required this.dias,
    required this.hoy,
    required this.onDia,
    this.detallada = false,
  });

  final List<LocalDate> dias;
  final LocalDate hoy;
  final void Function(LocalDate) onDia;
  final bool detallada;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    return Row(
      key: const Key('semana-cabecera'),
      children: [
        const SizedBox(width: anchoDeHoras),
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Semantics(
              button: true,
              selected: dias[i] == hoy,
              excludeSemantics: true,
              label:
                  '${dias[i] == hoy ? 'Hoy, ' : ''}'
                  '${nombresDeDia[i]} ${dias[i].day} de '
                  '${nombresDeMes[dias[i].month - 1]}',
              hint: 'Abre el día',
              onTap: () => onDia(dias[i]),
              child: InkWell(
                key: Key('semana-dia-${dias[i]}'),
                onTap: () => onDia(dias[i]),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Center(
                    child: detallada
                        // Una fecha nunca se recorta: si no cabe, se reduce.
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${_nombres[i]} ${dias[i].day}',
                                maxLines: 1,
                                softWrap: false,
                                style: tema.textTheme.labelLarge?.copyWith(
                                  color: dias[i] == hoy
                                      ? esquema.primary
                                      : esquema.onSurfaceVariant,
                                  fontWeight: dias[i] == hoy
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          )
                        : _compacta(context, i),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _compacta(BuildContext context, int i) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final esHoy = dias[i] == hoy;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _letras[i],
            style: tema.textTheme.labelSmall?.copyWith(
              color: esquema.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: esHoy
                ? BoxDecoration(color: esquema.primary, shape: BoxShape.circle)
                : null,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${dias[i].day}',
                softWrap: false,
                style: tema.textTheme.bodyLarge?.copyWith(
                  color: esHoy ? esquema.onPrimary : esquema.onSurface,
                  fontWeight: esHoy ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Eje común de la semana con los bloques de cada día, la columna de hoy sombreada,
/// la línea de "ahora" y la guía del arrastre.
class WeekTimeline extends StatelessWidget {
  const WeekTimeline({
    super.key,
    required this.dias,
    required this.hoy,
    required this.porDia,
    required this.tareas,
    required this.grupos,
    required this.onAbrir,
    required this.onFondo,
    this.ahora,
    this.guia,
    this.detallada = false,
  });

  final List<LocalDate> dias;
  final LocalDate hoy;
  final Map<LocalDate, DayLayout> porDia;
  final Map<String, LocalTask> tareas;
  final Map<String, LocalTaskGroup> grupos;

  /// Se toca un bloque o una marca.
  final void Function(DaySlice) onAbrir;

  /// Se toca el fondo: día y minuto de la franja (redondeado a 15 min).
  final void Function(LocalDate dia, int minuto) onFondo;

  /// Minuto de reloj de "ahora" (solo se dibuja si hoy está en la semana).
  final int? ahora;

  /// Día (0-6) y minuto de la guía mientras se arrastra una tarea sin hora.
  final ({int dia, int minuto})? guia;

  /// Amplio: título y horario en los bloques; compacto: solo el icono del grupo.
  final bool detallada;

  static double _y(int minuto) => minuto / 60 * alturaDeHora;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return LayoutBuilder(
      builder: (context, c) {
        final columna = (c.maxWidth - anchoDeHoras) / 7;
        final hoyEn = dias.indexOf(hoy);
        return SizedBox(
          key: const Key('semana-eje'),
          height: altoDelEje,
          width: c.maxWidth,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: GestureDetector(
                  key: const Key('semana-fondo'),
                  behavior: HitTestBehavior.opaque,
                  // Para el lector y el teclado, crear es el botón "Nueva
                  // tarea": un toque sin posición crearía el lunes a las 00:00.
                  excludeFromSemantics: true,
                  onTapUp: (d) => onFondo(
                    dias[dayFromDx(d.localPosition.dx - anchoDeHoras, columna)],
                    minuteFromDy(d.localPosition.dy, alturaDeHora),
                  ),
                ),
              ),
              if (hoyEn >= 0)
                Positioned(
                  key: const Key('semana-columna-hoy'),
                  left: anchoDeHoras + hoyEn * columna,
                  width: columna,
                  top: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    child: ColoredBox(
                      color: tema.colorScheme.primary.withValues(alpha: 0.06),
                    ),
                  ),
                ),
              for (var h = 0; h < 24; h++) ..._hora(h, tema),
              for (var i = 1; i < 7; i++)
                Positioned(
                  left: anchoDeHoras + i * columna,
                  width: 1,
                  top: 0,
                  bottom: 0,
                  child: IgnorePointer(
                    child: ColoredBox(
                      color: tema.colorScheme.outlineVariant.withValues(
                        alpha: 0.6,
                      ),
                    ),
                  ),
                ),
              for (var i = 0; i < 7; i++) ..._dia(context, i, columna),
              if (ahora != null && hoyEn >= 0) _lineaAhora(tema, hoyEn, columna),
              if (guia != null) _guia(tema, guia!, columna),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _hora(int h, ThemeData tema) => [
    Positioned(
      left: 0,
      top: _y(h * 60) - 8,
      width: anchoDeHoras - 6,
      child: ExcludeSemantics(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: Text(
            horaDeMinuto(h * 60),
            style: tema.textTheme.labelSmall?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    ),
    Positioned(
      left: anchoDeHoras,
      right: 0,
      top: _y(h * 60),
      height: 1,
      child: IgnorePointer(
        child: ColoredBox(color: tema.colorScheme.outlineVariant),
      ),
    ),
  ];

  List<Widget> _dia(BuildContext context, int i, double columna) {
    final dia = dias[i];
    final reparto = porDia[dia];
    if (reparto == null) return const [];
    final x = anchoDeHoras + i * columna;
    return [
      for (final b in reparto.layout.placed)
        if (!b.hidden)
          _bloque(context, dia, b, x, columna, reparto.layout.placed),
      for (final s in reparto.marks) _marca(context, dia, s, x, columna),
      for (final g in reparto.layout.overflowGroups)
        _mas(context, dia, g, x, columna),
    ];
  }

  Widget _bloque(
    BuildContext context,
    LocalDate dia,
    PlacedBlock b,
    double x,
    double columna,
    List<PlacedBlock> colocados,
  ) {
    final tema = Theme.of(context);
    final s = b.slice;
    final tarea = tareas[s.occurrence.taskId]!;
    final grupo = grupos[tarea.groupId];
    final hecha = s.occurrence.done;
    final base = colorDeGrupo(grupo, brillo: tema.brightness);
    final (fondo, texto, secundario, colorDeIcono) = coloresDeBloque(
      base,
      tema.colorScheme,
      hecha: hecha,
    );
    final ancho = columna / b.columns;
    // Como en el día: un bloque corto se alarga hasta 32 dp para poder tocarlo, sin
    // pasar por encima del siguiente de su columna.
    final siguiente = colocados
        .where(
          (o) =>
              !o.hidden &&
              o.column == b.column &&
              o.slice.startMinute >= s.endMinute!,
        )
        .map((o) => o.slice.startMinute)
        .fold<int?>(null, (a, m) => a == null || m < a ? m : a);
    final hastaElSiguiente = siguiente == null
        ? double.infinity
        : _y(siguiente) - _y(s.startMinute);
    final minimo = hastaElSiguiente < _altoMinimo
        ? hastaElSiguiente
        : _altoMinimo;
    final natural = _y(s.endMinute!) - _y(s.startMinute);
    final alto = (natural > minimo ? natural : minimo) - _hueco;
    final estilo = tema.textTheme.labelSmall?.copyWith(color: texto);
    final altoDeLinea =
        MediaQuery.textScalerOf(context).scale(estilo?.fontSize ?? 11) *
        (estilo?.height ?? 1.45);
    final lineas = ((alto - 6) / altoDeLinea).floor();
    final icono = iconoDeGrupo(grupo?.icon);
    final Widget contenido;
    if (detallada && lineas >= 1) {
      final lineasDeTitulo = lineas >= 3 ? 2 : 1;
      contenido = Padding(
        padding: const EdgeInsets.fromLTRB(6, 3, 4, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tarea.title,
              maxLines: lineasDeTitulo,
              overflow: TextOverflow.ellipsis,
              style: estilo?.copyWith(
                fontWeight: FontWeight.w500,
                decoration: hecha ? TextDecoration.lineThrough : null,
              ),
            ),
            if (lineas > lineasDeTitulo)
              Text(
                rangoDeHoras(s),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: estilo?.copyWith(color: secundario),
              ),
          ],
        ),
      );
    } else if (!detallada && icono != null && alto >= 18) {
      // Compacto: solo el icono del grupo (lámina 8).
      contenido = Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Icon(
            icono,
            key: Key('icono-${s.occurrence.taskId}-$dia'),
            size: 14,
            fill: 1,
            color: colorDeIcono,
          ),
        ),
      );
    } else {
      contenido = const SizedBox.shrink();
    }
    return Positioned(
      left: x + b.column * ancho + 1,
      top: _y(s.startMinute),
      width: ancho - _hueco,
      height: alto,
      child: Semantics(
        button: true,
        excludeSemantics: true,
        label:
            '${etiquetaDeBloque(s, tarea, grupo)}, '
            '${nombresDeDia[dia.isoWeekday - 1]} ${dia.day}',
        onTap: () => onAbrir(s),
        child: Material(
          key: Key('bloque-${s.occurrence.taskId}-$dia'),
          color: fondo,
          borderRadius: BorderRadius.circular(6),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onAbrir(s),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ColoredBox(
                  color: hecha ? base.withValues(alpha: 0.5) : base,
                  child: const SizedBox(width: anchoDeBarra),
                ),
                Expanded(child: ClipRect(child: contenido)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Marca sin duración: línea del color del grupo en su día con un punto; toda la
  /// franja de 48 dp se puede tocar.
  Widget _marca(
    BuildContext context,
    LocalDate dia,
    DaySlice s,
    double x,
    double columna,
  ) {
    final tema = Theme.of(context);
    final tarea = tareas[s.occurrence.taskId]!;
    final grupo = grupos[tarea.groupId];
    final color = colorDeGrupo(grupo, brillo: tema.brightness);
    final y = _y(s.startMinute);
    return Positioned(
      left: x,
      width: columna,
      top: y - 24,
      height: 48,
      child: Semantics(
        button: true,
        excludeSemantics: true,
        label:
            '${etiquetaDeBloque(s, tarea, grupo)}, '
            '${nombresDeDia[dia.isoWeekday - 1]} ${dia.day}',
        onTap: () => onAbrir(s),
        // `InkWell`: se alcanza con el tabulador y se abre con Intro (QA del
        // bloque 4, leve 5).
        child: InkWell(
          onTap: () => onAbrir(s),
          child: Stack(
            key: Key('marca-${s.occurrence.taskId}-$dia'),
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 2,
                right: 2,
                top: 23,
                height: 2,
                child: ColoredBox(color: color),
              ),
              Positioned(
                left: 0,
                top: 20,
                width: 8,
                height: 8,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _mas(
    BuildContext context,
    LocalDate dia,
    OverflowGroup g,
    double x,
    double columna,
  ) {
    final tema = Theme.of(context);
    void abrir() => mostrarTareasOcultas(context, g, tareas, grupos, onAbrir);
    return Positioned(
      left: x + columna - 48,
      width: 48,
      top: _y(g.startMinute) + 2 - 14,
      child: Semantics(
        button: true,
        excludeSemantics: true,
        label:
            '${g.count} tareas más el ${nombresDeDia[dia.isoWeekday - 1]} '
            'a partir de las ${horaDeMinuto(g.startMinute)}',
        onTap: abrir,
        child: ZonaTactil(
          onTap: abrir,
          child: Material(
            key: Key('mas-$dia-${g.startMinute}'),
            color: tema.colorScheme.inverseSurface,
            shape: const StadiumBorder(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              child: Text(
                '+${g.count}',
                style: tema.textTheme.labelSmall?.copyWith(
                  color: tema.colorScheme.onInverseSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _lineaAhora(ThemeData tema, int i, double columna) {
    final color = tema.colorScheme.error;
    return Positioned(
      key: const Key('linea-ahora'),
      left: anchoDeHoras + i * columna,
      width: columna,
      top: _y(ahora!) - 1,
      height: 2,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(child: ColoredBox(color: color)),
              Positioned(
                left: -4,
                top: -3,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _guia(ThemeData tema, ({int dia, int minuto}) g, double columna) {
    final color = tema.colorScheme.primary;
    final y = _y(g.minuto);
    return Positioned.fill(
      key: const Key('guia-hora'),
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                key: Key('guia-dia-${g.dia}'),
                left: anchoDeHoras + g.dia * columna,
                width: columna,
                top: y,
                height: alturaDeHora / 2,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    border: Border(top: BorderSide(color: color, width: 2)),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                top: y - 10,
                width: anchoDeHoras - 4,
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      horaDeMinuto(g.minuto),
                      style: tema.textTheme.labelSmall?.copyWith(
                        color: tema.colorScheme.onPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
