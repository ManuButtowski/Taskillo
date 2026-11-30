import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/sync/sync_indicator.dart';

/// Ancho a partir del cual la navegación pasa de barra inferior a raíl lateral.
const anchoDeRail = 600.0;

const _destinos = [
  (titulo: 'Hoy', icono: Icons.today_outlined, seleccionado: Icons.today),
  (
    titulo: 'Cuadrante',
    icono: Icons.view_timeline_outlined,
    seleccionado: Icons.view_timeline,
  ),
  (
    titulo: 'Calendario',
    icono: Icons.calendar_month_outlined,
    seleccionado: Icons.calendar_month,
  ),
];

/// Armazón de la app con sesión (research R1): tres destinos (Hoy, Cuadrante y
/// Calendario) con barra inferior por debajo de [anchoDeRail] y raíl lateral a
/// partir de ahí. El menú de la barra superior abre "Sin fecha", Grupos y Perfil.
/// Cada destino conserva su estado al cambiar de uno a otro.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _ir(int i) =>
      navigationShell.goBranch(i, initialLocation: i == navigationShell.currentIndex);

  @override
  Widget build(BuildContext context) {
    final actual = navigationShell.currentIndex;
    final ancho = MediaQuery.sizeOf(context).width;
    final conRail = ancho >= anchoDeRail;
    return Scaffold(
      appBar: AppBar(
        title: Text(_destinos[actual].titulo),
        actions: [
          const SyncIndicator(),
          PopupMenuButton<String>(
            key: const Key('menu-principal'),
            tooltip: 'Más opciones',
            onSelected: (ruta) => context.push(ruta),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: '/sin-fecha',
                child: ListTile(
                  leading: Icon(Icons.inbox_outlined),
                  title: Text('Sin fecha'),
                ),
              ),
              PopupMenuItem(
                value: '/grupos',
                child: ListTile(
                  leading: Icon(Icons.folder_outlined),
                  title: Text('Grupos'),
                ),
              ),
              PopupMenuItem(
                value: '/perfil',
                child: ListTile(
                  leading: Icon(Icons.account_circle_outlined),
                  title: Text('Perfil'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: Row(
        children: [
          if (conRail)
            NavigationRail(
              key: const Key('nav-rail'),
              selectedIndex: actual,
              onDestinationSelected: _ir,
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final d in _destinos)
                  NavigationRailDestination(
                    icon: Icon(d.icono),
                    selectedIcon: Icon(d.seleccionado),
                    label: Text(d.titulo),
                  ),
              ],
            ),
          if (conRail) const VerticalDivider(width: 1),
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
                    selectedIcon: Icon(d.seleccionado),
                    label: d.titulo,
                  ),
              ],
            ),
    );
  }
}
