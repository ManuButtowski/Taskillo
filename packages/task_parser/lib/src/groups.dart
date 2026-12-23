import 'models.dart';
import 'text.dart';

/// Un grupo existente nombrado en el texto (G5).
class GroupMatch {
  const GroupMatch(this.id, this.span, {required this.explicit});

  final String id;

  /// Con su «en», «en el», «grupo» o «#».
  final Span span;

  /// «grupo X» o «#X»: el nombre no puede ser otra cosa («grupo mañana»).
  final bool explicit;
}

final RegExp _marca = RegExp(
  r'(?<![a-z0-9])(?:((?:en\s+(?:el\s+)?)?grupo\s+)|en\s+(el\s+|la\s+)?)',
);
final RegExp _almohadilla = RegExp(r'(?<![\p{L}\p{N}_#])#', unicode: true);
final RegExp _letraONumero = RegExp(r'[\p{L}\p{N}_]', unicode: true);
final RegExp _espacios = RegExp(r'\s+');

class _Grupo {
  _Grupo(this.id, String nombre)
    : nombre = composeAccents(nombre).trim().replaceAll(_espacios, ' ');

  final String id;
  final String nombre;
  late final String norm = normalizeText(nombre);
}

/// Los grupos nombrados en el texto, por orden de aparición. [text] ya lleva
/// las tildes compuestas y [norm] es su forma normalizada.
List<GroupMatch> findGroups(
  String text,
  String norm,
  List<ParserGroup> groups,
) {
  final grupos = [for (final g in groups) _Grupo(g.id, g.name)]
      .where((g) => g.norm.isNotEmpty)
      .toList();
  if (grupos.isEmpty) return const [];
  final out = <GroupMatch>[];

  /// El mejor grupo cuyo nombre está en [pos]: el más largo; a igual nombre,
  /// el escrito igual y, si no, el primero de la lista.
  (_Grupo, int)? en(int pos) {
    _Grupo? mejor;
    var igual = false;
    for (final g in grupos) {
      if (!norm.startsWith(g.norm, pos)) continue;
      final fin = pos + g.norm.length;
      if (fin < text.length &&
          _letraONumero.hasMatch(g.norm[g.norm.length - 1]) &&
          _letraONumero.matchAsPrefix(text, fin) != null) {
        continue;
      }
      final escrito = text.startsWith(g.nombre, pos);
      if (mejor == null ||
          g.norm.length > mejor.norm.length ||
          (g.norm.length == mejor.norm.length && escrito && !igual)) {
        mejor = g;
        igual = escrito;
      }
    }
    return mejor == null ? null : (mejor, pos + mejor.norm.length);
  }

  void add(int start, List<int> posiciones, {required bool explicit}) {
    (_Grupo, int)? mejor;
    for (final pos in posiciones) {
      final g = en(pos);
      if (g == null) continue;
      if (mejor == null || g.$1.norm.length > mejor.$1.norm.length) mejor = g;
    }
    if (mejor != null) {
      out.add(
        GroupMatch(mejor.$1.id, Span(start, mejor.$2), explicit: explicit),
      );
    }
  }

  for (final m in _marca.allMatches(norm)) {
    final articulo = m.group(2);
    add(m.start, [
      m.end,
      // «en la oficina» con un grupo que se llama «La oficina».
      if (articulo != null) m.end - articulo.length,
    ], explicit: m.group(1) != null);
  }
  for (final m in _almohadilla.allMatches(norm)) {
    add(m.start, [m.end], explicit: true);
  }
  return out..sort((a, b) => a.span.start.compareTo(b.span.start));
}
