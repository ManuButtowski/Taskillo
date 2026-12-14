import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/auth_providers.dart';

const _clave = 'theme_mode';

/// Tema elegido en Perfil: el del sistema (por defecto), claro u oscuro. Es un
/// ajuste de este dispositivo: se guarda en local, no se sincroniza y se
/// conserva al cerrar sesión.
class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final guardado = ref.watch(sharedPreferencesProvider).getString(_clave);
    return ThemeMode.values.asNameMap()[guardado] ?? ThemeMode.system;
  }

  Future<void> elegir(ThemeMode modo) async {
    state = modo;
    await ref.read(sharedPreferencesProvider).setString(_clave, modo.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);
