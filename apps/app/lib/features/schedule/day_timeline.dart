// Eje de 24 h del cuadrante (research R4 a R6 y R12). Solo pinta: el reparto en columnas,
// el recorte por día y los minutos salen de las funciones puras de `day_layout.dart`.
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/clock_time.dart';
import 'package:taskillo/features/groups/catalogo.dart';

import 'day_layout.dart';

/// Alto de una hora del eje, en dp (research R4).
const alturaDeHora = 56.0;

/// Ancho reservado a las etiquetas de hora.
const anchoDeHoras = 52.0;

/// Ancho mínimo de una columna de solapamiento (research R5).
const anchoMinimoDeColumna = 96.0;

/// Separación entre un bloque y lo que hay justo debajo, en dp (T043).
const _separacion = 2.0;

/// Alto mínimo de un bloque con sitio libre debajo (32 dp más la separación).
const _altoMinimoLibre = 32.0 + _separacion;

/// Letra mínima de un bloque tan corto que no cabe una línea con la letra normal (T042).
const _letraMinimaDeBloque = 9.0;

/// Lado mínimo de una zona táctil (Material, 48 dp).
const _ladoTactil = 48.0;

/// Lo que sobra por arriba de una marca de unos 20 dp para llegar a 48 dp.
const _margenTactil = 14.0;

/// Alto aproximado de la etiqueta de una marca (una línea de `labelMedium` y 2 dp de relleno).
const _altoDeMarca = 20.0;

/// Alto aproximado del título (una línea) de un bloque, con su relleno superior.
const _altoDeTitulo = 18.0;

/// Separación entre la línea de una marca y su etiqueta.
const _huecoDeMarca = 4.0;

/// Marcas cuya etiqueta se dibuja por encima de la línea (V2): las que, debajo, taparían el
/// título de un bloque que empieza justo después (p. ej. marca a las 16:00 y bloque a las 16:15).
/// Si arriba también chocara con otro bloque, se queda debajo.
Set<int> marcasConEtiquetaArriba(
  Iterable<int> minutosDeMarca,
  Iterable<int> inicioDeBloques,
) {
  bool choca(double desde, double hasta, Iterable<int> inicios) => inicios.any((m) {
    final y = m / 60 * alturaDeHora;
    return y + 2 < hasta && y + _altoDeTitulo > desde;
  });
  final arriba = <int>{};
  for (final m in minutosDeMarca) {
    final y = m / 60 * alturaDeHora;
    final debajo = choca(y + _huecoDeMarca, y + _huecoDeMarca + _altoDeMarca, inicioDeBloques);
    final encima = choca(y - _huecoDeMarca - _altoDeMarca, y - _huecoDeMarca, inicioDeBloques);
    if (debajo && !encima) arriba.add(m);
  }
  return arriba;
}

/// Tiempo que ocupa el eje completo (00:00-24:00).
const altoDelEje = 24 * alturaDeHora;

/// Etiqueta "HH:MM" de un minuto de reloj (1440 es "24:00").
String horaDeMinuto(int minuto) =>
    minuto >= 1440 ? '24:00' : formatClockTime(minuto);

/// "10:00–11:30" de un tramo, con las horas reales de la ocurrencia (aunque el tramo
/// del día esté recortado por la medianoche).
String rangoDeHoras(DaySlice s) {
  final o = s.occurrence;
  final inicio = formatClockTime(o.startTime!);
  final fin = o.endTime;
  if (fin == null || o.durationMinutes == null) return inicio;
  return '$inicio–${horaDeMinuto(fin)}';
}

/// Texto para lectores de pantalla: título, hora y grupo (R12).
String etiquetaDeBloque(DaySlice s, LocalTask tarea, LocalTaskGroup? grupo) {
  final o = s.occurrence;
  final inicio = formatClockTime(o.startTime!);
  final fin = o.endTime;
  final hora = (fin == null || o.durationMinutes == null)
      ? 'a las $inicio'
      : '$inicio a ${horaDeMinuto(fin)}';
  return [
    tarea.title,
    hora,
    if (grupo != null) 'grupo ${grupo.name}',
    if (s.fromPreviousDay) 'continúa del día anterior',
    if (s.intoNextDay) 'sigue al día siguiente',
    if (o.done) 'hecha',
  ].join(', ');
}

/// Ancho de la barra lateral con el color del grupo de un bloque (lámina 8).
const anchoDeBarra = 3.0;

/// Fondo suave, texto, texto secundario e icono de un bloque de [base] (lámina
/// 8): el color del grupo mezclado con la superficie y el texto del tema,
/// comprobado a 4,5:1 (SC-006). Una hecha va más apagada y con el texto en gris
/// si llega al contraste. El icono del grupo (semana compacta) es el color del
/// grupo, oscurecido hacia el texto lo justo para llegar a 3:1 sobre el fondo
/// (elemento gráfico; hallazgo 2 del QA del bloque 4).
(Color fondo, Color texto, Color secundario, Color icono) coloresDeBloque(
  Color base,
  ColorScheme esquema, {
  bool hecha = false,
}) {
  final oscuro = esquema.brightness == Brightness.dark;
  final alfa = hecha ? 0.08 : (oscuro ? 0.26 : 0.16);
  final fondo = Color.alphaBlend(base.withValues(alpha: alfa), esquema.surface);
  Color legible(Color c) =>
      contrasteWcag(c, fondo) >= 4.5 ? c : esquema.onSurface;
  final secundario = legible(esquema.onSurfaceVariant);
  var icono = base;
  for (var t = 0.05; contrasteWcag(icono, fondo) < 3 && t <= 1; t += 0.05) {
    icono = Color.lerp(base, esquema.onSurface, t)!;
  }
  return (
    fondo,
    hecha ? secundario : esquema.onSurface,
    secundario,
    hecha ? secundario : icono,
  );
}

/// Eje de horas con los bloques, las marcas y la línea de "ahora".
class DayTimeline extends StatelessWidget {
  const DayTimeline({
    super.key,
    required this.slices,
    required this.tareas,
    required this.grupos,
    required this.onAbrir,
    required this.onFondo,
    this.ahora,
    this.guia,
  });

  /// Tramos del día (con hora); los hay con y sin duración.
  final List<DaySlice> slices;

  /// Tarea de cada tramo, por `taskId`.
  final Map<String, LocalTask> tareas;
  final Map<String, LocalTaskGroup> grupos;

  /// Se toca un bloque o una marca.
  final void Function(DaySlice) onAbrir;

  /// Se toca el fondo del eje (ni un bloque ni una marca): minuto de la franja, redondeado
  /// a 15 min.
  final void Function(int minuto) onFondo;

  /// Minuto de reloj de "ahora" si el día mostrado es hoy.
  final int? ahora;

  /// Minuto de la guía que se dibuja mientras se arrastra una tarea sin hora.
  final int? guia;

  static double _y(int minuto) => minuto / 60 * alturaDeHora;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return LayoutBuilder(
      builder: (context, c) {
        final area = c.maxWidth - anchoDeHoras - 8;
        final maxColumnas = (area / anchoMinimoDeColumna).floor().clamp(2, 6);
        final reparto = layoutColumns(slices, maxColumns: maxColumnas);
        final marcas = <int, List<DaySlice>>{};
        for (final s in slices) {
          if (s.isMark) (marcas[s.startMinute] ??= []).add(s);
        }
        final arriba = marcasConEtiquetaArriba(
          marcas.keys,
          [
            for (final b in reparto.placed)
              if (!b.hidden) b.slice.startMinute,
          ],
        );
        return SizedBox(
          key: const Key('cuadrante-eje'),
          height: altoDelEje,
          width: c.maxWidth,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: GestureDetector(
                  key: const Key('eje-fondo'),
                  behavior: HitTestBehavior.opaque,
                  // Para el lector y el teclado, crear es el botón "Nueva
                  // tarea": un toque sin posición crearía a las 00:00.
                  excludeFromSemantics: true,
                  onTapUp: (d) =>
                      onFondo(minuteFromDy(d.localPosition.dy, alturaDeHora)),
                ),
              ),
              for (var h = 0; h < 24; h++) ..._hora(h, tema),
              for (final b in reparto.placed)
                if (!b.hidden) _bloque(context, b, area, reparto.placed),
              for (final m in marcas.entries)
                ..._marca(context, m, tema, arriba.contains(m.key)),
              for (final g in reparto.overflowGroups)
                _masChip(context, g, area),
              if (ahora != null) _lineaAhora(tema),
              if (guia != null) _guia(tema),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _hora(int h, ThemeData tema) => [
    Positioned(
      key: Key('hora-$h'),
      left: 0,
      top: _y(h * 60) - 8,
      width: anchoDeHoras - 6,
      // Con la letra grande se reduce en vez de partirse ("09:0" / "0").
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

  Widget _bloque(
    BuildContext context,
    PlacedBlock b,
    double area,
    List<PlacedBlock> colocados,
  ) {
    final tema = Theme.of(context);
    final s = b.slice;
    final tarea = tareas[s.occurrence.taskId]!;
    final grupo = grupos[tarea.groupId];
    final hecha = s.occurrence.done;
    final base = colorDeGrupo(grupo, brillo: tema.brightness);
    final (color, sobre, secundario, _) = coloresDeBloque(
      base,
      tema.colorScheme,
      hecha: hecha,
    );
    final ancho = area / b.columns;
    // Un bloque corto se alarga hasta 32 dp (el dibujo deja 2 dp de separación) para que se
    // pueda tocar, pero sin pasar por encima del siguiente de su columna: si lo tiene
    // pegado se queda en su hora (nunca invade al siguiente).
    final siguiente = colocados
        .where(
          (o) =>
              !o.hidden && o.column == b.column && o.slice.startMinute >= s.endMinute!,
        )
        .map((o) => o.slice.startMinute)
        .fold<int?>(null, (a, m) => a == null || m < a ? m : a);
    final hastaElSiguiente = siguiente == null
        ? double.infinity
        : _y(siguiente) - _y(s.startMinute);
    final minimo = hastaElSiguiente < _altoMinimoLibre
        ? hastaElSiguiente
        : _altoMinimoLibre;
    final natural = _y(s.endMinute!) - _y(s.startMinute);
    final alto = natural > minimo ? natural : minimo;
    final altoDibujado = alto - _separacion;
    final estilo = tema.textTheme.labelMedium?.copyWith(color: sobre);
    // Líneas que caben (con la letra del sistema ya aplicada): el título puede
    // tomar 2 si hay sitio para la hora debajo.
    final altoDeLinea =
        MediaQuery.textScalerOf(context).scale(estilo?.fontSize ?? 12) *
        (estilo?.height ?? 1.4);
    final lineas = ((altoDibujado - 4) / altoDeLinea).floor();
    // Bloque tan corto que no cabe ni una línea con relleno: el título va solo, sin relleno
    // vertical y con la letra reducida para que quepa (el título completo está en Semantics).
    final diminuto = lineas < 1;
    final lineasDeTitulo = lineas >= 3 ? 2 : 1;
    final conHora = lineas > lineasDeTitulo;
    return Positioned(
      left: anchoDeHoras + b.column * ancho,
      top: _y(s.startMinute),
      width: ancho - 2,
      height: altoDibujado,
      child: Semantics(
        button: true,
        excludeSemantics: true,
        label: etiquetaDeBloque(s, tarea, grupo),
        onTap: () => onAbrir(s),
        child: Material(
          key: Key('bloque-${s.occurrence.taskId}'),
          color: color,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onAbrir(s),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Barra lateral del color del grupo (lámina 8).
                ColoredBox(
                  key: Key('barra-${s.occurrence.taskId}'),
                  color: hecha ? base.withValues(alpha: 0.5) : base,
                  child: const SizedBox(width: anchoDeBarra),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: diminuto ? 0 : 2,
                    ),
                    child: ClipRect(
                      child: diminuto
                          ? _tituloDiminuto(
                              tarea.title,
                              estilo,
                              altoDibujado,
                              hecha,
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tarea.title,
                                  maxLines: lineasDeTitulo,
                                  overflow: TextOverflow.ellipsis,
                                  style: estilo?.copyWith(
                                    fontWeight: FontWeight.w500,
                                    decoration: hecha
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                                if (conHora)
                                  Text(
                                    rangoDeHoras(s),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: estilo?.copyWith(color: secundario),
                                  ),
                              ],
                            ),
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

  /// Título de un bloque de menos de una línea de alto: una sola línea con la letra ajustada
  /// al alto disponible (mínimo 9) y sin escalar, para que no desborde (T042).
  Widget _tituloDiminuto(
    String titulo,
    TextStyle? estilo,
    double alto,
    bool hecha,
  ) {
    const alturaDeLinea = 1.1;
    final base = estilo?.fontSize ?? 12;
    final letra = (alto / alturaDeLinea).clamp(_letraMinimaDeBloque, base);
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        titulo,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        textScaler: TextScaler.noScaling,
        style: estilo?.copyWith(
          fontSize: letra,
          height: alturaDeLinea,
          fontWeight: FontWeight.w500,
          decoration: hecha ? TextDecoration.lineThrough : null,
        ),
      ),
    );
  }

  List<Widget> _marca(
    BuildContext context,
    MapEntry<int, List<DaySlice>> entrada,
    ThemeData tema,
    bool arriba,
  ) {
    final y = _y(entrada.key);
    final color = colorDeGrupo(
      grupos[tareas[entrada.value.first.occurrence.taskId]?.groupId],
      brillo: tema.brightness,
    );
    return [
      // Línea fina con la hora y un punto del color del grupo en el borde del eje
      // (lámina 8).
      Positioned(
        left: anchoDeHoras,
        right: 0,
        top: y - 1,
        height: 2,
        child: IgnorePointer(
          child: ColoredBox(color: color.withValues(alpha: 0.7)),
        ),
      ),
      Positioned(
        left: anchoDeHoras - 4,
        top: y - 4,
        width: 8,
        height: 8,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
      ),
      Positioned(
        left: anchoDeHoras + 4,
        right: 4,
        // Debajo de la línea; por encima si debajo taparía el título de un bloque (V2).
        top: arriba ? null : y + _huecoDeMarca - _margenTactil,
        bottom: arriba
            ? altoDelEje - (y - _huecoDeMarca + _margenTactil)
            : null,
        child: Wrap(
          spacing: 6,
          runSpacing: 2,
          verticalDirection:
              arriba ? VerticalDirection.up : VerticalDirection.down,
          children: [
            for (final s in entrada.value) _chipDeMarca(context, s, tema),
          ],
        ),
      ),
    ];
  }

  Widget _chipDeMarca(BuildContext context, DaySlice s, ThemeData tema) {
    final tarea = tareas[s.occurrence.taskId]!;
    final grupo = grupos[tarea.groupId];
    final hecha = s.occurrence.done;
    final estilo = tema.textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w500,
      color: hecha
          ? tema.colorScheme.onSurfaceVariant
          : tema.colorScheme.onSurface,
      decoration: hecha ? TextDecoration.lineThrough : null,
    );
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: etiquetaDeBloque(s, tarea, grupo),
      onTap: () => onAbrir(s),
      child: ZonaTactil(
        onTap: () => onAbrir(s),
        child: Material(
          key: Key('marca-${s.occurrence.taskId}'),
          color: tema.colorScheme.surface,
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            // "Revisión rápida de código · 11:15" (lámina 8).
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    tarea.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: estilo,
                  ),
                ),
                Text(
                  ' · ${formatClockTime(s.occurrence.startTime!)}',
                  maxLines: 1,
                  style: estilo?.copyWith(decoration: TextDecoration.none),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _masChip(BuildContext context, OverflowGroup g, double area) {
    final tema = Theme.of(context);
    return Positioned(
      right: 2,
      top: _y(g.startMinute) + 2 - _margenTactil,
      child: Semantics(
        button: true,
        excludeSemantics: true,
        label:
            '${g.count} tareas más a partir de las '
            '${horaDeMinuto(g.startMinute)}',
        onTap: () => _abrirMas(context, g),
        child: ZonaTactil(
          onTap: () => _abrirMas(context, g),
          child: Material(
            key: Key('mas-${g.startMinute}'),
            color: tema.colorScheme.inverseSurface,
            shape: const StadiumBorder(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: Text(
                '+${g.count}',
                style: tema.textTheme.labelMedium?.copyWith(
                  color: tema.colorScheme.onInverseSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _abrirMas(BuildContext context, OverflowGroup g) =>
      mostrarTareasOcultas(context, g, tareas, grupos, onAbrir);

  Widget _guia(ThemeData tema) {
    final color = tema.colorScheme.primary;
    return Positioned(
      key: const Key('guia-hora'),
      left: 0,
      right: 0,
      top: _y(guia!) - 1,
      height: 2,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: anchoDeHoras,
                right: 0,
                top: 0,
                height: 2,
                child: ColoredBox(color: color),
              ),
              Positioned(
                left: 0,
                top: -10,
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
                      horaDeMinuto(guia!),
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

  Widget _lineaAhora(ThemeData tema) {
    final color = tema.colorScheme.error;
    return Positioned(
      key: const Key('linea-ahora'),
      left: anchoDeHoras,
      right: 0,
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
}

/// Zona táctil de al menos 48 dp alrededor de una marca o un "+N" pequeño; el
/// dibujo conserva su tamaño y queda centrado. Es un `InkWell`, así que también
/// se alcanza con el tabulador y se abre con Intro (QA del bloque 4, leve 5).
class ZonaTactil extends StatelessWidget {
  const ZonaTactil({super.key, required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(8),
    child: ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: _ladoTactil,
        minHeight: _ladoTactil,
      ),
      child: Center(widthFactor: 1, heightFactor: 1, child: child),
    ),
  );
}

/// Hoja con las tareas que no caben en las columnas (chip "+N" del día y de la
/// semana); tocar una abre su detalle.
void mostrarTareasOcultas(
  BuildContext context,
  OverflowGroup g,
  Map<String, LocalTask> tareas,
  Map<String, LocalTaskGroup> grupos,
  void Function(DaySlice) onAbrir,
) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (hoja) => SafeArea(
      child: ListView(
        key: const Key('hoja-mas'),
        shrinkWrap: true,
        children: [
          for (final s in g.slices)
            ListTile(
              key: Key('mas-item-${s.occurrence.taskId}'),
              leading: SizedBox.square(
                dimension: 24,
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colorDeGrupo(
                        grupos[tareas[s.occurrence.taskId]?.groupId],
                        brillo: Theme.of(hoja).brightness,
                      ),
                    ),
                    child: const SizedBox.square(dimension: 12),
                  ),
                ),
              ),
              title: Text(tareas[s.occurrence.taskId]!.title),
              subtitle: Text(rangoDeHoras(s)),
              onTap: () {
                Navigator.of(hoja).pop();
                onAbrir(s);
              },
            ),
        ],
      ),
    ),
  );
}
