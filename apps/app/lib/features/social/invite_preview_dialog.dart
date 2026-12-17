// Vista previa de una invitación (spec 008, research R7; contracts/api.md §5 y §8).
//
// Diálogo que pide `POST /invites/preview` al abrirse y, si se pulsa "Aceptar", `POST
// /invites/accept`. [PendingInviteListener] lo abre una sola vez con el token que dejó la ruta
// `/invitacion` (al momento con sesión, o tras iniciarla).
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/features/social/invite_link.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';

/// Abre la vista previa de la invitación [token]. Devuelve el amigo si se
/// aceptó; `null` si se cerró.
Future<Friend?> showInvitePreview(BuildContext context, String token) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final amigo = await showDialog<Friend>(
    context: context,
    builder: (_) => InvitePreviewDialog(token: token),
  );
  if (amigo != null) {
    messenger?.showSnackBar(
      const SnackBar(content: Text('Ahora sois amigos.')),
    );
  }
  return amigo;
}

class InvitePreviewDialog extends ConsumerStatefulWidget {
  const InvitePreviewDialog({super.key, required this.token});

  final String token;

  @override
  ConsumerState<InvitePreviewDialog> createState() =>
      _InvitePreviewDialogState();
}

class _InvitePreviewDialogState extends ConsumerState<InvitePreviewDialog> {
  late final Future<InvitePreviewResponse> _vista;
  var _aceptando = false;
  String? _errorAlAceptar;

  @override
  void initState() {
    super.initState();
    _vista = ref.read(socialRepositoryProvider).previewInvite(widget.token);
  }

  Future<void> _aceptar() async {
    if (_aceptando) return;
    setState(() => _aceptando = true);
    try {
      final amigo = await ref
          .read(socialRepositoryProvider)
          .acceptInvite(widget.token);
      ref.invalidate(friendsListSourceProvider);
      if (mounted) Navigator.of(context).pop(amigo);
    } on SocialException catch (e) {
      if (mounted) {
        setState(() {
          _aceptando = false;
          _errorAlAceptar = e.message;
        });
      }
    }
  }

  Widget _cerrar(String texto) => TextButton(
    onPressed: () => Navigator.of(context).pop(),
    child: Text(texto),
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<InvitePreviewResponse>(
    future: _vista,
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return AlertDialog(
          title: const Text('Invitación'),
          content: const SizedBox(
            height: 64,
            child: Center(child: CircularProgressIndicator()),
          ),
          actions: [_cerrar('Cancelar')],
        );
      }
      final error = snap.error;
      if (error != null) {
        return AlertDialog(
          title: const Text('Invitación'),
          content: Text(
            error is SocialException
                ? error.message
                : 'La invitación no es válida o ha caducado.',
          ),
          actions: [_cerrar('Cerrar')],
        );
      }
      final v = snap.requireData;
      final aviso =
          _errorAlAceptar ??
          switch (v.relation) {
            InvitePreviewResponseRelation.friend => 'Ya sois amigos.',
            InvitePreviewResponseRelation.blockedByYou =>
              'Has bloqueado a esta persona. Desbloquéala para continuar.',
            _ => null,
          };
      final tema = Theme.of(context);
      return AlertDialog(
        title: const Text('Invitación'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${v.inviter.displayName} te invita a ser su amigo.'),
            const SizedBox(height: 4),
            Text(
              '@${v.inviter.username}',
              style: tema.textTheme.bodyMedium?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
            ),
            if (aviso != null) ...[
              const SizedBox(height: 16),
              Text(aviso, style: TextStyle(color: tema.colorScheme.error)),
            ],
          ],
        ),
        actions: aviso != null
            ? [_cerrar('Cerrar')]
            : [
                TextButton(
                  onPressed: _aceptando
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: _aceptando ? null : _aceptar,
                  child: const Text('Aceptar'),
                ),
              ],
      );
    },
  );
}

/// Abre la vista previa cuando hay una invitación pendiente y sesión. Va en el
/// armazón de la app con sesión (`AppShell`), así que tras iniciar sesión la
/// retoma una sola vez.
class PendingInviteListener extends ConsumerStatefulWidget {
  const PendingInviteListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<PendingInviteListener> createState() =>
      _PendingInviteListenerState();
}

class _PendingInviteListenerState extends ConsumerState<PendingInviteListener> {
  late final PendingInvite _pendiente;

  @override
  void initState() {
    super.initState();
    _pendiente = ref.read(pendingInviteProvider)..addListener(_revisar);
    WidgetsBinding.instance.addPostFrameCallback((_) => _revisar());
  }

  void _revisar() {
    if (!mounted || !_pendiente.hasToken) return;
    if (ref.read(socialSessionProvider) == null) return;
    final token = _pendiente.take();
    if (token != null) unawaited(showInvitePreview(context, token));
  }

  @override
  void dispose() {
    _pendiente.removeListener(_revisar);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
