@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/app_notice.dart';
import 'package:taskillo/shared/ui/empty_state.dart';
import 'package:taskillo/shared/ui/group_chip.dart';
import 'package:taskillo/shared/ui/initials_avatar.dart';
import 'package:taskillo/shared/ui/section_header.dart';
import 'package:taskillo/shared/ui/top_bar.dart';

/// Muestrario de los componentes compartidos (T005) en claro y oscuro.
/// Referencias generadas en Linux con `scripts/goldens.sh`.
void main() {
  for (final (nombre, tema) in [
    ('claro', temaClaro()),
    ('oscuro', temaOscuro()),
  ]) {
    testWidgets('componentes en el tema $nombre', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: tema,
          home: Scaffold(
            appBar: TopBar(
              title: 'Calendario',
              showLogo: true,
              onToday: () {},
              sync: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Icon(
                  AppIcons.synced,
                  color: tema.extension<AppTokens>()!.success,
                ),
              ),
            ),
            body: _Muestrario(brillo: tema.brightness),
          ),
        ),
      );
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('referencias/componentes_$nombre.png'),
      );
    });
  }
}

LocalTaskGroup _g(String nombre, String color, String? icono) => LocalTaskGroup(
  isVisibleToFriends: false,
  privateScheduleMode: 'BUSY',
  id: nombre,
  name: nombre,
  colorHex: color,
  icon: icono,
  sortOrder: 0,
  isVisibleInWidget: true,
);

class _Muestrario extends StatelessWidget {
  const _Muestrario({required this.brillo});

  final Brightness brillo;

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        const SectionHeader('Hoy · miércoles 9 de diciembre'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              GroupChip.ofGroup(
                _g('Trabajo', '#2F6FEB', 'work'),
                brightness: brillo,
              ),
              GroupChip.ofGroup(
                _g('Gimnasio', '#EA580C', 'fitness_center'),
                brightness: brillo,
              ),
              GroupChip.ofGroup(
                _g('Casa', '#168F3F', 'home'),
                brightness: brillo,
              ),
              GroupChip.ofGroup(
                _g('Estudios', '#8B5CF6', 'school'),
                brightness: brillo,
              ),
              GroupChip.ofGroup(
                _g('Ámbar', '#BA7D03', null),
                brightness: brillo,
              ),
              GroupChip.ofGroup(null, brightness: brillo),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              const AppNotice(
                kind: NoticeKind.warning,
                title: 'Sin conexión · 2 cambios pendientes.',
                message: 'Puedes seguir usando Taskillo; se sincroniza al volver la red.',
              ),
              const SizedBox(height: 8),
              AppNotice(
                kind: NoticeKind.error,
                message: 'No se pudo conectar con el servidor.',
                actionLabel: 'Reintentar',
                onAction: () {},
              ),
              const SizedBox(height: 8),
              const AppNotice(
                kind: NoticeKind.success,
                message: 'Contraseña cambiada.',
              ),
              const SizedBox(height: 8),
              const AppNotice(
                kind: NoticeKind.info,
                message: 'Si el correo es correcto, recibirás un código de 8 caracteres.',
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Row(
            children: [
              InitialsAvatar('Manuel García'),
              SizedBox(width: 8),
              InitialsAvatar('Ana', color: Color(0xFF0D9488)),
            ],
          ),
        ),
        const EmptyState(
          title: 'Día libre',
          message: 'No tienes nada para hoy.',
        ),
      ],
    );
  }
}
