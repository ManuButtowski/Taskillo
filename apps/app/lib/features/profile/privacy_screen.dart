// Privacidad (spec 008, T021; research R9 y R12): `/perfil/privacidad` y
// `/perfil/privacidad/bloqueados`.
//
// - Interruptor de lo social y de compartir el cuadrante: cambian con la respuesta del servidor
//   (`SessionController.cambiarAjustesSociales`); sin red, aviso y nada cambia.
// - "Qué ven tus amigos de ti": cada grupo local y las tareas sin grupo, con `classifyTask`.
// - Bloqueados: lista de la red con Desbloquear.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/errores.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/social/classify.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/auth/auth_repository.dart';
import 'package:taskillo/features/groups/catalogo.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/app_notice.dart';
import 'package:taskillo/shared/ui/empty_state.dart';
import 'package:taskillo/shared/ui/initials_avatar.dart';
import 'package:taskillo/shared/ui/section_header.dart';
import 'package:taskillo/shared/ui/top_bar.dart';

/// Texto de lo que ven los amigos de las tareas de cada clase.
String textoDeVisibilidad(TaskVisibility v) => switch (v) {
  TaskVisibility.visible => 'Título y hora',
  TaskVisibility.busy => 'Ocupado',
  TaskVisibility.hidden => 'Oculto',
};

/// Clase de las tareas de un grupo local (vivo: la base local no guarda los
/// borrados).
TaskVisibility visibilidadDeGrupo(LocalTaskGroup g) => classifyTask(
  ClassifyGroup(
    alive: true,
    visible: g.isVisibleToFriends,
    mode: g.privateScheduleMode == PrivateScheduleMode.hidden.value
        ? PrivateScheduleMode.hidden
        : PrivateScheduleMode.busy,
  ),
);

class PrivacyScreen extends ConsumerStatefulWidget {
  const PrivacyScreen({super.key});

  @override
  ConsumerState<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends ConsumerState<PrivacyScreen> {
  var _guardando = false;
  String? _error;

  Future<void> _cambiar({bool? social, bool? cuadrante}) async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .cambiarAjustesSociales(
            socialEnabled: social,
            shareSchedule: cuadrante,
          );
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = textoDeError(e));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sessionProvider);
    final user = s is SessionActive ? s.user : null;
    final social = user?.socialEnabled ?? false;
    final comparte = user?.shareSchedule ?? false;
    final grupos = ref.watch(groupsProvider).value ?? const <LocalTaskGroup>[];
    final tema = Theme.of(context);
    final secundario = tema.textTheme.bodyMedium?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      key: const Key('pantalla-privacidad'),
      appBar: const TopBar(title: 'Privacidad', leading: BackButton()),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (_error != null) ...[
                  AppNotice(
                    key: const Key('privacidad-error'),
                    kind: NoticeKind.error,
                    message: _error!,
                  ),
                  const SizedBox(height: 12),
                ],
                SwitchListTile(
                  key: const Key('privacidad-social'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Lo social'),
                  subtitle: Text(
                    social
                        ? 'Tus amigos pueden encontrarte, verte en el ranking y '
                              'ver lo que compartas.'
                        : 'Apagado, nadie puede encontrarte ni verte; tus '
                              'amigos se conservan.',
                  ),
                  value: social,
                  onChanged: _guardando || user == null
                      ? null
                      : (v) => _cambiar(social: v),
                ),
                SwitchListTile(
                  key: const Key('privacidad-cuadrante'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Compartir mi cuadrante'),
                  subtitle: Text(
                    social
                        ? 'Tus amigos ven tus tareas con hora según cada grupo.'
                        : 'Activa lo social para compartir tu cuadrante.',
                  ),
                  value: comparte,
                  onChanged: _guardando || !social
                      ? null
                      : (v) => _cambiar(cuadrante: v),
                ),
                const SizedBox(height: 16),
                const SectionHeader('Qué ven tus amigos de ti'),
                if (!social || !comparte)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Ahora no compartes tu cuadrante: tus amigos no ven tus '
                      'tareas. Así se verían si lo compartes.',
                      style: secundario,
                    ),
                  ),
                for (final g in grupos)
                  _FilaVisibilidad(
                    key: Key('privacidad-grupo-${g.id}'),
                    color: colorDeGrupo(g, brillo: tema.brightness),
                    nombre: g.name,
                    valor: textoDeVisibilidad(visibilidadDeGrupo(g)),
                  ),
                _FilaVisibilidad(
                  key: const Key('privacidad-sin-grupo'),
                  color: null,
                  nombre: 'Tareas sin grupo',
                  valor: textoDeVisibilidad(classifyTask(null)),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Cámbialo en el editor de cada grupo (Grupos).',
                    style: secundario,
                  ),
                ),
                const SizedBox(height: 16),
                const Divider(height: 1),
                ListTile(
                  key: const Key('privacidad-bloqueados'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(AppIcons.block),
                  title: const Text('Bloqueados'),
                  trailing: const Icon(AppIcons.next),
                  onTap: () => context.push('/perfil/privacidad/bloqueados'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FilaVisibilidad extends StatelessWidget {
  const _FilaVisibilidad({
    super.key,
    required this.color,
    required this.nombre,
    required this.valor,
  });

  final Color? color;
  final String nombre;
  final String valor;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(
              color == null ? AppIcons.noGroup : AppIcons.groupDot,
              fill: 1,
              size: 16,
              color: color ?? tema.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(nombre)),
            const SizedBox(width: 12),
            Text(
              valor,
              style: tema.textTheme.bodyMedium?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `/perfil/privacidad/bloqueados`.
class BlockedUsersScreen extends ConsumerStatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  ConsumerState<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends ConsumerState<BlockedUsersScreen> {
  final _enCurso = <String>{};

  Future<void> _desbloquear(String userId) async {
    setState(() => _enCurso.add(userId));
    try {
      await ref.read(socialRepositoryProvider).unblock(userId);
      ref.invalidate(blocksSourceProvider);
    } on SocialException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _enCurso.remove(userId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final lista = ref.watch(blocksProvider);
    return Scaffold(
      key: const Key('pantalla-bloqueados'),
      appBar: const TopBar(title: 'Bloqueados', leading: BackButton()),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: switch (lista) {
              AsyncData(value: final b) when b.isEmpty => const EmptyState(
                title: 'No has bloqueado a nadie',
                message:
                    'Quien bloquees no podrá encontrarte, enviarte '
                    'solicitudes ni ver nada tuyo.',
                icon: AppIcons.block,
              ),
              AsyncData(value: final b) => ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  for (final u in b)
                    ListTile(
                      key: Key('bloqueado-${u.userId}'),
                      leading: InitialsAvatar(u.username),
                      title: Text(
                        '@${u.username}',
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: TextButton(
                        onPressed: _enCurso.contains(u.userId)
                            ? null
                            : () => unawaited(_desbloquear(u.userId)),
                        child: const Text('Desbloquear'),
                      ),
                    ),
                ],
              ),
              AsyncError(:final error) => Padding(
                padding: const EdgeInsets.all(16),
                child: AppNotice(
                  kind: NoticeKind.error,
                  message: error is SocialException
                      ? error.message
                      : 'Ha ocurrido un error inesperado. Inténtalo de nuevo.',
                  actionLabel: 'Reintentar',
                  onAction: () => ref.invalidate(blocksSourceProvider),
                ),
              ),
              _ => const Center(child: CircularProgressIndicator()),
            },
          ),
        ),
      ),
    );
  }
}
