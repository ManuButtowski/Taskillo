// Solicitudes (spec 008, T023; research R9; US1): `/social/solicitudes`.
//
// Recibidas con Aceptar, Rechazar y Bloquear (con confirmación) y enviadas con "Sin respuesta" y
// Cancelar. Rechazar y cancelar no avisan a nadie (FR-004).
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/app_notice.dart';
import 'package:taskillo/shared/ui/empty_state.dart';
import 'package:taskillo/shared/ui/initials_avatar.dart';
import 'package:taskillo/shared/ui/section_header.dart';
import 'package:taskillo/shared/ui/top_bar.dart';

/// Confirmación de bloquear a [nombre]. `true` si confirma.
Future<bool> confirmarBloqueo(BuildContext context, String nombre) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('¿Bloquear a $nombre?'),
        content: const Text(
          'No podrá encontrarte, enviarte solicitudes ni ver nada tuyo. Si '
          'sois amigos, dejaréis de serlo. No se le avisa.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('confirmar-bloquear'),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Bloquear'),
          ),
        ],
      ),
    ) ??
    false;

class RequestsScreen extends ConsumerStatefulWidget {
  const RequestsScreen({super.key});

  @override
  ConsumerState<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends ConsumerState<RequestsScreen> {
  final _enCurso = <String>{};

  Future<void> _hacer(
    String userId,
    Future<void> Function(SocialRepository r) accion, {
    String? exito,
  }) async {
    if (_enCurso.contains(userId)) return;
    setState(() => _enCurso.add(userId));
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await accion(ref.read(socialRepositoryProvider));
      ref.read(socialRefresherProvider)();
      if (exito != null) {
        messenger?.showSnackBar(SnackBar(content: Text(exito)));
      }
    } on SocialException catch (e) {
      messenger?.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _enCurso.remove(userId));
    }
  }

  Future<void> _bloquear(String userId, String nombre) async {
    if (!await confirmarBloqueo(context, nombre)) return;
    await _hacer(userId, (r) => r.block(userId), exito: 'Bloqueado.');
  }

  @override
  Widget build(BuildContext context) {
    final datos = ref.watch(friendsListProvider);
    final s = datos.value;
    final sinRed = s?.stale ?? false;
    return Scaffold(
      key: const Key('pantalla-solicitudes'),
      appBar: const TopBar(title: 'Solicitudes', leading: BackButton()),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: switch (datos) {
              AsyncValue(value: final v?) => ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  if (sinRed) ...[
                    const AppNotice(
                      key: Key('solicitudes-sin-red'),
                      kind: NoticeKind.warning,
                      icon: AppIcons.offline,
                      message: 'Necesitas conexión para responder.',
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (v.data.incoming.isEmpty && v.data.outgoing.isEmpty)
                    const EmptyState(
                      key: Key('solicitudes-vacio'),
                      title: 'No hay solicitudes',
                      message:
                          'Aquí verás las que te envíen y las que envíes tú.',
                      icon: AppIcons.requests,
                    ),
                  if (v.data.incoming.isNotEmpty) ...[
                    SectionHeader('Recibidas (${v.data.incoming.length})'),
                    for (final r in v.data.incoming)
                      _Fila(
                        key: Key('recibida-${r.userId}'),
                        nombre: r.displayName,
                        usuario: r.username,
                        acciones: [
                          FilledButton(
                            key: Key('aceptar-${r.userId}'),
                            onPressed: sinRed || _enCurso.contains(r.userId)
                                ? null
                                : () => unawaited(
                                    _hacer(
                                      r.userId,
                                      (repo) => repo.acceptRequest(r.userId),
                                      exito: 'Ahora sois amigos.',
                                    ),
                                  ),
                            child: const Text('Aceptar'),
                          ),
                          OutlinedButton(
                            key: Key('rechazar-${r.userId}'),
                            onPressed: sinRed || _enCurso.contains(r.userId)
                                ? null
                                : () => unawaited(
                                    _hacer(
                                      r.userId,
                                      (repo) => repo.declineRequest(r.userId),
                                    ),
                                  ),
                            child: const Text('Rechazar'),
                          ),
                          TextButton(
                            key: Key('bloquear-${r.userId}'),
                            onPressed: sinRed || _enCurso.contains(r.userId)
                                ? null
                                : () => unawaited(
                                    _bloquear(r.userId, r.displayName),
                                  ),
                            child: const Text('Bloquear'),
                          ),
                        ],
                      ),
                  ],
                  if (v.data.outgoing.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    SectionHeader('Enviadas (${v.data.outgoing.length})'),
                    for (final r in v.data.outgoing)
                      _Fila(
                        key: Key('enviada-${r.userId}'),
                        // Las enviadas solo traen el nombre de usuario.
                        nombre: '@${r.username}',
                        detalle: 'Sin respuesta',
                        acciones: [
                          TextButton(
                            key: Key('cancelar-${r.userId}'),
                            onPressed: sinRed || _enCurso.contains(r.userId)
                                ? null
                                : () => unawaited(
                                    _hacer(
                                      r.userId,
                                      (repo) => repo.removeFriend(r.userId),
                                    ),
                                  ),
                            child: const Text('Cancelar'),
                          ),
                        ],
                      ),
                  ],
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
                  onAction: () => ref.invalidate(friendsListSourceProvider),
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

class _Fila extends StatelessWidget {
  const _Fila({
    super.key,
    required this.nombre,
    this.usuario,
    required this.acciones,
    this.detalle,
  });

  final String nombre;
  final String? usuario;
  final String? detalle;
  final List<Widget> acciones;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // "@marta" da "M", no "@".
              InitialsAvatar(nombre.replaceFirst('@', '')),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(nombre, maxLines: 2, overflow: TextOverflow.ellipsis),
                    Text(
                      [if (usuario != null) '@$usuario', ?detalle].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: tema.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 52),
            child: Wrap(spacing: 8, runSpacing: 4, children: acciones),
          ),
        ],
      ),
    );
  }
}
