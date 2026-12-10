import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import 'app_icons.dart';

/// Tipo de aviso: rojo, ámbar, verde y azul de las láminas 1, 2, 5 y 10.
enum NoticeKind { error, warning, success, info }

/// Aviso en línea (FR-003, research R8): icono, título opcional en negrita,
/// mensaje y acción opcional, sobre el fondo suave de su tipo. Se anuncia a
/// los lectores de pantalla.
class AppNotice extends StatelessWidget {
  const AppNotice({
    super.key,
    required this.kind,
    required this.message,
    this.title,
    this.icon,
    this.actionLabel,
    this.onAction,
  });

  final NoticeKind kind;
  final String message;
  final String? title;

  /// Icono propio; nulo, el del tipo.
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final e = Theme.of(context).colorScheme;
    final (fondo, texto, colorIcono, iconoTipo) = switch (kind) {
      NoticeKind.error => (t.errorSoft, t.onErrorSoft, e.error, AppIcons.error),
      NoticeKind.warning => (
        t.warningSoft,
        t.onWarningSoft,
        t.warning,
        AppIcons.warning,
      ),
      NoticeKind.success => (
        t.successSoft,
        t.onSuccessSoft,
        t.success,
        AppIcons.success,
      ),
      NoticeKind.info => (t.infoSoft, t.onInfoSoft, t.info, AppIcons.info),
    };
    final cuerpo = Theme.of(context).textTheme.bodyMedium!
        .copyWith(color: texto);
    return Semantics(
      liveRegion: true,
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon ?? iconoTipo, size: 20, color: colorIcono),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title case final ti?)
                      Text(
                        ti,
                        style: cuerpo.copyWith(fontWeight: FontWeight.w700),
                      ),
                    Text(message, style: cuerpo),
                    if (actionLabel case final a? when onAction != null)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton(
                          onPressed: onAction,
                          style: TextButton.styleFrom(
                            foregroundColor: texto,
                            padding: EdgeInsets.zero,
                            alignment: AlignmentDirectional.centerStart,
                          ),
                          child: Text(a),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
