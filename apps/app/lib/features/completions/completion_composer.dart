// Completar desde la ficha con comentario, foto y "Publicar en el timeline" (spec 009, T017;
// research R9; FR-001, FR-002, FR-022). Sin tocar nada, "Completar" es el de siempre: sin
// comentario, sin foto y sin publicar. La casilla solo aparece si se puede ofrecer
// (`canOfferPublish`) y viene desmarcada; al marcarla se explica qué verán los amigos.
import 'package:flutter/foundation.dart' show Uint8List, debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/domain/social/comment_text.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/app_notice.dart';

import 'completion_marks.dart';
import 'photo_compressor.dart';
import 'photo_source.dart';

/// Lo que se completa desde la ficha.
typedef CompletionExtras = ({String? comment, bool publish, Uint8List? photo});

/// Texto de la casilla al marcarla: qué verán los amigos (FR-022).
String textoQueVeranTusAmigos(String titulo, String grupo) =>
    'Tus amigos verán tu nombre, «$titulo», el grupo «$grupo», la hora, '
    'el comentario y la foto.';

/// Aviso con lo social apagado.
const textoSocialApagadoAlPublicar =
    'Lo social está apagado: nadie lo verá hasta que lo actives en Privacidad.';

class CompletionComposer extends ConsumerStatefulWidget {
  const CompletionComposer({
    super.key,
    required this.taskTitle,
    required this.onComplete,
    this.publishGroupName,
  });

  final String taskTitle;

  /// Nombre del grupo si se puede ofrecer publicar (`canOfferPublish`); si es
  /// `null`, la casilla no aparece.
  final String? publishGroupName;

  final Future<void> Function(CompletionExtras extras) onComplete;

  @override
  ConsumerState<CompletionComposer> createState() => _CompletionComposerState();
}

class _CompletionComposerState extends ConsumerState<CompletionComposer> {
  final _comentario = TextEditingController();
  var _abierto = false;
  var _publicar = false;
  var _comprimiendo = false;
  var _enviando = false;
  Uint8List? _foto;
  String? _errorFoto;

  @override
  void dispose() {
    _comentario.dispose();
    super.dispose();
  }

  Future<void> _elegir(PhotoOrigin origen) async {
    setState(() => _errorFoto = null);
    Uint8List? original;
    try {
      original = await ref.read(photoPickerProvider).pick(origen);
    } on Object catch (e) {
      // Solo el tipo: nunca la ruta ni el contenido.
      debugPrint('foto: no se pudo elegir (${e.runtimeType})');
      if (mounted) setState(() => _errorFoto = textoImagenNoAdmitida);
      return;
    }
    if (original == null || !mounted) return;
    setState(() => _comprimiendo = true);
    final comprimir = ref.read(photoCompressorProvider);
    try {
      final webp = await comprimir(original);
      if (mounted) setState(() => _foto = webp);
    } on PhotoCompressionException {
      if (mounted) setState(() => _errorFoto = textoImagenNoAdmitida);
    } finally {
      if (mounted) setState(() => _comprimiendo = false);
    }
  }

  Future<void> _completar() async {
    if (_enviando || _comprimiendo) return;
    setState(() => _enviando = true);
    try {
      await widget.onComplete((
        comment: normalizeOutgoingComment(
          _comentario.text,
          maxLength: kCompletionCommentMax,
        ),
        publish: _publicar && widget.publishGroupName != null,
        photo: _foto,
      ));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final flags = ref.watch(socialFlagsProvider);
    final camara = ref.watch(photoCameraAvailableProvider);
    final grupo = widget.publishGroupName;
    final secundario = tema.textTheme.bodyMedium!.copyWith(
      color: esquema.onSurfaceVariant,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const Key('completar-extras'),
            onPressed: () => setState(() => _abierto = !_abierto),
            icon: Icon(_abierto ? Symbols.expand_less_rounded : AppIcons.chat),
            label: Text(
              flags.photosEnabled
                  ? 'Añadir comentario o foto'
                  : 'Añadir comentario',
            ),
          ),
        ),
        if (_abierto) ...[
          const SizedBox(height: 4),
          TextField(
            key: const Key('completar-comentario'),
            controller: _comentario,
            maxLength: kCompletionCommentMax,
            minLines: 1,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Comentario (opcional)',
              border: OutlineInputBorder(),
            ),
          ),
          if (flags.photosEnabled) ...[
            const SizedBox(height: 4),
            if (_foto != null || _comprimiendo)
              _Miniatura(
                foto: _foto,
                onQuitar: () => setState(() => _foto = null),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  OutlinedButton.icon(
                    key: const Key('completar-galeria'),
                    onPressed: () => _elegir(PhotoOrigin.gallery),
                    icon: const Icon(AppIcons.photo),
                    label: const Text('Elegir foto'),
                  ),
                  if (camara)
                    OutlinedButton.icon(
                      key: const Key('completar-camara'),
                      onPressed: () => _elegir(PhotoOrigin.camera),
                      icon: const Icon(AppIcons.camera),
                      label: const Text('Hacer foto'),
                    ),
                ],
              ),
            if (_errorFoto != null) ...[
              const SizedBox(height: 8),
              AppNotice(
                key: const Key('completar-error-foto'),
                kind: NoticeKind.error,
                message: _errorFoto!,
              ),
            ],
          ],
        ],
        if (grupo != null) ...[
          const SizedBox(height: 4),
          CheckboxListTile(
            key: const Key('completar-publicar'),
            value: _publicar,
            onChanged: (v) => setState(() => _publicar = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: const Text('Publicar en el timeline'),
          ),
          if (_publicar) ...[
            Text(
              textoQueVeranTusAmigos(widget.taskTitle, grupo),
              key: const Key('completar-explicacion'),
              style: secundario,
            ),
            if (!flags.socialEnabled) ...[
              const SizedBox(height: 8),
              const AppNotice(
                key: Key('completar-social-apagado'),
                kind: NoticeKind.info,
                message: textoSocialApagadoAlPublicar,
              ),
            ],
          ],
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const Key('detalle-completar'),
          onPressed: _enviando || _comprimiendo ? null : _completar,
          icon: const Icon(AppIcons.check),
          label: const Text('Completar'),
        ),
      ],
    );
  }
}

class _Miniatura extends StatelessWidget {
  const _Miniatura({required this.foto, required this.onQuitar});

  final Uint8List? foto;
  final VoidCallback onQuitar;

  @override
  Widget build(BuildContext context) {
    final f = foto;
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox.square(
            dimension: 72,
            child: f == null
                ? const Center(
                    child: SizedBox.square(
                      dimension: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : Image.memory(
                    f,
                    key: const Key('completar-miniatura'),
                    fit: BoxFit.cover,
                    semanticLabel: 'Foto elegida',
                    errorBuilder: (_, _, _) => const Icon(AppIcons.photo),
                  ),
          ),
        ),
        const SizedBox(width: 8),
        if (f != null)
          TextButton.icon(
            key: const Key('completar-quitar-foto'),
            onPressed: onQuitar,
            icon: const Icon(AppIcons.delete),
            label: const Text('Quitar foto'),
          ),
      ],
    );
  }
}
