import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/top_bar.dart';
import 'package:taskillo/sync/sync_indicator.dart';
import 'package:taskillo/sync/offline_notice.dart';

/// Pestaña Social (FR-016, lámina 9): solo un aviso de que llegará más
/// adelante. Sin datos, sin red y sin ajustes (excepción al principio VI
/// decidida por Manuel: la pestaña se ve desde el principio).
class SocialScreen extends StatelessWidget {
  const SocialScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final texto = Theme.of(context).textTheme;
    final e = Theme.of(context).colorScheme;
    final t = context.tokens;
    return Scaffold(
      key: const Key('pantalla-social'),
      appBar: const TopBar(title: 'Social', sync: SyncIndicator()),
      body: OfflineNoticeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ExcludeSemantics(child: _Ilustracion()),
                  const SizedBox(height: 24),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: t.infoSoft,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      child: Text(
                        'Próximamente',
                        style: texto.labelMedium!.copyWith(
                          color: t.onInfoSoft,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    header: true,
                    child: Text(
                      'Social llegará pronto',
                      style: texto.headlineSmall!.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Podrás añadir amigos, ver lo que completan y animaros '
                    'entre vosotros. Tú decidirás qué grupos ven.',
                    style: texto.bodyMedium!.copyWith(
                      color: e.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Círculo con el icono de grupo y tres insignias alrededor (logro, tarea
/// hecha y mensaje), como en la lámina 9. Decorativa.
class _Ilustracion extends StatelessWidget {
  const _Ilustracion();

  @override
  Widget build(BuildContext context) {
    final e = Theme.of(context).colorScheme;
    final t = context.tokens;
    return SizedBox(
      width: 168,
      height: 136,
      child: Stack(
        alignment: Alignment.center,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: e.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(
              dimension: 104,
              child: Icon(
                AppIcons.navSocial,
                fill: 1,
                size: 48,
                color: e.onPrimaryContainer,
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            child: _Insignia(
              icono: AppIcons.trophy,
              fondo: t.warningSoft,
              color: t.warning,
            ),
          ),
          Positioned(
            right: 0,
            top: 20,
            child: _Insignia(
              icono: AppIcons.success,
              fondo: t.successSoft,
              color: t.success,
            ),
          ),
          Positioned(
            right: 16,
            bottom: 0,
            child: _Insignia(
              icono: AppIcons.chat,
              fondo: e.tertiaryContainer,
              color: e.onTertiaryContainer,
            ),
          ),
        ],
      ),
    );
  }
}

class _Insignia extends StatelessWidget {
  const _Insignia({
    required this.icono,
    required this.fondo,
    required this.color,
  });

  final IconData icono;
  final Color fondo;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: fondo,
      borderRadius: BorderRadius.circular(10),
    ),
    child: SizedBox.square(
      dimension: 36,
      child: Icon(icono, fill: 1, size: 20, color: color),
    ),
  );
}
