// Hoja del completado (spec 009, T018; research R9; FR-003, FR-004): desde el historial y desde la
// ficha. Publicar (solo si `canOfferPublish`) y Retirar con confirmación, cambiar el comentario,
// poner, cambiar o quitar la foto (con confirmación al quitar) y "Ver publicación". Todo por las
// rutas directas, con red: sin red, las acciones se desactivan con "Necesitas conexión para esto."
// y nada cambia. Los errores se enseñan con los textos de contracts/api.md §6.
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/social/comment_text.dart';
import 'package:taskillo/domain/social/publish_rule.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/app_notice.dart';

import 'completion_done_section.dart';
import 'completion_marks.dart';
import 'completion_providers.dart';
import 'completion_social_repository.dart';
import 'history.dart';
import 'photo_compressor.dart';
import 'photo_source.dart';

/// Confirmación al retirar (§6).
const textoConfirmarRetirar =
    'Se retirará del timeline y se borrarán sus me gusta, comentarios y la foto.';

/// Confirmación al quitar la foto.
const textoConfirmarQuitarFoto =
    'Se quitará la foto del completado y, si está publicado, también del '
    'timeline.';

/// Texto de una tarea que ya no existe.
const textoTareaBorrada = 'Tarea borrada';

/// ¿Hay red? Se pregunta al abrir la hoja y tras cada fallo de red.
final completionSheetOnlineProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.read(hayRedProvider)(),
);

/// Abre la hoja del completado [completionId].
Future<void> showCompletionSheet(BuildContext context, String completionId) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => CompletionSheet(completionId: completionId),
    );

class CompletionSheet extends ConsumerStatefulWidget {
  const CompletionSheet({super.key, required this.completionId});

  final String completionId;

  @override
  ConsumerState<CompletionSheet> createState() => _CompletionSheetState();
}

class _CompletionSheetState extends ConsumerState<CompletionSheet> {
  var _ocupado = false;
  String? _error;

  CompletionSocialRepository get _repo =>
      ref.read(completionSocialRepositoryProvider);

  /// Ejecuta [accion]; un fallo se enseña con su texto de §6.
  Future<void> _hacer(Future<void> Function() accion) async {
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      await accion();
    } on CompletionSocialException catch (e) {
      if (mounted) setState(() => _error = e.message);
      if (e.code == 'network' || e.code == 'unreachable') {
        ref.invalidate(completionSheetOnlineProvider);
      }
    } on PhotoCompressionException {
      if (mounted) setState(() => _error = textoImagenNoAdmitida);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<bool> _confirmar(String titulo, String texto, String accion) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          key: const Key('hoja-confirmar'),
          title: Text(titulo),
          content: Text(texto),
          actions: [
            TextButton(
              key: const Key('hoja-confirmar-cancelar'),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancelar'),
            ),
            TextButton(
              key: const Key('hoja-confirmar-aceptar'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(accion),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _retirar(String id) async {
    if (!await _confirmar(
      '¿Retirar la publicación?',
      textoConfirmarRetirar,
      'Retirar',
    )) {
      return;
    }
    await _hacer(() => _repo.unpublish(id));
  }

  Future<void> _quitarFoto(String id) async {
    if (!await _confirmar(
      '¿Quitar la foto?',
      textoConfirmarQuitarFoto,
      'Quitar',
    )) {
      return;
    }
    await _hacer(() => _repo.removePhoto(id));
  }

  Future<void> _ponerFoto(String id, PhotoOrigin origen) async {
    final original = await ref.read(photoPickerProvider).pick(origen);
    if (original == null || !mounted) return;
    final comprimir = ref.read(photoCompressorProvider);
    await _hacer(() async {
      final Uint8List webp = await comprimir(original);
      await _repo.uploadPhoto(id, webp);
    });
  }

  Future<void> _cambiarComentario(LocalTaskCompletion c) async {
    final nuevo = await showDialog<String?>(
      context: context,
      builder: (_) => _DialogoComentario(inicial: c.comment ?? ''),
    );
    if (nuevo == null) return;
    await _hacer(() => _repo.setComment(c.id, nuevo));
  }

  @override
  Widget build(BuildContext context) {
    final entrada = ref.watch(historyEntryProvider(widget.completionId));
    final e = entrada.value;
    final tema = Theme.of(context);
    if (e == null) {
      return const SizedBox(
        height: 160,
        child: Center(child: Text('Este completado ya no existe.')),
      );
    }
    final c = e.completion;
    final t = e.task;
    final conRed = ref.watch(completionSheetOnlineProvider).value ?? true;
    final flags = ref.watch(socialFlagsProvider);
    final camara = ref.watch(photoCameraAvailableProvider);
    final grupos = ref.watch(visibleGroupsProvider).value ?? const [];
    LocalTaskGroup? grupo;
    for (final g in grupos) {
      if (g.id == t?.groupId) grupo = g;
    }
    final ofrecer = canOfferPublish(
      PublishFacts(
        taskAlive: t != null,
        group: t?.groupId == null
            ? null
            : PublishGroup(
                alive: grupo != null,
                visible: grupo?.isVisibleToFriends ?? false,
              ),
      ),
    );
    final estado = publishStateOf(c);
    final activo = conRed && !_ocupado && t != null;
    final postId = c.postId;

    final acciones = <Widget>[
      if (estado == PublishState.none && ofrecer)
        _Accion(
          key: const Key('hoja-publicar'),
          icono: AppIcons.published,
          texto: 'Publicar en el timeline',
          onTap: activo ? () => _hacer(() => _repo.publish(c.id)) : null,
        ),
      if (estado == PublishState.published && postId != null)
        _Accion(
          key: const Key('hoja-ver-publicacion'),
          icono: AppIcons.timeline,
          texto: 'Ver publicación',
          onTap: () {
            Navigator.of(context).pop();
            context.push('/social/publicaciones/$postId');
          },
        ),
      if (estado == PublishState.published)
        _Accion(
          key: const Key('hoja-retirar'),
          icono: AppIcons.hidden,
          texto: 'Retirar del timeline',
          peligro: true,
          onTap: activo ? () => _retirar(c.id) : null,
        ),
      _Accion(
        key: const Key('hoja-comentario'),
        icono: AppIcons.comment,
        texto: c.comment == null ? 'Añadir comentario' : 'Cambiar comentario',
        onTap: activo ? () => _cambiarComentario(c) : null,
      ),
      if (flags.photosEnabled) ...[
        _Accion(
          key: const Key('hoja-foto'),
          icono: AppIcons.photo,
          texto: e.hasPhoto ? 'Cambiar foto' : 'Poner foto',
          onTap: activo ? () => _ponerFoto(c.id, PhotoOrigin.gallery) : null,
        ),
        if (camara)
          _Accion(
            key: const Key('hoja-camara'),
            icono: AppIcons.camera,
            texto: 'Hacer foto',
            onTap: activo ? () => _ponerFoto(c.id, PhotoOrigin.camera) : null,
          ),
        if (c.hasPhoto)
          _Accion(
            key: const Key('hoja-quitar-foto'),
            icono: AppIcons.delete,
            texto: 'Quitar foto',
            peligro: true,
            onTap: activo ? () => _quitarFoto(c.id) : null,
          ),
      ],
    ];

    return SafeArea(
      child: SingleChildScrollView(
        key: const Key('hoja-completado'),
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                t?.title ?? textoTareaBorrada,
                style: tema.textTheme.titleLarge,
              ),
            ),
            CompletionDoneSection(completion: c),
            if (t == null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'La tarea se borró: este completado ya no se puede cambiar.',
                  style: tema.textTheme.bodyMedium!.copyWith(
                    color: tema.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else ...[
              if (!conRed) ...[
                const SizedBox(height: 8),
                AppNotice(
                  key: const Key('hoja-sin-red'),
                  kind: NoticeKind.warning,
                  message: textoNecesitasConexion,
                  actionLabel: 'Reintentar',
                  onAction: () => ref.invalidate(completionSheetOnlineProvider),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 8),
                AppNotice(
                  key: const Key('hoja-error'),
                  kind: NoticeKind.error,
                  message: _error!,
                ),
              ],
              const SizedBox(height: 8),
              if (_ocupado) const LinearProgressIndicator(),
              ...acciones,
            ],
          ],
        ),
      ),
    );
  }
}

class _Accion extends StatelessWidget {
  const _Accion({
    super.key,
    required this.icono,
    required this.texto,
    required this.onTap,
    this.peligro = false,
  });

  final IconData icono;
  final String texto;
  final VoidCallback? onTap;
  final bool peligro;

  @override
  Widget build(BuildContext context) {
    final color = peligro && onTap != null
        ? Theme.of(context).colorScheme.error
        : null;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      enabled: onTap != null,
      leading: Icon(icono, color: color),
      title: Text(texto, style: TextStyle(color: color)),
      onTap: onTap,
    );
  }
}

class _DialogoComentario extends StatefulWidget {
  const _DialogoComentario({required this.inicial});

  final String inicial;

  @override
  State<_DialogoComentario> createState() => _DialogoComentarioState();
}

class _DialogoComentarioState extends State<_DialogoComentario> {
  late final _texto = TextEditingController(text: widget.inicial);

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('hoja-dialogo-comentario'),
    title: const Text('Comentario'),
    content: TextField(
      key: const Key('hoja-campo-comentario'),
      controller: _texto,
      autofocus: true,
      maxLength: kCompletionCommentMax,
      minLines: 1,
      maxLines: 5,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(border: OutlineInputBorder()),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancelar'),
      ),
      TextButton(
        key: const Key('hoja-guardar-comentario'),
        onPressed: () => Navigator.of(context).pop(_texto.text),
        child: const Text('Guardar'),
      ),
    ],
  );
}
