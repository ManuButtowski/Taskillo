import 'package:material_ui/material_ui.dart';

/// Encabezado de sección en versalitas (FR-003, research R8):
/// "HOY · MIÉRCOLES 9 DE DICIEMBRE". Se pasa en minúsculas o como sea; se
/// muestra en mayúsculas y los lectores de pantalla lo leen como encabezado
/// con el texto original (sin deletrear las mayúsculas).
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.text, {super.key, this.trailing});

  final String text;

  /// Algo a la derecha, opcional (un contador, una acción).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final e = Theme.of(context).colorScheme;
    final estilo = Theme.of(context).textTheme.labelMedium!.copyWith(
      color: e.onSurfaceVariant,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.4,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              label: text,
              excludeSemantics: true,
              child: Text(text.toUpperCase(), style: estilo),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
