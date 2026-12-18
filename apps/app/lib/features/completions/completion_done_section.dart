// Completado hecho en la ficha (spec 009, T017; research R9; FR-002, FR-004): hora, comentario,
// foto (la pendiente desde la base local; si no, la subida con `GET …/photo` y red; sin red, un
// aviso) e indicador de publicado o pendiente de publicar. Todo es texto plano.
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/generated/models/photo_url.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/clock_time.dart';
import 'package:taskillo/features/timeline/post_photo.dart';
import 'package:taskillo/shared/ui/app_icons.dart';

import 'completion_marks.dart';
import 'completion_providers.dart';
import 'completion_social_repository.dart';

/// Texto de la foto subida que no se puede ver sin red.
const textoFotoSinRed = 'Necesitas conexión para ver la foto.';

/// Texto del indicador de publicación.
String? textoDePublicacion(PublishState s) => switch (s) {
  PublishState.published => 'Publicado en el timeline',
  PublishState.pending => 'Publicación pendiente',
  PublishState.none => null,
};

IconData? iconoDePublicacion(PublishState s) => switch (s) {
  PublishState.published => AppIcons.published,
  PublishState.pending => AppIcons.publishPending,
  PublishState.none => null,
};

class CompletionDoneSection extends ConsumerWidget {
  const CompletionDoneSection({super.key, required this.completion});

  final LocalTaskCompletion completion;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final c = completion;
    final zona = ref.watch(userTimeZoneProvider);
    final hora = formatClockTime(
      localMinuteIn(
        zona,
        DateTime.fromMillisecondsSinceEpoch(c.completedAt, isUtc: true),
      ),
    );
    final pendiente = ref.watch(pendingPhotoBytesProvider(c.id)).value;
    final estado = publishStateOf(c);
    final comentario = c.comment;

    Widget linea(
      IconData icono,
      String texto, {
      Key? key,
      bool resaltar = false,
    }) => Padding(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icono,
            size: 22,
            color: resaltar ? esquema.primary : esquema.onSurfaceVariant,
          ),
          const SizedBox(width: 16),
          Expanded(child: Text(texto, style: tema.textTheme.bodyLarge)),
        ],
      ),
    );

    final textoEstado = textoDePublicacion(estado);
    return Column(
      key: const Key('detalle-completado'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        linea(AppIcons.success, 'Completada a las $hora'),
        if (comentario != null && comentario.isNotEmpty)
          linea(
            AppIcons.comment,
            comentario,
            key: const Key('detalle-comentario'),
          ),
        if (textoEstado != null)
          linea(
            iconoDePublicacion(estado)!,
            textoEstado,
            key: Key('detalle-publicacion-${estado.name}'),
            resaltar: estado == PublishState.published,
          ),
        if (pendiente != null)
          _FotoPendiente(bytes: pendiente)
        else if (c.hasPhoto)
          _FotoSubida(completionId: c.id),
      ],
    );
  }
}

class _FotoPendiente extends StatelessWidget {
  const _FotoPendiente({required this.bytes});

  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    final secundario = Theme.of(context).textTheme.bodySmall!
        .copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: Image.memory(
                bytes,
                key: const Key('detalle-foto-pendiente'),
                fit: BoxFit.cover,
                semanticLabel: 'Foto del completado',
                errorBuilder: (_, _, _) => const PhotoFailure(),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                AppIcons.notUploaded,
                size: 14,
                color: context.tokens.warning,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text('Foto pendiente de subir', style: secundario),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// La foto ya subida: pide la URL firmada al abrir (con red) y al reintentar.
class _FotoSubida extends ConsumerStatefulWidget {
  const _FotoSubida({required this.completionId});

  final String completionId;

  @override
  ConsumerState<_FotoSubida> createState() => _FotoSubidaState();
}

class _FotoSubidaState extends ConsumerState<_FotoSubida> {
  late Future<PhotoUrl> _url = _pedir();

  // El `FutureBuilder` se suscribe en el siguiente fotograma: `ignore` evita
  // que un fallo inmediato cuente como no atendido (lo pinta igual).
  Future<PhotoUrl> _pedir() =>
      ref.read(completionSocialRepositoryProvider).photoUrl(widget.completionId)
        ..ignore();

  void _reintentar() {
    final url = _pedir();
    setState(() {
      _url = url;
    });
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: FutureBuilder<PhotoUrl>(
      future: _url,
      builder: (context, s) {
        if (s.hasData) {
          return SignedPhoto(
            key: const Key('detalle-foto'),
            url: s.data!.url,
            onRetry: _reintentar,
            semanticLabel: 'Foto del completado',
          );
        }
        if (s.hasError) {
          final e = s.error;
          final sinRed =
              e is CompletionSocialException &&
              (e.code == 'network' || e.code == 'unreachable');
          return ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: PhotoFailure(
                text: sinRed ? textoFotoSinRed : textoFotoNoCargada,
                onRetry: _reintentar,
              ),
            ),
          );
        }
        return const AspectRatio(
          aspectRatio: 4 / 3,
          child: Center(child: CircularProgressIndicator()),
        );
      },
    ),
  );
}
