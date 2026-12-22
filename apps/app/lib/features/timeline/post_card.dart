// Tarjeta de una publicación (spec 009, T019 y T020; research R9; FR-010, FR-018): avatar de
// inicial, nombre, tarea, grupo, hora (en la zona de quien mira, con el día del autor), comentario
// en texto plano, foto, me gusta y comentarios, y menú con "Ocultar publicación" y "Bloquear a
// <nombre>". Nada se interpreta: títulos y comentarios van en `Text`, sin HTML, Markdown ni enlaces.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/generated/models/timeline_post.dart';
import 'package:taskillo/domain/clock_time.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/groups/catalogo.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/group_chip.dart';
import 'package:taskillo/shared/ui/initials_avatar.dart';

import 'post_photo.dart';

const _meses = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

/// Día del autor ([completedOn], su día de copas) respecto de [hoy] de quien
/// mira: "hoy", "ayer" o "10 dic" (con el año si no es el de [hoy]).
String textoDeDiaDePublicacion(String completedOn, LocalDate hoy) {
  final d = LocalDate.parse(completedOn);
  if (d == hoy) return 'hoy';
  if (d == hoy.addDays(-1)) return 'ayer';
  final base = '${d.day} ${_meses[d.month - 1]}';
  return d.year == hoy.year ? base : '$base ${d.year}';
}

/// "hoy a las 18:32": la hora en la zona de quien mira.
String textoDeMomentoDePublicacion(
  TimelinePost p, {
  required String zona,
  required LocalDate hoy,
}) =>
    '${textoDeDiaDePublicacion(p.completedOn, hoy)} a las '
    '${formatClockTime(localMinuteIn(zona, p.completedAt))}';

/// Lo que se puede hacer desde una tarjeta.
class PostCardActions {
  const PostCardActions({
    required this.onLike,
    required this.onComments,
    required this.onPhotoFailed,
    this.onOpen,
    this.onHide,
    this.onBlock,
  });

  final VoidCallback onLike;
  final VoidCallback onComments;
  final VoidCallback onPhotoFailed;

  /// Tocar la tarjeta (abre el detalle); nulo en el propio detalle.
  final VoidCallback? onOpen;
  final VoidCallback? onHide;
  final VoidCallback? onBlock;
}

class PostCard extends ConsumerWidget {
  const PostCard({
    super.key,
    required this.post,
    required this.actions,
    this.selected = false,
    this.photoImage,
  });

  final TimelinePost post;
  final PostCardActions actions;

  /// Elegida en amplio (su detalle está a la derecha).
  final bool selected;

  /// Imagen ya resuelta de la foto (tests y láminas).
  final ImageProvider? photoImage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final p = post;
    final zona = ref.watch(userTimeZoneProvider);
    final hoy = localDateIn(zona, ref.watch(clockProvider)());
    final momento = textoDeMomentoDePublicacion(p, zona: zona, hoy: hoy);
    final secundario = tema.textTheme.bodySmall!.copyWith(
      color: esquema.onSurfaceVariant,
    );
    final nombre = p.author.displayName;
    final comentario = p.comment;
    final foto = p.photo;
    final menu = <PopupMenuEntry<String>>[
      if (actions.onHide != null && !p.isMine)
        const PopupMenuItem(
          key: Key('post-ocultar'),
          value: 'ocultar',
          child: Text('Ocultar publicación'),
        ),
      if (actions.onBlock != null && !p.isMine)
        PopupMenuItem(
          key: const Key('post-bloquear'),
          value: 'bloquear',
          child: Text('Bloquear a $nombre'),
        ),
    ];

    return Card(
      key: Key('post-${p.postId}'),
      margin: EdgeInsets.zero,
      color: selected ? esquema.secondaryContainer : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: actions.onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InitialsAvatar(nombre, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nombre,
                          style: tema.textTheme.titleSmall,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(momento, style: secundario),
                      ],
                    ),
                  ),
                  if (menu.isNotEmpty)
                    PopupMenuButton<String>(
                      key: Key('post-menu-${p.postId}'),
                      tooltip: 'Más opciones',
                      icon: const Icon(AppIcons.more),
                      itemBuilder: (_) => menu,
                      onSelected: (v) => v == 'ocultar'
                          ? actions.onHide?.call()
                          : actions.onBlock?.call(),
                    )
                  else
                    const SizedBox(width: 8),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 12, 8, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'Completó '),
                          TextSpan(
                            text: '«${p.taskTitle}»',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      key: const Key('post-tarea'),
                      style: tema.textTheme.bodyLarge,
                    ),
                    if (p.groupName != null) ...[
                      const SizedBox(height: 6),
                      GroupChip(
                        name: p.groupName!,
                        color: tema.brightness == Brightness.dark
                            ? Color.lerp(
                                colorDeHex(p.colorHex),
                                const Color(0xFFFFFFFF),
                                0.2,
                              )!
                            : colorDeHex(p.colorHex),
                      ),
                    ],
                    if (comentario != null && comentario.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        comentario,
                        key: const Key('post-comentario'),
                        style: tema.textTheme.bodyMedium,
                      ),
                    ],
                    if (foto != null) ...[
                      const SizedBox(height: 12),
                      PostPhoto(
                        url: foto.url,
                        image:
                            photoImage ??
                            ref.watch(postPhotoImageSourceProvider)?.call(
                              foto.url,
                            ),
                        onFailed: actions.onPhotoFailed,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  TextButton.icon(
                    key: Key('post-like-${p.postId}'),
                    onPressed: actions.onLike,
                    style: TextButton.styleFrom(
                      foregroundColor: p.likedByMe
                          ? esquema.error
                          : esquema.onSurfaceVariant,
                    ),
                    icon: Icon(AppIcons.like, fill: p.likedByMe ? 1 : 0),
                    label: Text(
                      '${p.likeCount}',
                      semanticsLabel: p.likedByMe
                          ? 'Te gusta. ${_meGusta(p.likeCount)}'
                          : 'Me gusta. ${_meGusta(p.likeCount)}',
                    ),
                  ),
                  TextButton.icon(
                    key: Key('post-comentarios-${p.postId}'),
                    onPressed: actions.onComments,
                    style: TextButton.styleFrom(
                      foregroundColor: esquema.onSurfaceVariant,
                    ),
                    icon: const Icon(AppIcons.comment),
                    label: Text(
                      '${p.commentCount}',
                      semanticsLabel: p.commentCount == 1
                          ? '1 comentario'
                          : '${p.commentCount} comentarios',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _meGusta(int n) => n == 1 ? '1 me gusta' : '$n me gusta';
