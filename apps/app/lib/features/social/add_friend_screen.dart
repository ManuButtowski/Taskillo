// Añadir amigo (spec 008, T023; research R9; US1, SC-004): `/social/anadir`.
//
// - Buscar por el nombre de usuario exacto y enviar la solicitud (o ver en qué punto está la
//   relación).
// - Invitar con un enlace: se crea, se enseña una vez para copiarlo y no se guarda; las activas
//   con su caducidad y Revocar.
// - Tengo una invitación: se pega el enlace y se abre la vista previa de T020.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/features/social/invite_link.dart';
import 'package:taskillo/features/social/invite_preview_dialog.dart';
import 'package:taskillo/features/social/social_navigation.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/features/stats/stats_format.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/app_notice.dart';
import 'package:taskillo/shared/ui/initials_avatar.dart';
import 'package:taskillo/shared/ui/section_header.dart';
import 'package:taskillo/shared/ui/top_bar.dart';

/// Origen de los enlaces de invitación que se aceptan al pegar (el de la API).
final inviteOriginProvider = Provider<Uri>((ref) => inviteOrigin);

/// "Caduca el 23 de diciembre".
String textoDeCaducidad(DateTime expiresAt) {
  final l = expiresAt.toLocal();
  return 'Caduca el ${diaYMes(LocalDate(l.year, l.month, l.day))}';
}

const textoInvitacionNoValida =
    'Ese texto no es un enlace de invitación de Taskillo.';

class AddFriendScreen extends ConsumerStatefulWidget {
  const AddFriendScreen({super.key});

  @override
  ConsumerState<AddFriendScreen> createState() => _AddFriendScreenState();
}

class _AddFriendScreenState extends ConsumerState<AddFriendScreen> {
  final _usuario = TextEditingController();
  final _pegado = TextEditingController();

  var _buscando = false;
  var _enviando = false;
  SocialUser? _encontrado;
  String? _errorBusqueda;

  var _creando = false;
  CreatedInvite? _creada;
  String? _errorInvitacion;
  final _revocando = <String>{};

  String? _errorPegado;

  @override
  void dispose() {
    _usuario.dispose();
    _pegado.dispose();
    super.dispose();
  }

  SocialRepository get _repo => ref.read(socialRepositoryProvider);

  void _aviso(String texto) =>
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(texto)));

  Future<void> _buscar() async {
    final nombre = _usuario.text.trim();
    if (nombre.isEmpty || _buscando) return;
    setState(() {
      _buscando = true;
      _encontrado = null;
      _errorBusqueda = null;
    });
    try {
      final u = await _repo.lookup(nombre);
      if (mounted) setState(() => _encontrado = u);
    } on SocialException catch (e) {
      if (mounted) setState(() => _errorBusqueda = e.message);
    } finally {
      if (mounted) setState(() => _buscando = false);
    }
  }

  Future<void> _enviar(SocialUser u) async {
    if (_enviando) return;
    setState(() => _enviando = true);
    try {
      final r = await _repo.sendRequest(u.username);
      if (!mounted) return;
      final relacion = switch (r) {
        FriendRequestSent() => SocialUserRelation.outgoing,
        FriendRequestAccepted() => SocialUserRelation.friend,
      };
      setState(
        () => _encontrado = SocialUser(
          username: u.username,
          displayName: u.displayName,
          relation: relacion,
        ),
      );
      ref.read(socialRefresherProvider)();
      _aviso(
        relacion == SocialUserRelation.friend
            ? 'Ahora sois amigos.'
            : 'Solicitud enviada.',
      );
    } on SocialException catch (e) {
      if (mounted) setState(() => _errorBusqueda = e.message);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _crearInvitacion() async {
    if (_creando) return;
    setState(() {
      _creando = true;
      _errorInvitacion = null;
    });
    try {
      final c = await _repo.createInvite();
      if (!mounted) return;
      setState(() => _creada = c);
      ref.invalidate(invitesSourceProvider);
    } on SocialException catch (e) {
      if (mounted) setState(() => _errorInvitacion = e.message);
    } finally {
      if (mounted) setState(() => _creando = false);
    }
  }

  Future<void> _copiar(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) _aviso('Enlace copiado.');
  }

  Future<void> _revocar(String id) async {
    setState(() => _revocando.add(id));
    try {
      await _repo.revokeInvite(id);
      if (!mounted) return;
      if (_creada?.id == id) setState(() => _creada = null);
      ref.invalidate(invitesSourceProvider);
    } on SocialException catch (e) {
      if (mounted) _aviso(e.message);
    } finally {
      if (mounted) setState(() => _revocando.remove(id));
    }
  }

  Future<void> _abrirPegado() async {
    final token = parseInviteToken(
      _pegado.text,
      origin: ref.read(inviteOriginProvider),
    );
    if (token == null) {
      setState(() => _errorPegado = textoInvitacionNoValida);
      return;
    }
    setState(() => _errorPegado = null);
    final amigo = await showInvitePreview(context, token);
    if (amigo != null && mounted) _pegado.clear();
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final suave = tema.textTheme.bodyMedium?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      key: const Key('pantalla-anadir-amigo'),
      appBar: const TopBar(title: 'Añadir amigo', leading: BackButton()),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                const SectionHeader('Buscar por nombre de usuario'),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('anadir-usuario'),
                        controller: _usuario,
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.search,
                        decoration: const InputDecoration(
                          labelText: 'Nombre de usuario',
                          prefixText: '@',
                          helperText: 'Escríbelo exacto, como lo tenga.',
                        ),
                        onSubmitted: (_) => unawaited(_buscar()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: IconButton.filledTonal(
                        key: const Key('anadir-buscar'),
                        tooltip: 'Buscar',
                        onPressed: _buscando ? null : _buscar,
                        icon: const Icon(AppIcons.search),
                      ),
                    ),
                  ],
                ),
                if (_buscando)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                if (_errorBusqueda != null) ...[
                  const SizedBox(height: 12),
                  AppNotice(
                    key: const Key('anadir-error'),
                    kind: NoticeKind.error,
                    message: _errorBusqueda!,
                  ),
                ],
                if (_encontrado != null) ...[
                  const SizedBox(height: 12),
                  _Resultado(
                    usuario: _encontrado!,
                    enviando: _enviando,
                    onEnviar: () => unawaited(_enviar(_encontrado!)),
                  ),
                ],
                const SizedBox(height: 24),
                const SectionHeader('Invitar con un enlace'),
                Text(
                  'Quien lo abra podrá aceptarte como amigo. Caduca a los 7 '
                  'días y sirve una sola vez.',
                  style: suave,
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const Key('invitacion-crear'),
                    onPressed: _creando ? null : _crearInvitacion,
                    icon: const Icon(AppIcons.link),
                    label: const Text('Crear enlace'),
                  ),
                ),
                if (_errorInvitacion != null) ...[
                  const SizedBox(height: 12),
                  AppNotice(
                    key: const Key('invitacion-error'),
                    kind: NoticeKind.error,
                    message: _errorInvitacion!,
                  ),
                ],
                if (_creada != null) ...[
                  const SizedBox(height: 12),
                  _EnlaceCreado(
                    invitacion: _creada!,
                    onCopiar: () => unawaited(_copiar(_creada!.url)),
                  ),
                ],
                _Activas(
                  revocando: _revocando,
                  onRevocar: (id) => unawaited(_revocar(id)),
                ),
                const SizedBox(height: 24),
                const SectionHeader('Tengo una invitación'),
                TextField(
                  key: const Key('invitacion-pegar'),
                  controller: _pegado,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: 'Enlace de invitación',
                    errorText: _errorPegado,
                    errorMaxLines: 3,
                    suffixIcon: IconButton(
                      tooltip: 'Pegar',
                      icon: const Icon(AppIcons.paste),
                      onPressed: () async {
                        final d = await Clipboard.getData(Clipboard.kTextPlain);
                        if (d?.text != null) _pegado.text = d!.text!;
                      },
                    ),
                  ),
                  onSubmitted: (_) => unawaited(_abrirPegado()),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.tonal(
                    key: const Key('invitacion-abrir'),
                    onPressed: _abrirPegado,
                    child: const Text('Abrir invitación'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Resultado extends StatelessWidget {
  const _Resultado({
    required this.usuario,
    required this.enviando,
    required this.onEnviar,
  });

  final SocialUser usuario;
  final bool enviando;
  final VoidCallback onEnviar;

  @override
  Widget build(BuildContext context) {
    final Widget accion = switch (usuario.relation) {
      SocialUserRelation.none => FilledButton(
        key: const Key('anadir-enviar'),
        onPressed: enviando ? null : onEnviar,
        child: const Text('Enviar solicitud'),
      ),
      SocialUserRelation.outgoing => const Text('Solicitud enviada'),
      SocialUserRelation.friend => const Text('Ya sois amigos'),
      SocialUserRelation.incoming => TextButton(
        key: const Key('anadir-ver-solicitudes'),
        onPressed: () => abrirSolicitudes(context),
        child: const Text('Te ha enviado una solicitud'),
      ),
      SocialUserRelation.blockedByYou => TextButton(
        key: const Key('anadir-ver-bloqueados'),
        onPressed: () => context.push('/perfil/privacidad/bloqueados'),
        child: const Text('La has bloqueado'),
      ),
    };
    return Card(
      key: const Key('anadir-resultado'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          runSpacing: 8,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                InitialsAvatar(usuario.displayName),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        usuario.displayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '@${usuario.username}',
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            accion,
          ],
        ),
      ),
    );
  }
}

class _EnlaceCreado extends StatelessWidget {
  const _EnlaceCreado({required this.invitacion, required this.onCopiar});

  final CreatedInvite invitacion;
  final VoidCallback onCopiar;

  @override
  Widget build(BuildContext context) => AppNotice(
    key: const Key('invitacion-creada'),
    kind: NoticeKind.success,
    icon: AppIcons.link,
    title: 'Enlace creado',
    message:
        '${textoDeCaducidad(invitacion.expiresAt)}. Cópialo ahora: por '
        'seguridad no se vuelve a enseñar.',
    actionLabel: 'Copiar enlace',
    onAction: onCopiar,
  );
}

class _Activas extends ConsumerWidget {
  const _Activas({required this.revocando, required this.onRevocar});

  final Set<String> revocando;
  final void Function(String id) onRevocar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activas = ref.watch(invitesProvider).value ?? const [];
    if (activas.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            activas.length == 1
                ? '1 enlace activo'
                : '${activas.length} enlaces activos',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          for (final (i, a) in activas.indexed)
            ListTile(
              key: Key('invitacion-activa-${a.id}'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(AppIcons.link),
              title: Text('Enlace ${i + 1}'),
              subtitle: Text(textoDeCaducidad(a.expiresAt)),
              trailing: TextButton(
                onPressed: revocando.contains(a.id)
                    ? null
                    : () => onRevocar(a.id),
                child: const Text('Revocar'),
              ),
            ),
        ],
      ),
    );
  }
}
