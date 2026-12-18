import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/shared/ui/app_icons.dart';

import 'rule_text.dart';

/// Aviso de "Esta y las siguientes" cuando se mueven completados publicados,
/// con intención de publicar o con foto (spec 009, T033; contracts/api.md §6,
/// "partir con publicaciones").
const kSplitSocialWarning =
    'Lo que hayas publicado de los días que cambian se retirará del timeline, '
    'con sus me gusta, comentarios y foto. Tu comentario se conserva y podrás '
    'volver a publicarlo desde el historial.';

/// Alcance de una edición sobre una tarea que se repite (research R6). No
/// existe "todas": reescribiría ocurrencias pasadas (US3-5).
enum EditScope { soloEsta, estaYSiguientes }

/// Lo que el formulario necesita para editar una ocurrencia de una
/// recurrente: la tarea, la ocurrencia y el alcance elegido.
class TaskEditRequest {
  const TaskEditRequest({
    required this.tarea,
    required this.ocurrencia,
    required this.alcance,
  });

  final LocalTask tarea;
  final Occurrence ocurrencia;
  final EditScope alcance;
}

/// "«Rutina de fuerza» se repite lunes, miércoles y viernes." (lámina 11): la regla
/// en palabras, para que se sepa qué son "las siguientes".
String textoDeRepeticion(LocalTask t) {
  final regla = describeRule(t);
  if (regla.isEmpty) return '«${t.title}» se repite.';
  final enFrase = regla == 'Fines de semana'
      ? 'los fines de semana'
      : '${regla[0].toLowerCase()}${regla.substring(1)}';
  return '«${t.title}» se repite $enFrase.';
}

/// Pregunta qué se edita de una ocurrencia (lámina 11): dos tarjetas, "Solo esta"
/// y "Esta y las siguientes", con su explicación y, si se da [tarea], su regla en
/// palabras. "Esta y las siguientes" solo se ofrece si [permiteSiguientes] (la
/// ocurrencia es de hoy o posterior); si no, se explica por qué con
/// [sinSiguientes] (por defecto, que ya pasó). Con [avisoSiguientes], elegir
/// "Esta y las siguientes" enseña antes ese aviso con "Continuar" (T033); "Solo
/// esta" nunca lo enseña. Devuelve `null` si se cancela.
Future<EditScope?> showEditScopeDialog(
  BuildContext context, {
  required bool permiteSiguientes,
  String titulo = '¿Qué quieres editar?',
  String? sinSiguientes,
  LocalTask? tarea,
  String? avisoSiguientes,
}) => showDialog<EditScope>(
  context: context,
  builder: (context) => _EditScopeDialog(
    permiteSiguientes: permiteSiguientes,
    titulo: titulo,
    sinSiguientes: sinSiguientes,
    tarea: tarea,
    avisoSiguientes: avisoSiguientes,
  ),
);

class _EditScopeDialog extends StatefulWidget {
  const _EditScopeDialog({
    required this.permiteSiguientes,
    required this.titulo,
    required this.sinSiguientes,
    required this.tarea,
    required this.avisoSiguientes,
  });

  final bool permiteSiguientes;
  final String titulo;
  final String? sinSiguientes;
  final LocalTask? tarea;
  final String? avisoSiguientes;

  @override
  State<_EditScopeDialog> createState() => _EditScopeDialogState();
}

class _EditScopeDialogState extends State<_EditScopeDialog> {
  /// Enseñando el aviso de "Esta y las siguientes".
  bool _avisando = false;

  void _siguientes() {
    if (widget.avisoSiguientes != null && !_avisando) {
      setState(() => _avisando = true);
      return;
    }
    Navigator.of(context).pop(EditScope.estaYSiguientes);
  }

  @override
  Widget build(BuildContext context) {
    final tarea = widget.tarea;
    final permiteSiguientes = widget.permiteSiguientes;
    final sinSiguientes = widget.sinSiguientes;
    final tema = Theme.of(context);
    final suave = tema.textTheme.bodyMedium?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );
    if (_avisando) {
      return AlertDialog(
        title: const Text('Esta y las siguientes'),
        scrollable: true,
        content: Text(
          widget.avisoSiguientes!,
          key: const Key('alcance-aviso-publicaciones'),
        ),
        actions: [
          TextButton(
            key: const Key('alcance-cancelar'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('alcance-continuar'),
            onPressed: _siguientes,
            child: const Text('Continuar'),
          ),
        ],
      );
    }
    return AlertDialog(
      title: Text(widget.titulo),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (tarea != null && tarea.recurrenceType != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                textoDeRepeticion(tarea),
                key: const Key('alcance-regla'),
                style: suave,
              ),
            ),
          _Opcion(
            key: const Key('alcance-solo-esta'),
            titulo: 'Solo esta',
            detalle:
                'Cambia la fecha, la hora o la duración de esta ocurrencia.',
            onTap: () => Navigator.of(context).pop(EditScope.soloEsta),
          ),
          const SizedBox(height: 12),
          if (permiteSiguientes)
            _Opcion(
              key: const Key('alcance-siguientes'),
              titulo: 'Esta y las siguientes',
              detalle: 'Cambia la tarea desde esta ocurrencia en adelante.',
              onTap: _siguientes,
            )
          else
            Text(
              sinSiguientes ??
                  'Esta ocurrencia ya pasó: solo se puede cambiar ella. '
                      'Las siguientes se editan desde una de hoy o posterior.',
              key: const Key('alcance-pasada'),
              style: suave,
            ),
        ],
      ),
      actions: [
        TextButton(
          key: const Key('alcance-cancelar'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
      ],
    );
  }
}

/// Pide el alcance de editar [ocurrencia] y devuelve la petición para el
/// formulario, o `null` si se cancela. [hoy] decide si se ofrece "esta y las
/// siguientes" (research R6: la fecha original ≥ hoy).
Future<TaskEditRequest?> pedirAlcanceDeEdicion(
  BuildContext context, {
  required LocalTask tarea,
  required Occurrence ocurrencia,
  required LocalDate hoy,
  String? avisoSiguientes,
}) async {
  final alcance = await showEditScopeDialog(
    context,
    permiteSiguientes: ocurrencia.occurrenceDate.compareTo(hoy) >= 0,
    tarea: tarea,
    avisoSiguientes: avisoSiguientes,
  );
  if (alcance == null) return null;
  return TaskEditRequest(
    tarea: tarea,
    ocurrencia: ocurrencia,
    alcance: alcance,
  );
}

/// Tarjeta de una opción del diálogo de alcance (lámina 11): título, explicación y
/// flecha, con borde y zona táctil de toda la tarjeta.
class _Opcion extends StatelessWidget {
  const _Opcion({
    super.key,
    required this.titulo,
    required this.detalle,
    required this.onTap,
  });

  final String titulo;
  final String detalle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final e = tema.colorScheme;
    final forma = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: e.outlineVariant),
    );
    return Material(
      shape: forma,
      color: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        customBorder: forma,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        style: tema.textTheme.titleSmall?.copyWith(
                          color: e.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        detalle,
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: e.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(AppIcons.next, color: e.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
