import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

/// Avatar con las iniciales de un nombre (FR-003, research R8): las de las dos
/// primeras palabras ("Manuel García" → "MG"; un solo nombre, su primera
/// letra). Decorativo: el nombre ya va escrito al lado.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar(this.name, {super.key, this.size = 40, this.color});

  final String name;
  final double size;

  /// Fondo; nulo, el contenedor primario del tema. El texto se elige por
  /// contraste con [colorSobre].
  final Color? color;

  static String initialsOf(String name) {
    final palabras = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty);
    final letras = palabras
        .take(2)
        .map((p) => p.characters.first.toUpperCase());
    return letras.isEmpty ? '?' : letras.join();
  }

  @override
  Widget build(BuildContext context) {
    final e = Theme.of(context).colorScheme;
    final fondo = color ?? e.primaryContainer;
    final texto = color == null ? e.onPrimaryContainer : colorSobre(fondo);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: fondo, shape: BoxShape.circle),
        child: Text(
          initialsOf(name),
          // El tamaño sigue al del círculo, no a la escala de texto del
          // sistema: el círculo no crece.
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            color: texto,
            fontSize: size * 0.4,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
