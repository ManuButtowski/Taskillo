import 'dart:math' as math;

import 'package:taskillo/features/completions/completion_notices_listener.dart';
import 'package:taskillo/features/social/invite_preview_dialog.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/breakpoints.dart';
import 'package:taskillo/shared/marca/taskillo_logo.dart';
import 'package:taskillo/shared/ui/app_icons.dart';

const _destinos = [
  (titulo: 'Calendario', icono: AppIcons.navCalendar),
  (titulo: 'Cuadrante', icono: AppIcons.navSchedule),
  (titulo: 'Grupos', icono: AppIcons.navGroups),
  (titulo: 'Social', icono: AppIcons.navSocial),
  (titulo: 'Perfil', icono: AppIcons.navProfile),
];

/// Armazón de la app con sesión (research R1 y R3): cinco destinos
/// (Calendario, Cuadrante, Grupos, Social y Perfil) con barra inferior en
/// compacto (< 600 dp) y raíl lateral con el logo arriba a partir de ahí. Cada
/// destino pinta su propia barra superior y conserva su estado al cambiar de
/// uno a otro.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  /// Mayor escala de letra con la que el nombre más largo cabe en una línea en
  /// su destino de la barra. Material ya la limita a 1,3, pero con cinco destinos
  /// a 320 o 360 dp eso parte "Calendario" y "Cuadrante". El lector de pantalla
  /// sigue leyendo la etiqueta completa.
  double _escalaDeEtiquetas(BuildContext context) {
    var estilo =
        NavigationBarTheme.of(context).labelTextStyle
            ?.resolve(const {WidgetState.selected}) ??
        Theme.of(context).textTheme.labelMedium!;
    if (MediaQuery.boldTextOf(context)) {
      estilo = estilo.copyWith(fontWeight: FontWeight.bold);
    }
    final pintor = TextPainter(textDirection: Directionality.of(context));
    var masAncha = 0.0;
    for (final d in _destinos) {
      pintor
        ..text = TextSpan(text: d.titulo, style: estilo)
        ..layout();
      masAncha = math.max(masAncha, pintor.width);
    }
    pintor.dispose();
    final hueco =
        (MediaQuery.sizeOf(context).width -
            MediaQuery.paddingOf(context).horizontal) /
        _destinos.length;
    // 1 dp de holgura por el redondeo del reparto.
    return math.min(1.3, (hueco - 1) / masAncha);
  }

  void _ir(int i) => navigationShell.goBranch(
    i,
    initialLocation: i == navigationShell.currentIndex,
  );

  @override
  Widget build(BuildContext context) {
    final actual = navigationShell.currentIndex;
    final conRail = windowClassOf(context) != WindowClass.compact;
    // Una invitación abierta por enlace se enseña aquí, ya con sesión.
    return PendingInviteListener(
      child: CompletionNoticesListener(
        child: Scaffold(
          body: Row(
            children: [
              if (conRail)
                NavigationRail(
                  key: const Key('nav-rail'),
                  selectedIndex: actual,
                  onDestinationSelected: _ir,
                  labelType: NavigationRailLabelType.all,
                  leading: const Padding(
                    padding: EdgeInsets.only(top: 8, bottom: 16),
                    child: TaskilloLogo(key: Key('nav-rail-logo'), size: 40),
                  ),
                  destinations: [
                    for (final d in _destinos)
                      NavigationRailDestination(
                        icon: _IconoDestino(d.icono),
                        selectedIcon: _IconoDestino(d.icono, relleno: true),
                        label: Text(d.titulo),
                      ),
                  ],
                ),
              Expanded(child: navigationShell),
            ],
          ),
          bottomNavigationBar: conRail
              ? null
              : MediaQuery.withClampedTextScaling(
                  maxScaleFactor: _escalaDeEtiquetas(context),
                  child: NavigationBar(
                    key: const Key('nav-bar'),
                    selectedIndex: actual,
                    onDestinationSelected: _ir,
                    destinations: [
                      for (final d in _destinos)
                        NavigationDestination(
                          icon: _IconoDestino(d.icono),
                          selectedIcon: _IconoDestino(d.icono, relleno: true),
                          label: d.titulo,
                        ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

/// Icono de un destino. El de Social lleva el número de solicitudes recibidas
/// (spec 008, T022) cuando lo social está encendido.
class _IconoDestino extends ConsumerWidget {
  const _IconoDestino(this.icono, {this.relleno = false});

  final IconData icono;
  final bool relleno;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final base = Icon(icono, fill: relleno ? 1 : 0);
    if (icono != AppIcons.navSocial) return base;
    final encendido = ref.watch(
      socialSessionProvider.select((s) => s?.enabled ?? false),
    );
    final n = encendido ? ref.watch(incomingRequestsCountProvider) : 0;
    return Badge(
      key: const Key('nav-social-insignia'),
      isLabelVisible: n > 0,
      label: Text(n > 99 ? '99+' : '$n'),
      child: base,
    );
  }
}
