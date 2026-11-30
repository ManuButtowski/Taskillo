// Lógica pura del cuadrante diario (data-model.md "day_layout.dart", research R4 a R6 y R8).
// No importa Flutter: se prueba sin widgets.
import '../../domain/occurrences/engine.dart';
import '../../domain/occurrences/local_date.dart';

const _minutosPorDia = 1440;

/// Tramo de una ocurrencia dentro de un día concreto, en minutos de reloj (0-1440).
class DaySlice {
  const DaySlice({
    required this.occurrence,
    required this.startMinute,
    required this.endMinute,
    required this.fromPreviousDay,
    required this.intoNextDay,
  });

  final Occurrence occurrence;
  final int startMinute;

  /// `null`: marca (hora sin duración).
  final int? endMinute;
  final bool fromPreviousDay;
  final bool intoNextDay;

  bool get isMark => endMinute == null;
}

/// Tramo de [o] que cae en [day], o `null` si no toca ese día o no tiene hora.
///
/// El eje es de reloj (00:00-24:00): el cambio de hora no lo altera. La duración máxima
/// (1440 min) garantiza que una ocurrencia toca como mucho dos días.
DaySlice? sliceForDay(Occurrence o, LocalDate day) {
  final start = o.startTime;
  if (start == null) return null;
  final dayStart = day.epochDay * _minutosPorDia;
  final dayEnd = dayStart + _minutosPorDia;
  final absStart = o.date.epochDay * _minutosPorDia + start;
  final duration = o.durationMinutes;
  if (duration == null || duration <= 0) {
    if (absStart < dayStart || absStart >= dayEnd) return null;
    return DaySlice(
      occurrence: o,
      startMinute: absStart - dayStart,
      endMinute: null,
      fromPreviousDay: false,
      intoNextDay: false,
    );
  }
  final absEnd = absStart + duration;
  if (absStart >= dayEnd || absEnd <= dayStart) return null;
  return DaySlice(
    occurrence: o,
    startMinute: absStart < dayStart ? 0 : absStart - dayStart,
    endMinute: absEnd > dayEnd ? _minutosPorDia : absEnd - dayStart,
    fromPreviousDay: absStart < dayStart,
    intoNextDay: absEnd > dayEnd,
  );
}

/// Bloque colocado en una columna de su grupo de solapamiento.
class PlacedBlock {
  const PlacedBlock({
    required this.slice,
    required this.column,
    required this.columns,
    required this.hidden,
  });

  final DaySlice slice;
  final int column;

  /// Columnas visibles de su grupo (el ancho del bloque es 1/columns).
  final int columns;

  /// No cabe en las columnas visibles: cuenta en el chip "+N".
  final bool hidden;
}

/// Bloques de un grupo de solapamiento que no caben, para el chip "+N".
class OverflowGroup {
  const OverflowGroup({
    required this.slices,
    required this.startMinute,
    required this.endMinute,
  });

  final List<DaySlice> slices;
  final int startMinute;
  final int endMinute;

  int get count => slices.length;
}

class LayoutResult {
  const LayoutResult({required this.placed, required this.overflowGroups});

  final List<PlacedBlock> placed;
  final List<OverflowGroup> overflowGroups;
}

/// Reparte en columnas los bloques con duración (las marcas no participan, FR-007).
///
/// Los bloques se agrupan en cadenas de solapamiento; dentro de cada grupo cada bloque
/// toma la primera columna libre. Con más de [maxColumns] columnas, los sobrantes quedan
/// `hidden` y se devuelven en [LayoutResult.overflowGroups].
LayoutResult layoutColumns(List<DaySlice> slices, {int maxColumns = 4}) {
  final bloques =
      [
        for (final s in slices)
          if (!s.isMark) s,
      ]..sort((a, b) {
        final c = a.startMinute - b.startMinute;
        if (c != 0) return c;
        final e = b.endMinute! - a.endMinute!; // el más largo primero
        if (e != 0) return e;
        return a.occurrence.taskId.compareTo(b.occurrence.taskId);
      });

  final placed = <PlacedBlock>[];
  final overflow = <OverflowGroup>[];

  void cerrar(List<(DaySlice, int)> grupo, int columnas) {
    if (grupo.isEmpty) return;
    final visibles = columnas > maxColumns ? maxColumns : columnas;
    final ocultos = <DaySlice>[];
    for (final (s, col) in grupo) {
      final oculto = col >= maxColumns;
      placed.add(
        PlacedBlock(slice: s, column: col, columns: visibles, hidden: oculto),
      );
      if (oculto) ocultos.add(s);
    }
    if (ocultos.isNotEmpty) {
      overflow.add(
        OverflowGroup(
          slices: ocultos,
          startMinute: ocultos.map((s) => s.startMinute).reduce(_min),
          endMinute: ocultos.map((s) => s.endMinute!).reduce(_max),
        ),
      );
    }
  }

  var grupo = <(DaySlice, int)>[];
  var finesColumnas = <int>[]; // fin del último bloque de cada columna
  var finGrupo = -1;
  for (final s in bloques) {
    if (grupo.isNotEmpty && s.startMinute >= finGrupo) {
      cerrar(grupo, finesColumnas.length);
      grupo = [];
      finesColumnas = [];
      finGrupo = -1;
    }
    var col = finesColumnas.indexWhere((fin) => fin <= s.startMinute);
    if (col == -1) {
      finesColumnas.add(s.endMinute!);
      col = finesColumnas.length - 1;
    } else {
      finesColumnas[col] = s.endMinute!;
    }
    grupo.add((s, col));
    finGrupo = _max(finGrupo, s.endMinute!);
  }
  cerrar(grupo, finesColumnas.length);
  return LayoutResult(placed: placed, overflowGroups: overflow);
}

int _min(int a, int b) => a < b ? a : b;
int _max(int a, int b) => a > b ? a : b;

/// Bloques de [slices] que se solaparían con uno nuevo de [startMinute] y
/// [durationMinutes] (research R8). Ignora las marcas.
List<DaySlice> overlapsWith(
  List<DaySlice> slices,
  int startMinute,
  int durationMinutes,
) {
  final fin = startMinute + durationMinutes;
  return [
    for (final s in slices)
      if (!s.isMark && s.startMinute < fin && startMinute < s.endMinute!) s,
  ];
}

/// Minuto de reloj de una posición vertical [dy] del eje, redondeado a [snap] min y
/// limitado a 00:00-23:45.
int minuteFromDy(double dy, double hourHeight, {int snap = 15}) {
  if (dy.isNaN) return 0;
  if (dy.isInfinite) return dy > 0 ? _minutosPorDia - snap : 0;
  final minutos = dy / hourHeight * 60;
  final redondeado = (minutos / snap).round() * snap;
  final tope = _minutosPorDia - snap;
  if (redondeado < 0) return 0;
  return redondeado > tope ? tope : redondeado;
}
