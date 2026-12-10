# Decisiones técnicas · 005-diseno-interfaz

| Fecha | Decisión | Por qué | Modelo |
| :--- | :--- | :--- | :--- |
| 2026-12-10 | Sin cambios de contrato, esquema (PostgreSQL y `drift`), motor de ocurrencias ni ciclo de sincronización; en la API solo `templates.ts` y `reset-pages.ts`; ninguna tarea `[OPUS]` | FR-026; los casos de Opus (sincronización, privacidad, esquema, recurrencias) no se dan | Sonnet |
| 2026-12-10 | FR-016 (Social como aviso "Próximamente" sin funcionalidad) es una excepción al principio VI, anotada en Complexity Tracking | Decidida por Manuel el 2026-12-10: la navegación de cinco destinos queda fija desde el MVP | Sonnet |
| 2026-12-10 | Cinco ramas: `/` Calendario (con `/sin-fecha` y `/plantillas` hijas), `/cuadrante`, `/grupos`, `/social`, `/perfil`; editores en el navegador raíz; `/calendario` redirige a `/` | FR-004 y FR-005; láminas 6, 7, 9 y 11 (subpantallas con barra, editores sin ella) | Sonnet |
| 2026-12-10 | "Hoy" pasa a Calendario (modo Semana por defecto, día propio `null` = hoy); Cuadrante conserva su día; se retira la alta rápida en línea (el + abre el formulario con foco e Intro guarda) | FR-005, SC-003 y los mockups; pregunta abierta a Manuel por la alta rápida | Sonnet |
| 2026-12-10 | Tres anchos: compacto < 600, medio 600-1099 (raíl, disposición móvil), amplio >= 1100 (escritorio de las láminas 12-15) | Las tres columnas del Calendario no caben por debajo de ~1100 dp; no hay diseño de tablet | Sonnet |
| 2026-12-10 | Detalle de tarea como estado (`selectedOccurrenceProvider`) pintado como hoja o panel según el ancho, no como ruta ni `showModalBottomSheet` | Caso límite: cruzar 600 dp conserva la tarea elegida sin lógica extra | Sonnet |
| 2026-12-10 | `ColorScheme` explícito con tokens de las láminas y test de contraste WCAG como guardia | FR-002 y SC-006; `fromSeed` no reproduce grises ni avisos; principio IX | Sonnet |
| 2026-12-10 | Roboto empaquetada (Apache 2.0), sin `google_fonts` | Igual en Windows y Android, sin descarga en ejecución y goldens con texto real | Sonnet |
| 2026-12-10 | Logo: el `logo.svg` original de Manuel (`specs/005-diseno-interfaz/marca/`) reproducido con `CustomPainter`, sin `flutter_svg`; iconos de la app con `flutter_launcher_icons` (dev, MIT) desde los PNG aportados; iconos de la interfaz con `material_symbols_icons` (Apache 2.0, Material Symbols Rounded como los mockups) | Manuel aportó la marca; sin redibujar ni dependencia SVG | Claude (sesión principal) |
| 2026-12-10 | Correos con la marca dibujada en HTML (plan A); el logo como imagen CID queda como pregunta a Manuel | SVG y `data:` no se ven en Gmail; CID toca `mailer.ts` y transportes, fuera de FR-026 | Sonnet |
| 2026-12-10 | Página de nueva contraseña con el logo en `<svg>` en línea y la CSP sin cambios | FR-024: sin recursos externos; el SVG en línea no es una descarga | Sonnet |
| 2026-12-10 | Cuadrante semanal reutiliza `day_layout.dart` desde un `week_layout.dart` puro con tests primero; arrastre con `assignStartTime` | FR-013 (mismas reglas de solape que el día) y FR-026 (sin lógica de recurrencia propia) | Sonnet |
| 2026-12-10 | Plantillas: `watchRecurring()` y `rule_text.dart` puros sobre el motor existente; editar abre "esta y las siguientes" desde la próxima ocurrencia; terminadas no se editan | Nunca se reescriben ocurrencias pasadas; YAGNI | Sonnet |
| 2026-12-10 | "Sin subir" con `Outbox.watchPendingTaskIds()` de solo lectura | FR-021 sin tocar el ciclo ni el sondeo (D4 de la 002) | Sonnet |
| 2026-12-10 | Golden tests con `scripts/goldens.sh` en Docker (Flutter 3.50.1, como la CI) y Roboto cargada en `flutter_test_config.dart` | Principio IX: las referencias se generan en Linux; Desarrollo trabaja en Windows | Sonnet |
