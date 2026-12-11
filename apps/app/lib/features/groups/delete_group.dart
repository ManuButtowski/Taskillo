import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';

import '../tasks/pending_deletions.dart';
import '../tasks/tasks_providers.dart';
import 'groups_providers.dart';
import 'groups_repository.dart';

/// Opción del diálogo de borrado de un grupo con tareas.
enum OpcionBorrarGrupo { dejarSinGrupo, borrar, ninguna }

/// Opción preseleccionada al borrar un grupo con tareas (research R7,
/// confirmada): la que no destruye nada y la que ejecuta Intro. Con
/// [OpcionBorrarGrupo.ninguna] el botón de confirmar queda desactivado hasta
/// elegir.
const kOpcionPorDefectoAlBorrarGrupo = OpcionBorrarGrupo.dejarSinGrupo;

/// Pregunta qué hacer con las [n] tareas del grupo. Devuelve `null` si se
/// cancela.
Future<TareasDelGrupo?> pedirDestinoDeTareas(
  BuildContext context, {
  required int n,
  String? nombre,
  OpcionBorrarGrupo porDefecto = kOpcionPorDefectoAlBorrarGrupo,
}) => showDialog<TareasDelGrupo>(
  context: context,
  builder: (_) =>
      _DestinoDeTareas(n: n, nombre: nombre, porDefecto: porDefecto),
);

class _DestinoDeTareas extends StatefulWidget {
  const _DestinoDeTareas({
    required this.n,
    required this.nombre,
    required this.porDefecto,
  });

  final int n;
  final String? nombre;
  final OpcionBorrarGrupo porDefecto;

  @override
  State<_DestinoDeTareas> createState() => _DestinoDeTareasState();
}

class _DestinoDeTareasState extends State<_DestinoDeTareas> {
  late OpcionBorrarGrupo _opcion = widget.porDefecto;

  TareasDelGrupo? get _destino => switch (_opcion) {
    OpcionBorrarGrupo.dejarSinGrupo => TareasDelGrupo.dejarSinGrupo,
    OpcionBorrarGrupo.borrar => TareasDelGrupo.borrar,
    OpcionBorrarGrupo.ninguna => null,
  };

  @override
  Widget build(BuildContext context) {
    final titulo = widget.n == 1
        ? '¿Qué hacemos con su tarea?'
        : '¿Qué hacemos con sus ${widget.n} tareas?';
    return AlertDialog(
      title: Text(titulo),
      scrollable: true,
      content: RadioGroup<OpcionBorrarGrupo>(
        groupValue: _opcion,
        onChanged: (v) => setState(() => _opcion = v ?? _opcion),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.nombre != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Vas a borrar el grupo «${widget.nombre}».',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            const RadioListTile<OpcionBorrarGrupo>(
              key: Key('borrar-grupo-dejar'),
              contentPadding: EdgeInsets.zero,
              value: OpcionBorrarGrupo.dejarSinGrupo,
              title: Text('Dejarlas sin grupo'),
            ),
            const RadioListTile<OpcionBorrarGrupo>(
              key: Key('borrar-grupo-borrar'),
              contentPadding: EdgeInsets.zero,
              value: OpcionBorrarGrupo.borrar,
              title: Text('Borrarlas también'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        // Lámina 11: botón rojo, porque borra.
        FilledButton(
          key: const Key('borrar-grupo-confirmar'),
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: _destino == null
              ? null
              : () => Navigator.of(context).pop(_destino),
          child: const Text('Borrar grupo'),
        ),
      ],
    );
  }
}

/// Borra un grupo con "Deshacer" (research R7): sin tareas, directamente; con
/// tareas, antes pregunta qué hacer con ellas. Oculta lo borrado, avisa con un
/// `SnackBar` de 6 s y deja la escritura a [PendingDeletions]. Devuelve `true`
/// si el borrado quedó programado (`false` si se canceló).
///
/// Lee todo lo que necesita del [ref] y del [context] antes de esperar, y el
/// aviso usa el `ScaffoldMessenger` de la aplicación: quien llama puede cerrar
/// su pantalla justo después.
Future<bool> borrarGrupoConDeshacer(
  BuildContext context,
  WidgetRef ref,
  LocalTaskGroup grupo,
) async {
  final mensajes = ScaffoldMessenger.of(context);
  final pendientes = ref.read(pendingDeletionsProvider.notifier);
  final tareasRepo = ref.read(tasksRepositoryProvider);
  final gruposRepo = ref.read(groupsRepositoryProvider);

  final ids = await tareasRepo.idsOfGroup(grupo.id);
  var destino = TareasDelGrupo.dejarSinGrupo;
  if (ids.isNotEmpty) {
    if (!context.mounted) return false;
    final elegido = await pedirDestinoDeTareas(
      context,
      n: ids.length,
      nombre: grupo.name,
    );
    if (elegido == null) return false;
    destino = elegido;
  }
  final borrarTareas = destino == TareasDelGrupo.borrar;

  final token = await pendientes.programar(
    grupos: {grupo.id},
    tareas: borrarTareas ? ids.toSet() : const {},
    escribir: () => gruposRepo.delete(grupo.id, tasks: destino),
  );
  final n = ids.length;
  final texto = switch ((n, borrarTareas)) {
    (0, _) => 'Grupo «${grupo.name}» borrado.',
    (_, true) =>
      n == 1
          ? 'Grupo «${grupo.name}» y su tarea borrados.'
          : 'Grupo «${grupo.name}» y sus $n tareas borrados.',
    (_, false) =>
      n == 1
          ? 'Grupo «${grupo.name}» borrado; su tarea queda sin grupo.'
          : 'Grupo «${grupo.name}» borrado; sus $n tareas quedan sin grupo.',
  };
  avisarBorradoConDeshacer(mensajes, pendientes, token, texto);
  return true;
}
