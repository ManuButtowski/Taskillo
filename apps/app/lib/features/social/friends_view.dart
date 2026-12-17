// Lista de amigos (spec 008, T022; research R9; US1).
//
// "Añadir amigo", acceso a Solicitudes con su número y la lista. Sin red, la de la copia con su
// fecha y las acciones desactivadas.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/features/social/social_format.dart';
import 'package:taskillo/features/social/social_navigation.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/app_notice.dart';
import 'package:taskillo/shared/ui/empty_state.dart';
import 'package:taskillo/shared/ui/initials_avatar.dart';
import 'package:taskillo/shared/ui/section_header.dart';

class FriendsView extends ConsumerWidget {
  const FriendsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final datos = ref.watch(friendsListProvider);
    final s = datos.value;
    final sinRed = s?.stale ?? false;
    final pendientes = s?.data.incoming.length ?? 0;
    return ListView(
      key: const Key('vista-amigos'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              key: const Key('amigos-anadir'),
              onPressed: sinRed ? null : () => abrirAnadirAmigo(context),
              icon: const Icon(AppIcons.addFriend),
              label: const Text('Añadir amigo'),
            ),
            OutlinedButton.icon(
              key: const Key('amigos-solicitudes'),
              onPressed: sinRed ? null : () => abrirSolicitudes(context),
              icon: const Icon(AppIcons.requests),
              label: Text(
                pendientes > 0 ? 'Solicitudes ($pendientes)' : 'Solicitudes',
              ),
            ),
          ],
        ),
        if (sinRed) ...[
          const SizedBox(height: 4),
          Text(
            'Necesitas conexión para añadir amigos o ver solicitudes.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: 12),
        ...switch (datos) {
          AsyncValue(value: final v?) => _lista(context, v),
          AsyncError(:final error) => [
            AppNotice(
              key: const Key('amigos-error'),
              kind: NoticeKind.error,
              message: error is SocialException
                  ? error.message
                  : 'Ha ocurrido un error inesperado. Inténtalo de nuevo.',
              actionLabel: 'Reintentar',
              onAction: () => ref.invalidate(friendsListSourceProvider),
            ),
          ],
          _ => [
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
        },
      ],
    );
  }

  List<Widget> _lista(BuildContext context, SocialSnapshot<FriendsResponse> s) {
    final amigos = s.data.friends;
    return [
      if (s.stale) ...[
        AppNotice(
          key: const Key('amigos-caducado'),
          kind: NoticeKind.warning,
          icon: AppIcons.offline,
          message: textoDeCaducado(s.savedAt!),
        ),
        const SizedBox(height: 8),
      ],
      SectionHeader('Amigos (${amigos.length})'),
      if (amigos.isEmpty)
        const EmptyState(
          key: Key('amigos-vacio'),
          title: 'Todavía no tienes amigos',
          message:
              'Búscalos por su nombre de usuario o mándales un enlace de '
              'invitación.',
          icon: AppIcons.friends,
        )
      else
        for (final f in amigos) FriendRow(friend: f),
    ];
  }
}

class FriendRow extends StatelessWidget {
  const FriendRow({super.key, required this.friend});

  final Friend friend;

  @override
  Widget build(BuildContext context) => ListTile(
    key: Key('amigo-${friend.userId}'),
    contentPadding: EdgeInsets.zero,
    leading: InitialsAvatar(friend.displayName),
    title: Text(
      friend.displayName,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
    subtitle: Text(
      friend.sharesSchedule
          ? '@${friend.username} · comparte su cuadrante'
          : '@${friend.username}',
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    ),
    trailing: const Icon(AppIcons.next),
    onTap: () => abrirAmigo(context, friend.userId),
  );
}
