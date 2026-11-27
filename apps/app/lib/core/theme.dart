import 'package:material_ui/material_ui.dart';

const _semilla = Color(0xFF3F6FD8);

ThemeData temaClaro() => _tema(ColorScheme.fromSeed(seedColor: _semilla));

ThemeData temaOscuro() => _tema(
      ColorScheme.fromSeed(seedColor: _semilla, brightness: Brightness.dark),
    );

/// Tema Material 3. Todo botón mide al menos 48 dp de alto.
ThemeData _tema(ColorScheme esquema) {
  const minimo = Size(64, 48);
  return ThemeData(
    colorScheme: esquema,
    useMaterial3: true,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: minimo),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: minimo),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: minimo),
    ),
  );
}

/// Color de lo que no tiene grupo, o cuyo grupo no existe en local
/// (research.md R13).
const Color colorSinGrupo = Color(0xFF9CA3AF);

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
