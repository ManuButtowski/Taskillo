import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/groups/catalogo.dart';
import 'package:taskillo/shared/marca/taskillo_logo.dart';
import 'package:taskillo/shared/ui/app_notice.dart';
import 'package:taskillo/shared/ui/empty_state.dart';
import 'package:taskillo/shared/ui/group_chip.dart';
import 'package:taskillo/shared/ui/initials_avatar.dart';
import 'package:taskillo/shared/ui/section_header.dart';
import 'package:taskillo/shared/ui/top_bar.dart';

Future<void> _montar(
  WidgetTester tester,
  Widget hijo, {
  ThemeData? tema,
  double escala = 1,
  double ancho = 360,
}) async {
  tester.view.physicalSize = Size(ancho, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: tema ?? temaClaro(),
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(ancho, 800),
          textScaler: TextScaler.linear(escala),
        ),
        child: Scaffold(body: hijo),
      ),
    ),
  );
}

LocalTaskGroup _grupo(String hex, {String? icono = 'work'}) => LocalTaskGroup(
  isVisibleToFriends: false,
  privateScheduleMode: 'BUSY',
  id: 'g',
  name: 'Trabajo',
  colorHex: hex,
  icon: icono,
  sortOrder: 0,
  isVisibleInWidget: true,
);

void main() {
  group('GroupChip', () {
    for (final (nombre, tema) in [
      ('claro', temaClaro()),
      ('oscuro', temaOscuro()),
    ]) {
      test(
        'texto a 4,5:1 sobre su fondo con los 12 colores (tema $nombre)',
        () {
          for (final hex in [...paletaGrupos, null]) {
            final color = colorDeGrupo(
              hex == null ? null : _grupo(hex),
              brillo: tema.brightness,
            );
            final (fondo, texto) = GroupChip.colors(color, tema.colorScheme);
            expect(
              contrasteWcag(texto, fondo),
              greaterThanOrEqualTo(4.5),
              reason: '$hex en el tema $nombre',
            );
          }
        },
      );
    }

    testWidgets('con grupo: icono y nombre; se anuncia como grupo', (
      tester,
    ) async {
      final semantica = tester.ensureSemantics();
      await _montar(
        tester,
        Center(
          child: GroupChip.ofGroup(
            _grupo('#2F6FEB'),
            brightness: Brightness.light,
          ),
        ),
      );
      expect(find.text('Trabajo'), findsOneWidget);
      expect(find.byIcon(catalogoIconos['work']!), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(GroupChip)),
        matchesSemantics(label: 'Grupo Trabajo'),
      );
      semantica.dispose();
    });

    testWidgets('sin grupo: neutro y sin icono', (tester) async {
      await _montar(
        tester,
        Center(child: GroupChip.ofGroup(null, brightness: Brightness.light)),
      );
      final chip = tester.widget<GroupChip>(find.byType(GroupChip));
      expect(chip.color, colorSinGrupo);
      expect(chip.name, 'Sin grupo');
      expect(find.byType(Icon), findsNothing);
    });

    testWidgets('sin icono (o clave desconocida): solo el nombre', (
      tester,
    ) async {
      await _montar(
        tester,
        Center(
          child: GroupChip.ofGroup(
            _grupo('#168F3F', icono: 'no_existe'),
            brightness: Brightness.light,
          ),
        ),
      );
      expect(find.byType(Icon), findsNothing);
      expect(find.text('Trabajo'), findsOneWidget);
    });
  });

  group('AppNotice', () {
    testWidgets('los cuatro tipos usan su fondo suave y se anuncian', (
      tester,
    ) async {
      final t = temaClaro().extension<AppTokens>()!;
      final fondos = {
        NoticeKind.error: t.errorSoft,
        NoticeKind.warning: t.warningSoft,
        NoticeKind.success: t.successSoft,
        NoticeKind.info: t.infoSoft,
      };
      for (final MapEntry(key: tipo, value: fondo) in fondos.entries) {
        await _montar(tester, AppNotice(kind: tipo, message: 'Mensaje'));
        final caja = tester.widget<DecoratedBox>(
          find
              .descendant(
                of: find.byType(AppNotice),
                matching: find.byType(DecoratedBox),
              )
              .first,
        );
        expect(
          (caja.decoration as BoxDecoration).color,
          fondo,
          reason: '$tipo',
        );
        final sem = tester.widget<Semantics>(
          find
              .descendant(
                of: find.byType(AppNotice),
                matching: find.byType(Semantics),
              )
              .first,
        );
        expect(sem.properties.liveRegion, isTrue);
      }
    });

    testWidgets('título, mensaje y acción', (tester) async {
      var pulsado = false;
      await _montar(
        tester,
        AppNotice(
          kind: NoticeKind.warning,
          title: 'Sin conexión · 2 cambios pendientes.',
          message: 'Puedes seguir usando Taskillo.',
          actionLabel: 'Reintentar',
          onAction: () => pulsado = true,
        ),
      );
      expect(find.text('Sin conexión · 2 cambios pendientes.'), findsOneWidget);
      await tester.tap(find.text('Reintentar'));
      expect(pulsado, isTrue);
    });
  });

  testWidgets('EmptyState: título como encabezado, texto y acción', (
    tester,
  ) async {
    await _montar(
      tester,
      EmptyState(
        title: 'Día libre',
        message: 'No tienes nada para hoy.',
        action: FilledButton(
          onPressed: () {},
          child: const Text('Nueva tarea'),
        ),
      ),
    );
    expect(find.text('Día libre'), findsOneWidget);
    expect(find.text('No tienes nada para hoy.'), findsOneWidget);
    expect(find.text('Nueva tarea'), findsOneWidget);
  });

  testWidgets('SectionHeader: en mayúsculas y leído como encabezado', (
    tester,
  ) async {
    final semantica = tester.ensureSemantics();
    await _montar(
      tester,
      const SectionHeader('Hoy · miércoles 9 de diciembre'),
    );
    expect(find.text('HOY · MIÉRCOLES 9 DE DICIEMBRE'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Hoy · miércoles 9 de diciembre'),
      findsOneWidget,
    );
    semantica.dispose();
  });

  group('TopBar', () {
    testWidgets('título, logo, "Hoy" e indicador', (tester) async {
      var hoy = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: temaClaro(),
          home: Scaffold(
            appBar: TopBar(
              title: 'Calendario',
              showLogo: true,
              onToday: () => hoy++,
              sync: const Icon(Icons.cloud_done, key: Key('sync')),
            ),
          ),
        ),
      );
      expect(find.text('Calendario'), findsOneWidget);
      expect(find.byType(TaskilloLogo), findsOneWidget);
      expect(find.byKey(const Key('sync')), findsOneWidget);
      await tester.tap(find.text('Hoy'));
      expect(hoy, 1);
      expect(
        tester.getSize(find.widgetWithText(OutlinedButton, 'Hoy')).height,
        greaterThanOrEqualTo(48),
      );
    });

    testWidgets('sin logo ni "Hoy"', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: temaClaro(),
          home: const Scaffold(appBar: TopBar(title: 'Grupos')),
        ),
      );
      expect(find.byType(TaskilloLogo), findsNothing);
      expect(find.text('Hoy'), findsNothing);
    });
  });

  group('InitialsAvatar', () {
    test('iniciales de las dos primeras palabras', () {
      expect(InitialsAvatar.initialsOf('Manuel García López'), 'MG');
      expect(InitialsAvatar.initialsOf('  ana  '), 'A');
      expect(InitialsAvatar.initialsOf('Óscar díaz'), 'ÓD');
      expect(InitialsAvatar.initialsOf(''), '?');
    });

    testWidgets('texto blanco sobre un color dado si llega a 3:1', (
      tester,
    ) async {
      await _montar(
        tester,
        const InitialsAvatar('Manuel García', color: Color(0xFF2F6FEB)),
      );
      final texto = tester.widget<Text>(find.text('MG'));
      expect(texto.style!.color, const Color(0xFFFFFFFF));
      expect(
        contrasteWcag(texto.style!.color!, const Color(0xFF2F6FEB)),
        greaterThanOrEqualTo(3),
      );
    });
  });

  testWidgets('textos al 130 % sin desbordar en 360 dp', (tester) async {
    await _montar(
      tester,
      escala: 1.3,
      ListView(
        children: [
          const SectionHeader('Hoy · miércoles 9 de diciembre de 2026'),
          AppNotice(
            kind: NoticeKind.warning,
            title: 'Sin conexión · 2 cambios pendientes.',
            message: 'Puedes seguir usando Taskillo; se sincroniza al volver la red.',
            actionLabel: 'Reintentar',
            onAction: () {},
          ),
          Row(
            children: [
              Flexible(
                child: GroupChip.ofGroup(
                  LocalTaskGroup(
                    isVisibleToFriends: false,
                    privateScheduleMode: 'BUSY',
                    id: 'g',
                    name: 'Un grupo con un nombre larguísimo de verdad',
                    colorHex: '#8B5CF6',
                    icon: 'school',
                    sortOrder: 0,
                    isVisibleInWidget: true,
                  ),
                  brightness: Brightness.light,
                ),
              ),
            ],
          ),
          const EmptyState(
            title: 'Todavía no tienes plantillas',
            message:
                'Las tareas que se repiten aparecerán aquí para editarlas.',
          ),
          const InitialsAvatar('Manuel García'),
        ],
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('TopBar al 130 % sin desbordar en 360 dp', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: temaClaro(),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 800),
            textScaler: TextScaler.linear(1.3),
          ),
          child: Scaffold(
            appBar: TopBar(
              title: 'Calendario',
              showLogo: true,
              onToday: () {},
              sync: const Icon(Icons.cloud_done),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
