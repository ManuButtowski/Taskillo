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

/// Alto mínimo de un bloque para poder tocarlo.
const _altoMinimo = 22.0;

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
                  onTapUp: (d) =>
                      onFondo(minuteFromDy(d.localPosition.dy, alturaDeHora)),
                ),
              ),
              for (var h = 0; h < 24; h++) ..._hora(h, tema),
              for (final b in reparto.placed)
                if (!b.hidden) _bloque(context, b, area),
              for (final m in marcas.entries) ..._marca(context, m, tema),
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
      child: ExcludeSemantics(
        child: Text(
          horaDeMinuto(h * 60),
          textAlign: TextAlign.right,
          style: tema.textTheme.labelSmall?.copyWith(
            color: tema.colorScheme.onSurfaceVariant,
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

  Widget _bloque(BuildContext context, PlacedBlock b, double area) {
    final tema = Theme.of(context);
    final s = b.slice;
    final tarea = tareas[s.occurrence.taskId]!;
    final grupo = grupos[tarea.groupId];
    final color = colorDeGrupo(grupo);
    final sobre = colorSobre(color);
    final ancho = area / b.columns;
    final alto = (_y(s.endMinute!) - _y(s.startMinute)).clamp(
      _altoMinimo,
      double.infinity,
    );
    final hecha = s.occurrence.done;
    final estilo = tema.textTheme.labelMedium?.copyWith(color: sobre);
    final conGrupo =
        grupo != null && alto >= 56 && ancho >= anchoMinimoDeColumna;
    return Positioned(
      left: anchoDeHoras + b.column * ancho,
      top: _y(s.startMinute),
      width: ancho - 2,
      height: alto - 1,
      child: Semantics(
        button: true,
        excludeSemantics: true,
        label: etiquetaDeBloque(s, tarea, grupo),
        onTap: () => onAbrir(s),
        child: Opacity(
          opacity: hecha ? 0.6 : 1,
          child: Material(
            key: Key('bloque-${s.occurrence.taskId}'),
            color: color,
            borderRadius: BorderRadius.circular(6),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onAbrir(s),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: ClipRect(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tarea.title,
                        maxLines: alto >= 44 ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: estilo?.copyWith(
                          fontWeight: FontWeight.w600,
                          decoration: hecha ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      if (alto >= 40)
                        Text(
                          rangoDeHoras(s),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: estilo,
                        ),
                      if (conGrupo)
                        Text(
                          grupo.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: estilo,
                        ),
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

  List<Widget> _marca(
    BuildContext context,
    MapEntry<int, List<DaySlice>> entrada,
    ThemeData tema,
  ) {
    final y = _y(entrada.key);
    final color = colorDeGrupo(
      grupos[tareas[entrada.value.first.occurrence.taskId]?.groupId],
    );
    return [
      Positioned(
        left: anchoDeHoras,
        right: 0,
        top: y - 1,
        height: 2,
        child: IgnorePointer(child: ColoredBox(color: color)),
      ),
      Positioned(
        left: anchoDeHoras + 4,
        right: 4,
        top: y + 2,
        child: Wrap(
          spacing: 6,
          runSpacing: 2,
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
    final color = colorDeGrupo(grupo);
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: etiquetaDeBloque(s, tarea, grupo),
      onTap: () => onAbrir(s),
      child: Material(
        key: Key('marca-${s.occurrence.taskId}'),
        color: tema.colorScheme.surfaceContainerHighest,
        shape: StadiumBorder(side: BorderSide(color: color, width: 2)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => onAbrir(s),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Text(
              tarea.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: tema.textTheme.labelMedium,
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
      top: _y(g.startMinute) + 2,
      child: Semantics(
        button: true,
        excludeSemantics: true,
        label:
            '${g.count} tareas más a partir de las '
            '${horaDeMinuto(g.startMinute)}',
        onTap: () => _abrirMas(context, g),
        child: Material(
          key: Key('mas-${g.startMinute}'),
          color: tema.colorScheme.inverseSurface,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _abrirMas(context, g),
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

  /// Hoja con las tareas que no caben en las columnas; tocar una abre sus acciones.
  void _abrirMas(BuildContext context, OverflowGroup g) {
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
                leading: Icon(
                  Icons.circle,
                  color: colorDeGrupo(
                    grupos[tareas[s.occurrence.taskId]?.groupId],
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
                  child: Text(
                    horaDeMinuto(guia!),
                    style: tema.textTheme.labelSmall?.copyWith(
                      color: tema.colorScheme.onPrimary,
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
