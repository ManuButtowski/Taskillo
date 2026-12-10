import 'package:go_router/go_router.dart';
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

  void _ir(int i) =>
      navigationShell.goBranch(i, initialLocation: i == navigationShell.currentIndex);

  @override
  Widget build(BuildContext context) {
    final actual = navigationShell.currentIndex;
    final conRail = windowClassOf(context) != WindowClass.compact;
    return Scaffold(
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
                    icon: Icon(d.icono),
                    selectedIcon: Icon(d.icono, fill: 1),
                    label: Text(d.titulo),
                  ),
              ],
            ),
          Expanded(child: navigationShell),
        ],
      ),
      bottomNavigationBar: conRail
          ? null
          : NavigationBar(
              key: const Key('nav-bar'),
              selectedIndex: actual,
              onDestinationSelected: _ir,
              destinations: [
                for (final d in _destinos)
                  NavigationDestination(
                    icon: Icon(d.icono),
                    selectedIcon: Icon(d.icono, fill: 1),
                    label: d.titulo,
                  ),
              ],
            ),
    );
  }
}
