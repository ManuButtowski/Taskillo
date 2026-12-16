import 'package:material_ui/material_ui.dart';

// Tokens de color medidos en las láminas de `specs/005-diseno-interfaz/mockups/`
// (research.md R5). Los contrastes mínimos (texto 4,5:1, componentes 3:1) los
// comprueba `test/core/theme_contrast_test.dart` en los dos temas (SC-006).

const _esquemaClaro = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF1565C0),
  onPrimary: Color(0xFFFFFFFF),
  primaryContainer: Color(0xFFDCEBFB),
  onPrimaryContainer: Color(0xFF0B3F7A),
  secondary: Color(0xFF475569),
  onSecondary: Color(0xFFFFFFFF),
  // Fondo del segmento elegido y del indicador de la barra de navegación.
  secondaryContainer: Color(0xFFDCEBFB),
  onSecondaryContainer: Color(0xFF0B3F7A),
  tertiary: Color(0xFF0F766E),
  onTertiary: Color(0xFFFFFFFF),
  tertiaryContainer: Color(0xFFCCFBF1),
  onTertiaryContainer: Color(0xFF134E4A),
  error: Color(0xFFC62828),
  onError: Color(0xFFFFFFFF),
  errorContainer: Color(0xFFFDECEC),
  onErrorContainer: Color(0xFF8A1C1C),
  surface: Color(0xFFFFFFFF),
  onSurface: Color(0xFF0F172A),
  onSurfaceVariant: Color(0xFF475569),
  surfaceContainerLowest: Color(0xFFFFFFFF),
  surfaceContainerLow: Color(0xFFF4F7FB),
  surfaceContainer: Color(0xFFEEF2F7),
  surfaceContainerHigh: Color(0xFFE8EDF4),
  surfaceContainerHighest: Color(0xFFE2E8F0),
  // Borde de campos y casillas (3:1); el suave es el de tarjetas y separadores.
  outline: Color(0xFF737E8F),
  outlineVariant: Color(0xFFE2E8F0),
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
  inverseSurface: Color(0xFF1E293B),
  onInverseSurface: Color(0xFFF1F5F9),
  inversePrimary: Color(0xFF90C2F9),
  surfaceTint: Color(0x00000000),
);

const _esquemaOscuro = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFF90C2F9),
  onPrimary: Color(0xFF0B2545),
  primaryContainer: Color(0xFF1E3A5F),
  onPrimaryContainer: Color(0xFFD6E8FC),
  secondary: Color(0xFFA7B4C6),
  onSecondary: Color(0xFF0F172A),
  secondaryContainer: Color(0xFF1E3A5F),
  onSecondaryContainer: Color(0xFFD6E8FC),
  tertiary: Color(0xFF5EEAD4),
  onTertiary: Color(0xFF042F2E),
  tertiaryContainer: Color(0xFF134E4A),
  onTertiaryContainer: Color(0xFFCCFBF1),
  error: Color(0xFFF28B82),
  onError: Color(0xFF5C1111),
  errorContainer: Color(0xFF3B1517),
  onErrorContainer: Color(0xFFFBD0CC),
  surface: Color(0xFF0F172A),
  onSurface: Color(0xFFE2E8F0),
  onSurfaceVariant: Color(0xFFA7B4C6),
  surfaceContainerLowest: Color(0xFF0A1120),
  surfaceContainerLow: Color(0xFF131D31),
  surfaceContainer: Color(0xFF1E293B),
  surfaceContainerHigh: Color(0xFF243247),
  surfaceContainerHighest: Color(0xFF334155),
  outline: Color(0xFF8291A8),
  outlineVariant: Color(0xFF334155),
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
  inverseSurface: Color(0xFFE2E8F0),
  onInverseSurface: Color(0xFF0F172A),
  inversePrimary: Color(0xFF1565C0),
  surfaceTint: Color(0x00000000),
);

const _tokensClaros = AppTokens(
  page: Color(0xFFF4F7FB),
  border: Color(0xFFE2E8F0),
  success: Color(0xFF2E7D32),
  successSoft: Color(0xFFE8F5E9),
  onSuccessSoft: Color(0xFF1B5E20),
  warning: Color(0xFFB26A00),
  warningText: Color(0xFF8A5300),
  warningSoft: Color(0xFFFFF4DC),
  onWarningSoft: Color(0xFF6B4200),
  info: Color(0xFF1565C0),
  infoSoft: Color(0xFFE3F0FC),
  onInfoSoft: Color(0xFF0D3C73),
  errorSoft: Color(0xFFFDECEC),
  onErrorSoft: Color(0xFF8A1C1C),
);

const _tokensOscuros = AppTokens(
  page: Color(0xFF0A1120),
  border: Color(0xFF334155),
  success: Color(0xFF81C784),
  successSoft: Color(0xFF11301A),
  onSuccessSoft: Color(0xFFB9E6BD),
  warning: Color(0xFFFFB74D),
  warningText: Color(0xFFFFB74D),
  warningSoft: Color(0xFF3A2A0B),
  onWarningSoft: Color(0xFFFFE0A8),
  info: Color(0xFF90C2F9),
  infoSoft: Color(0xFF12304F),
  onInfoSoft: Color(0xFFCFE4FB),
  errorSoft: Color(0xFF3B1517),
  onErrorSoft: Color(0xFFFBD0CC),
);

/// Familia declarada en `pubspec.yaml` (`assets/fonts/`).
const String fuenteApp = 'Roboto';

ThemeData temaClaro() => _tema(_esquemaClaro, _tokensClaros);

ThemeData temaOscuro() => _tema(_esquemaOscuro, _tokensOscuros);

/// Colores de Taskillo que no tiene `ColorScheme`: fondo de página (la zona
/// gris azulada del escritorio), borde suave y los avisos de éxito, aviso,
/// información y error, cada uno con su fondo suave y el texto que va encima.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.page,
    required this.border,
    required this.success,
    required this.successSoft,
    required this.onSuccessSoft,
    required this.warning,
    required this.warningText,
    required this.warningSoft,
    required this.onWarningSoft,
    required this.info,
    required this.infoSoft,
    required this.onInfoSoft,
    required this.errorSoft,
    required this.onErrorSoft,
  });

  final Color page;
  final Color border;
  final Color success;
  final Color successSoft;
  final Color onSuccessSoft;
  final Color warning;

  /// Texto ámbar sobre superficie, fondo de página o `warningSoft` (4,5:1):
  /// "Sin conexión" del indicador y la etiqueta "Sin subir". `warning` solo
  /// llega a 3:1 en claro y queda para iconos y bordes.
  final Color warningText;
  final Color warningSoft;
  final Color onWarningSoft;
  final Color info;
  final Color infoSoft;
  final Color onInfoSoft;
  final Color errorSoft;
  final Color onErrorSoft;

  @override
  AppTokens copyWith({
    Color? page,
    Color? border,
    Color? success,
    Color? successSoft,
    Color? onSuccessSoft,
    Color? warning,
    Color? warningText,
    Color? warningSoft,
    Color? onWarningSoft,
    Color? info,
    Color? infoSoft,
    Color? onInfoSoft,
    Color? errorSoft,
    Color? onErrorSoft,
  }) => AppTokens(
    page: page ?? this.page,
    border: border ?? this.border,
    success: success ?? this.success,
    successSoft: successSoft ?? this.successSoft,
    onSuccessSoft: onSuccessSoft ?? this.onSuccessSoft,
    warning: warning ?? this.warning,
    warningText: warningText ?? this.warningText,
    warningSoft: warningSoft ?? this.warningSoft,
    onWarningSoft: onWarningSoft ?? this.onWarningSoft,
    info: info ?? this.info,
    infoSoft: infoSoft ?? this.infoSoft,
    onInfoSoft: onInfoSoft ?? this.onInfoSoft,
    errorSoft: errorSoft ?? this.errorSoft,
    onErrorSoft: onErrorSoft ?? this.onErrorSoft,
  );

  @override
  AppTokens lerp(AppTokens? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppTokens(
      page: l(page, other.page),
      border: l(border, other.border),
      success: l(success, other.success),
      successSoft: l(successSoft, other.successSoft),
      onSuccessSoft: l(onSuccessSoft, other.onSuccessSoft),
      warning: l(warning, other.warning),
      warningText: l(warningText, other.warningText),
      warningSoft: l(warningSoft, other.warningSoft),
      onWarningSoft: l(onWarningSoft, other.onWarningSoft),
      info: l(info, other.info),
      infoSoft: l(infoSoft, other.infoSoft),
      onInfoSoft: l(onInfoSoft, other.onInfoSoft),
      errorSoft: l(errorSoft, other.errorSoft),
      onErrorSoft: l(onErrorSoft, other.onErrorSoft),
    );
  }
}

/// Acceso corto a los tokens: `context.tokens.warningSoft`. Sin tema de
/// Taskillo (algún test con `ThemeData()` a secas) cae en los del tema claro.
extension AppTokensContext on BuildContext {
  AppTokens get tokens {
    final tema = Theme.of(this);
    return tema.extension<AppTokens>() ??
        (tema.brightness == Brightness.dark ? _tokensOscuros : _tokensClaros);
  }
}

/// Barra de desplazamiento de toda la app: fina (6 dp, 10 al pasar el ratón),
/// separada 4 dp del borde para no pisar el borde ni las esquinas de tarjetas y
/// paneles, y con 8 dp de margen arriba y abajo para no rozar los botones que
/// quedan al pie. Las áreas que se desplazan dejan además un relleno a la
/// derecha donde el contenido llega hasta el borde.
ScrollbarThemeData temaBarraDeScroll(ColorScheme esquema) => ScrollbarThemeData(
  thickness: WidgetStateProperty.resolveWith(
    (e) => e.contains(WidgetState.hovered) || e.contains(WidgetState.dragged)
        ? 10
        : 6,
  ),
  radius: const Radius.circular(5),
  crossAxisMargin: 4,
  mainAxisMargin: 8,
  thumbColor: WidgetStateProperty.resolveWith(
    (e) => esquema.onSurfaceVariant.withValues(
      alpha: e.contains(WidgetState.hovered) || e.contains(WidgetState.dragged)
          ? 0.7
          : 0.45,
    ),
  ),
);

/// Tema Material 3. Todo botón mide al menos 48 dp de alto.
ThemeData _tema(ColorScheme esquema, AppTokens tokens) {
  const minimo = Size(64, 48);
  const pastilla = StadiumBorder();
  final campo = OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: BorderSide(color: esquema.outline),
  );
  return ThemeData(
    colorScheme: esquema,
    useMaterial3: true,
    // Roboto empaquetada (research R6): la misma letra en Windows y Android.
    fontFamily: fuenteApp,
    extensions: [tokens],
    scaffoldBackgroundColor: esquema.surface,
    // En Windows Flutter encoge por defecto casillas, chips e iconos a ~32 dp;
    // aquí todo control mide 48 dp de zona táctil, como en Android.
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: minimo, shape: pastilla),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(minimumSize: minimo, shape: pastilla),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: minimo,
        shape: pastilla,
        side: BorderSide(color: esquema.outline),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: minimo, shape: pastilla),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        minimumSize: minimo,
        shape: pastilla,
        side: BorderSide(color: esquema.outline),
        selectedBackgroundColor: esquema.secondaryContainer,
        selectedForegroundColor: esquema.onSecondaryContainer,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: esquema.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: tokens.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: campo,
      enabledBorder: campo,
      focusedBorder: campo.copyWith(
        borderSide: BorderSide(color: esquema.primary, width: 2),
      ),
      errorBorder: campo.copyWith(borderSide: BorderSide(color: esquema.error)),
      focusedErrorBorder: campo.copyWith(
        borderSide: BorderSide(color: esquema.error, width: 2),
      ),
      floatingLabelBehavior: FloatingLabelBehavior.auto,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: esquema.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: esquema.secondaryContainer,
      elevation: 0,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: tokens.page,
      indicatorColor: esquema.secondaryContainer,
      labelType: NavigationRailLabelType.all,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: esquema.surface,
      foregroundColor: esquema.onSurface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
    ),
    scrollbarTheme: temaBarraDeScroll(esquema),
    dividerTheme: DividerThemeData(color: tokens.border, space: 1),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: esquema.inverseSurface,
      contentTextStyle: TextStyle(color: esquema.onInverseSurface),
      actionTextColor: esquema.inversePrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: esquema.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: esquema.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: esquema.primaryContainer,
      foregroundColor: esquema.onPrimaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}

/// Color de lo que no tiene grupo, o cuyo grupo no existe en local
/// (research.md R13).
const Color colorSinGrupo = Color(0xFF6B7280);

/// Relación de contraste WCAG entre dos colores opacos (de 1 a 21).
double contrasteWcag(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final (mayor, menor) = la >= lb ? (la, lb) : (lb, la);
  return (mayor + 0.05) / (menor + 0.05);
}

/// Primer plano (negro o blanco) con mayor contraste real sobre [fondo].
/// Sustituye a `ThemeData.estimateBrightnessForColor`, que con colores medios
/// elige el blanco aunque el negro contraste más.
Color colorSobre(Color fondo) {
  const negro = Color(0xFF000000);
  const blanco = Color(0xFFFFFFFF);
  return contrasteWcag(negro, fondo) >= contrasteWcag(blanco, fondo)
      ? negro
      : blanco;
}
