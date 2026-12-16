// Sección "Amigos" del editor de grupo (spec 008, T021; research R5, R9).
//
// La privacidad del grupo se aplica al momento contra el servidor (no con "Guardar"): necesita
// conexión y el grupo ya subido. Sin confirmación, nada cambia y se avisa. El valor que se ve es
// el del grupo en la base local, que escribe la respuesta del servidor.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/social/classify.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/social/group_privacy.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/shared/ui/app_notice.dart';

class GroupFriendsSection extends ConsumerStatefulWidget {
  const GroupFriendsSection({super.key, required this.groupId});

  final String groupId;

  @override
  ConsumerState<GroupFriendsSection> createState() =>
      _GroupFriendsSectionState();
}

class _GroupFriendsSectionState extends ConsumerState<GroupFriendsSection> {
  var _guardando = false;
  String? _error;

  Future<void> _aplicar({bool? visible, PrivateScheduleMode? modo}) async {
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await ref
          .read(groupPrivacyRepositoryProvider)
          .update(
            widget.groupId,
            isVisibleToFriends: visible,
            privateScheduleMode: modo,
          );
    } on SocialException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final grupos = ref.watch(groupsProvider).value ?? const <LocalTaskGroup>[];
    LocalTaskGroup? g;
    for (final x in grupos) {
      if (x.id == widget.groupId) g = x;
    }
    final tema = Theme.of(context);
    final visible = g?.isVisibleToFriends ?? false;
    final modo = g?.privateScheduleMode == PrivateScheduleMode.hidden.value
        ? PrivateScheduleMode.hidden
        : PrivateScheduleMode.busy;
    final activo = g != null && !_guardando;
    return Column(
      key: const Key('grupo-amigos'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Semantics(
            header: true,
            child: Text('Amigos', style: tema.textTheme.titleSmall),
          ),
        ),
        Text(
          'Se aplica al momento y necesita conexión.',
          style: tema.textTheme.bodySmall?.copyWith(
            color: tema.colorScheme.onSurfaceVariant,
          ),
        ),
        SwitchListTile(
          key: const Key('grupo-visible-amigos'),
          contentPadding: EdgeInsets.zero,
          title: Text(
            'Visible para tus amigos',
            style: tema.textTheme.titleSmall,
          ),
          subtitle: Text(
            visible
                ? 'Ven el título y la hora de sus tareas.'
                : 'No ven el título de sus tareas.',
          ),
          value: visible,
          onChanged: activo ? (v) => _aplicar(visible: v) : null,
        ),
        if (!visible) ...[
          const SizedBox(height: 4),
          Text('Cómo se ven tus tareas', style: tema.textTheme.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<PrivateScheduleMode>(
            key: const Key('grupo-modo-privado'),
            segments: const [
              ButtonSegment(
                value: PrivateScheduleMode.busy,
                label: Text('Ocupado'),
              ),
              ButtonSegment(
                value: PrivateScheduleMode.hidden,
                label: Text('Ocultas'),
              ),
            ],
            selected: {modo},
            onSelectionChanged: activo ? (s) => _aplicar(modo: s.single) : null,
          ),
          const SizedBox(height: 6),
          Text(
            modo == PrivateScheduleMode.busy
                ? 'Aparecen como "Ocupado", sin título.'
                : 'No aparecen en tu cuadrante.',
            style: tema.textTheme.bodySmall?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 8),
          AppNotice(
            key: const Key('grupo-amigos-error'),
            kind: NoticeKind.error,
            message: _error!,
          ),
        ],
      ],
    );
  }
}
