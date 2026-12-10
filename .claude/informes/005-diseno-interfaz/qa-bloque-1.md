# QA 005-diseno-interfaz · bloque 1 · 2026-12-10

**Resultado:** PASS

Alcance: T001 a T005 (commits cf2a916, 0449a22, cf6e5e7, dd33a3f y 02a84d4 en la rama
`005-diseno-interfaz`). Criterios: los de cada tarea en `tasks.md`, FR-001 a FR-003, FR-025,
FR-026, SC-006 y research R5 a R8 y R16.

## Tests ejecutados

- `flutter analyze` (apps/app): **sin incidencias** ("No issues found!").
- `flutter test --exclude-tags golden` (Windows, batería completa de la app): **961 aprobados, 0
  fallidos** ("All tests passed!").
- `scripts/goldens.sh --check` (Docker, imagen local `taskillo-goldens:3.50.1`, Ubuntu 24.04 +
  Flutter 3.50.1): **5 goldens aprobados, 0 fallidos** (tema claro y oscuro, componentes claro y
  oscuro, logo). Sin ficheros modificados después de la ejecución.
- `flutter build windows --release`: compila; se usó para medir el peso de las fuentes (ver
  abajo). La carpeta `build/` está ignorada.
- `pnpm typecheck`: no se ejecutó; el bloque no toca `apps/api` ni `packages/` (diff vacío,
  ver FR-026).
- CI del PR: **no comprobable** (rama sin subir). Queda como condición.

## Criterios de aceptación

- [x] T001 / R5 / FR-002: `ColorScheme` explícito claro y oscuro (sin `fromSeed`), `AppTokens`
  con fondo de página, borde y éxito/aviso/información/error con sus fondos suaves; pastillas en
  botones y `SegmentedButton`, tarjetas con borde de 16, `OutlineInputBorder` con etiqueta
  flotante, `NavigationBar`/`NavigationRail`, `SnackBar` oscuro con acción, diálogos 28 y hojas
  28; se conservan `colorSinGrupo`, `contrasteWcag`, `colorSobre` y los 48 dp. Comparado con la
  lámina 6: tonos coherentes.
- [x] T001 / SC-006: `test/core/theme_contrast_test.dart` comprueba en claro y oscuro texto
  principal y secundario >= 4,5:1 sobre las siete superficies y el fondo de página, botones,
  enlaces, error, SnackBar, avisos sobre su fondo suave (texto 4,5:1 e icono 3:1) y bordes de
  campo/indicadores >= 3:1. En verde. Guardia anotado en `reglas-de-errores.md`.
- [x] T002 / R6 / R16: Roboto empaquetada con `LICENSE` (Apache 2.0) y `fontFamily` en el tema;
  `flutter_test_config.dart` carga las fuentes del `FontManifest.json`; `scripts/goldens.sh`
  con `--check` y por fichero; golden `tema_golden_test.dart`; documentado en `CLAUDE.md` y en
  `reglas-de-errores.md`. Desviación del peso 600: ver hallazgo 1.
- [x] T003 / R7 / FR-001: `assets/marca/logo.svg` es copia byte a byte del original (lo
  comprueba un test). `TaskilloLogo` con `CustomPainter`: T con trazo 4,5, uniones redondeadas y
  recortada con `BlendMode.dstOut` por la marca engordada 8,5; marca rellena; degradado
  `#5BB8F0` -> `#2C82DC` con los puntos del SVG; semántica "Taskillo" como imagen; variante
  monocroma. Golden a 48 y 128 px comparado a ojo con `marca/logo-transparente.png`: misma
  forma, mismo corte de las patas de la T y mismo degradado.
- [x] T003 / FR-026: los 20 iconos de `catalogo.dart` pasan a `Symbols.*_rounded` con las
  mismas claves y en el mismo orden (`catalogo_test.dart` lo fija y comprueba la familia
  `MaterialSymbolsRounded`). `git diff origin/main` de `packages/contrato`, `apps/api`,
  `database.dart`, `domain/occurrences`, `sync_engine.dart` y `sync_scheduler.dart`: **vacío**.
- [x] T004 / FR-001 (parte de icono): `flutter_launcher_icons` como `dev_dependency`, configurado
  con los PNG de la marca; `mipmap-*` regenerados (cuadrado sobre `#0B121F`), adaptativo con
  fondo `#0B121F` y primer plano con 22 % de margen (el logo cabe en el círculo seguro de
  66 dp, comprobado sobre `drawable-xxxhdpi/ic_launcher_foreground.png`), `app_icon.ico` desde
  el redondeado. `ic_stat_notificacion.xml` con los trazados del logo e
  `icono_notificacion_test.dart` en verde.
- [ ] T004, evidencia: falta la captura del icono en Windows y en el emulador (la tarea la pide
  en el informe de QA). No es un fallo del código: queda como condición para T033/T037 (ver
  condiciones). Hallazgo 2 sobre el ICO.
- [x] T005 / R8 / FR-003: `GroupChip`, `AppNotice` (cuatro tipos), `EmptyState`,
  `SectionHeader`, `TopBar` e `InitialsAvatar` en `lib/shared/ui/`, con widget tests: contraste
  AA de `GroupChip` con los 12 colores y "sin grupo" en claro y oscuro, sin grupo neutro y sin
  icono, clave desconocida sin icono, textos al 130 % a 360 dp sin desbordar, `TopBar` al 130 %
  sin desbordar, "Hoy" con 48 dp. Golden del muestrario en claro y oscuro (revisados: legibles y
  fieles a las láminas 1, 6 y 10).
- [x] FR-025 (en lo que toca al bloque): etiquetas semánticas (logo, chip "Grupo X", aviso como
  `liveRegion`, encabezados `header`), "Hoy" y la acción del aviso con zona táctil >= 48 dp por
  el tema; textos en español.

## Desviaciones declaradas por Desarrollo

1. **Imagen Docker propia** (`scripts/goldens.Dockerfile`, Ubuntu 24.04 + Flutter 3.50.1 por
   `git clone --branch 3.50.1`). La CI usa `ubuntu-24.04` y `subosito/flutter-action` con
   `flutter-version: "3.50.1"`, canal estable, y ejecuta `flutter test` sin excluir etiquetas,
   así que compara los goldens con la misma versión y el mismo motor en Linux. El test carga las
   fuentes explícitamente, de modo que no depende de las fuentes del sistema. Riesgo bajo; solo
   el primer PR lo confirma (condición 1). **Aceptada.**
2. **Roboto sin 600.** Ningún estilo del tema ni de los componentes del bloque usa `w600`; sí lo
   usan dos sitios anteriores al bloque (`day_timeline.dart:310` y `:360`), que se pintarán con
   la Bold (700). Ver hallazgo 1. **Aceptada con nota.**
3. **`clip-path` en el icono de notificación.** Comprobada la geometría: las dos rectas del
   recorte son paralelas a los brazos de la marca a 4,25 (la mitad del trazo de 8,5) y se cortan
   en (45,121; 64,686); en la zona de las patas de la T (y de 39,5 a 70) la máscara del SVG y el
   recorte coinciden, porque el borde inferior de la marca engordada queda por debajo de y = 70.
   Mismo resultado que la máscara. **Aceptada.**
4. **`flutter_test_config.dart` carga fuentes reales en todos los tests.** Carga Roboto,
   `MaterialIcons` y Symbols Rounded (salta Outlined y Sharp). La batería completa tarda unos
   50 s y sigue en verde (961), así que el cambio de métricas de Ahem a Roboto no rompió ningún
   test. **Aceptada.**

## Licencias, peso, secretos y commits

- Licencias: Roboto, Apache 2.0 (`assets/fonts/LICENSE`); `material_symbols_icons` 4.2960.0,
  Apache 2.0; `flutter_launcher_icons` 0.14.4, MIT (solo desarrollo). Todo gratuito; sin
  dependencias de pago.
- Peso en el repositorio: unos 1,2 MB (Roboto 514 KB, PNG de la marca 660 KB, ICO, goldens
  unos 180 KB). Los PNG de `assets/marca/` no están declarados como `assets` en `pubspec.yaml`,
  así que no entran en la app.
- Peso en la app (Windows release medido): Roboto 514 KB; Material Symbols tras la poda de
  iconos 68 KB (Rounded) + 2 KB por cada estilo sin usar. En modo debug (APK de la CI) van las
  tres fuentes completas (unos 34 MB), lo que no afecta a lo que se distribuye.
- Secretos: el diff del bloque no contiene contraseñas, claves, URL de base de datos ni `.env`.
  `.claude/settings.json` no está en ningún commit del bloque (sigue modificado sin subir).
- Commits: ninguno lleva `Co-Authored-By` ni líneas de atribución.

## Hallazgos

1. **[leve]** T002 pedía Roboto 400/500/600/700 y solo hay 400/500/700; dos estilos existentes
   (`lib/features/schedule/day_timeline.dart:310` y `:360`) piden `FontWeight.w600` y se
   pintarán en Bold. No está anotado en `.claude/informes/005-diseno-interfaz/diferencias.md`
   (el fichero aún no existe).
   - Reproducir: `grep -rn "w600" apps/app/lib`; `pubspec.yaml`, sección `fonts`.
   - Esperado: o Roboto SemiBold con su peso 600, o ningún `w600` y la diferencia anotada.
     Obtenido: `w600` cae en 700 sin dejar constancia.
   - Corrige: T017 (rediseño de `day_timeline.dart`), que debe usar 500 o 700, o añadir
     `Roboto-SemiBold.ttf` (Apache 2.0) con `weight: 600`; anotar la decisión en
     `diferencias.md`.
2. **[leve]** `windows/runner/resources/app_icon.ico` tiene una sola imagen de 256 px (PNG).
   Windows la reduce para 16, 24, 32 y 48 px (barra de título, barra de tareas, explorador), con
   peor nitidez que un ICO con varios tamaños; el anterior tenía varios.
   - Reproducir: leer la cabecera del ICO (1 entrada, 256 × 256, 11 108 bytes).
   - Esperado: ICO con 16/24/32/48/256. Obtenido: solo 256.
   - Corrige: T004 (o T033 si al comparar en Windows se ve borroso): generar el ICO con varios
     tamaños desde `icono-app-redondeado.png`; valorar al hacer la captura de la condición 2.
3. **[leve]** `apps/app/test/goldens/failures/` no está en `.gitignore`. Un golden que falle al
   ejecutarlo fuera de Docker deja ahí PNG que se pueden subir por error.
   - Reproducir: `git check-ignore -v apps/app/test/goldens/failures/x.png` no devuelve nada.
   - Corrige: T035 o la próxima tarea que toque goldens: añadir `test/goldens/failures/` a
     `apps/app/.gitignore`.
4. **[leve]** La CI no sube como artefacto las imágenes de diferencia cuando falla un golden,
   así que diagnosticar un fallo del PR obliga a repetirlo en local con Docker.
   - Propuesta: en `.github/workflows/ci.yml`, tras `flutter test`, un paso
     `actions/upload-artifact` con `if: failure()` y `path: apps/app/test/goldens/failures/`.
     Corrige: T035.
5. **[leve]** La rama `main` local está desfasada (1770ab6) respecto a `origin/main` (6d9952f).
   El comando de T035 `git diff main --stat -- packages/contrato apps/api/src/db ...` da hoy
   cambios en `packages/contrato`, `database.dart`, `sync_engine.dart` y `sync_scheduler.dart`
   que no son de esta spec (vienen de los PR #9 a #11). Contra `origin/main` el diff es vacío.
   - Corrige: T035: usar `origin/main` (o `git fetch` y actualizar `main` antes).
6. **[leve]** El contraste de `GroupChip` se calcula y se prueba solo sobre `colorScheme.surface`.
   Si se coloca sobre el fondo de página (`tokens.page`) o sobre `surfaceContainer*` (raíl,
   tarjetas del cuadrante), el fondo mezclado cambia algo. Con los tokens actuales la diferencia
   es pequeña, pero no hay test.
   - Corrige: T031 (guardia de accesibilidad con `textContrastGuideline` sobre las pantallas
     reales), que lo cubrirá; si T011/T017 ponen chips sobre otro fondo, pasar ese fondo a
     `GroupChip.colors`.

Ningún hallazgo es repetido: no coincide con informes anteriores de la spec (no los hay) ni con
las reglas de `reglas-de-errores.md`.

Nota (no es hallazgo): por ahora conviven `Icons.*` en las pantallas y `Symbols.*` en los
componentes nuevos ("icon drift" de `audit.native.md`). Es esperable a mitad de la spec; T030
debe comprobar que al cierre no quedan `Icons.*` en pantallas rediseñadas.

## Condiciones abiertas

1. **CI del PR**: comprobar en el primer push que el trabajo de la app (con los 5 goldens) pasa
   en GitHub Actions; si un golden falla solo allí, regenerar con `scripts/goldens.sh` y revisar
   la diferencia entre la imagen Docker y `subosito/flutter-action`.
2. **Evidencia de T004**: captura del icono en Windows (barra de tareas y ventana) y en el
   emulador de Android (lanzador con máscara circular y notificación de alarma). Se aporta en
   T033 (comparación con las láminas), junto con la valoración del hallazgo 2.
