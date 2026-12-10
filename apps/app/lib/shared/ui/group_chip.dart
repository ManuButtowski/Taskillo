import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/local/database.dart';
import '../../features/groups/catalogo.dart';

/// Etiqueta de grupo de las filas y del detalle (FR-003, research R8): icono y
/// nombre sobre el color del grupo al 14 %. El texto y el icono son el color
/// del grupo oscurecido (o aclarado, en el tema oscuro) lo justo para llegar a
/// 4,5:1 sobre ese fondo. Sin grupo o sin color, el neutro [colorSinGrupo];
/// sin icono, solo el nombre.
class GroupChip extends StatelessWidget {
  const GroupChip({
    super.key,
    required this.name,
    required this.color,
    this.icon,
  });

  /// Etiqueta de [group]; nulo (tarea sin grupo o grupo que no existe en
  /// local) es el neutro con el texto "Sin grupo" y sin icono.
  factory GroupChip.ofGroup(
    LocalTaskGroup? group, {
    Key? key,
    required Brightness brightness,
  }) => GroupChip(
    key: key,
    name: group?.name ?? 'Sin grupo',
    color: colorDeGrupo(group, brillo: brightness),
    icon: group == null ? null : iconoDeGrupo(group.icon),
  );

  final String name;
  final Color color;
  final IconData? icon;

  static const double backgroundOpacity = 0.14;

  /// Fondo y primer plano para [color] sobre [scheme] (público para los tests
  /// de contraste).
  static (Color fondo, Color texto) colors(Color color, ColorScheme scheme) {
    final fondo = Color.alphaBlend(
      color.withValues(alpha: backgroundOpacity),
      scheme.surface,
    );
    var texto = color;
    for (var t = 0.1; contrasteWcag(texto, fondo) < 4.5 && t <= 1; t += 0.1) {
      texto = Color.lerp(color, scheme.onSurface, t)!;
    }
    return (fondo, texto);
  }

  @override
  Widget build(BuildContext context) {
    final (fondo, texto) = colors(color, Theme.of(context).colorScheme);
    final estilo = Theme.of(context).textTheme.labelMedium!
        .copyWith(color: texto, fontWeight: FontWeight.w500);
    return Semantics(
      label: 'Grupo $name',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon case final i?) ...[
                Icon(i, size: 14, color: texto, fill: 1),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  name,
                  style: estilo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
