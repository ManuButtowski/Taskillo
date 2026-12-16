import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';

/// Guardia de SC-006 (research.md R5): cualquier cambio de tokens que baje un
/// contraste por debajo de WCAG AA rompe este test, en claro y en oscuro.
/// Texto >= 4,5:1; bordes de campo e indicadores >= 3:1.
void main() {
  barraDeScrollGlobal();
  for (final (nombre, tema) in [
    ('claro', temaClaro()),
    ('oscuro', temaOscuro()),
  ]) {
    group('tema $nombre', () {
      final e = tema.colorScheme;
      final t = tema.extension<AppTokens>()!;

      void texto(Color primerPlano, Color fondo, String que) => expect(
        contrasteWcag(primerPlano, fondo),
        greaterThanOrEqualTo(4.5),
        reason: '$que (tema $nombre)',
      );
      void componente(Color primerPlano, Color fondo, String que) => expect(
        contrasteWcag(primerPlano, fondo),
        greaterThanOrEqualTo(3.0),
        reason: '$que (tema $nombre)',
      );

      final fondos = {
        'superficie': e.surface,
        'fondo de página': t.page,
        'contenedor más bajo': e.surfaceContainerLowest,
        'contenedor bajo': e.surfaceContainerLow,
        'contenedor': e.surfaceContainer,
        'contenedor alto': e.surfaceContainerHigh,
        'contenedor más alto': e.surfaceContainerHighest,
      };

      test('texto principal y secundario sobre fondo y superficies', () {
        fondos.forEach((n, f) {
          texto(e.onSurface, f, 'texto sobre $n');
          texto(e.onSurfaceVariant, f, 'texto secundario sobre $n');
        });
        expect(tema.scaffoldBackgroundColor, e.surface);
      });

      test('botones, enlaces y errores', () {
        texto(e.onPrimary, e.primary, 'texto de botón relleno');
        texto(e.primary, e.surface, 'enlace sobre superficie');
        texto(e.primary, t.page, 'enlace sobre fondo de página');
        texto(e.onPrimaryContainer, e.primaryContainer, 'botón flotante');
        texto(
          e.onSecondaryContainer,
          e.secondaryContainer,
          'segmento elegido e indicador de navegación',
        );
        texto(e.onSecondary, e.secondary, 'secundario');
        texto(e.onTertiary, e.tertiary, 'terciario');
        texto(e.onTertiaryContainer, e.tertiaryContainer, 'terciario suave');
        texto(e.onError, e.error, 'botón de error');
        texto(e.error, e.surface, 'texto de error en un campo');
        texto(e.onErrorContainer, e.errorContainer, 'contenedor de error');
      });

      test('SnackBar oscuro con acción', () {
        texto(e.onInverseSurface, e.inverseSurface, 'texto del SnackBar');
        texto(e.inversePrimary, e.inverseSurface, 'acción del SnackBar');
      });

      test('avisos: texto sobre su fondo suave e icono a 3:1', () {
        for (final (n, fondo, sobre, icono) in [
          ('éxito', t.successSoft, t.onSuccessSoft, t.success),
          ('aviso', t.warningSoft, t.onWarningSoft, t.warning),
          ('información', t.infoSoft, t.onInfoSoft, t.info),
          ('error', t.errorSoft, t.onErrorSoft, e.error),
        ]) {
          texto(sobre, fondo, 'texto del aviso de $n');
          componente(icono, fondo, 'icono del aviso de $n');
        }
      });

      // Guardia del hallazgo 2 del QA del bloque 2 (regla repetida de
      // contraste): todo token que se pinte como texto se prueba como texto
      // (4,5:1), no solo como componente. `warning` no va aquí: es solo para
      // iconos y bordes; su texto es `warningText`.
      test('tokens usados como texto: 4,5:1 sobre superficie y fondo', () {
        for (final (n, color) in [
          ('éxito', t.success),
          ('aviso', t.warningText),
          ('error', e.error),
          ('información', t.info),
          ('secundario', e.onSurfaceVariant),
        ]) {
          for (final (nf, fondo) in [
            ('superficie', e.surface),
            ('fondo de página', t.page),
          ]) {
            texto(color, fondo, 'texto de $n sobre $nf');
          }
        }
        // Etiqueta "Sin subir" sobre el fondo suave de aviso (T011).
        texto(t.warningText, t.warningSoft, 'texto de aviso sobre su fondo');
      });

      test('bordes de campo e indicadores', () {
        for (final f in [e.surface, t.page]) {
          componente(e.outline, f, 'borde de campo');
          componente(e.primary, f, 'borde de campo con foco');
          componente(e.error, f, 'borde de campo con error');
          componente(t.success, f, 'indicador de sincronizado');
          componente(t.warning, f, 'indicador de pendiente');
        }
      });

      test('formas: pastillas, tarjetas, diálogos y hojas', () {
        expect(
          tema.filledButtonTheme.style!.shape!.resolve({}),
          isA<StadiumBorder>(),
        );
        expect(
          tema.segmentedButtonTheme.style!.shape!.resolve({}),
          isA<StadiumBorder>(),
        );
        expect(tema.inputDecorationTheme.border, isA<OutlineInputBorder>());
        final tarjeta = tema.cardTheme.shape! as RoundedRectangleBorder;
        expect(tarjeta.borderRadius, BorderRadius.circular(16));
        final dialogo = tema.dialogTheme.shape! as RoundedRectangleBorder;
        expect(dialogo.borderRadius, BorderRadius.circular(28));
        expect(tema.bottomSheetTheme.shape, isNotNull);
        expect(tema.snackBarTheme.backgroundColor, e.inverseSurface);
      });

      test('mínimos de 48 dp', () {
        for (final estilo in [
          tema.filledButtonTheme.style!,
          tema.outlinedButtonTheme.style!,
          tema.textButtonTheme.style!,
          tema.segmentedButtonTheme.style!,
        ]) {
          expect(estilo.minimumSize!.resolve({})!.height, 48);
        }
        expect(tema.materialTapTargetSize, MaterialTapTargetSize.padded);
      });
    });
  }
}

/// Guardia de la barra de scroll global (no se configura pantalla a pantalla).
void barraDeScrollGlobal() {
  for (final (nombre, tema) in [
    ('claro', temaClaro()),
    ('oscuro', temaOscuro()),
  ]) {
    test(
      'la barra de scroll del tema $nombre es fina y está separada del borde',
      () {
        final b = tema.scrollbarTheme;
        expect(b.thickness!.resolve({}), 6);
        expect(b.thickness!.resolve({WidgetState.hovered}), 10);
        expect(b.crossAxisMargin, greaterThanOrEqualTo(4));
        expect(b.mainAxisMargin, greaterThanOrEqualTo(8));
        expect(b.radius, isNotNull);
      },
    );
  }
}
