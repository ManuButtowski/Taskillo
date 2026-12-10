import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/shared/ui/app_icons.dart';

void main() {
  test('los iconos de la interfaz son de Material Symbols Rounded', () {
    for (final icono in [
      AppIcons.today,
      AppIcons.check,
      AppIcons.synced,
      AppIcons.syncing,
      AppIcons.offline,
      AppIcons.syncError,
      AppIcons.error,
      AppIcons.warning,
      AppIcons.success,
      AppIcons.info,
      AppIcons.empty,
    ]) {
      expect(icono.fontFamily, 'MaterialSymbolsRounded');
      expect(icono.fontPackage, 'material_symbols_icons');
    }
  });
}
