# Cierre · 005-diseno-interfaz · 2026-12-11

## Veredicto

**CERRADA CON CONDICIONES (PASS).** Los siete bloques están en PASS de QA (los bloques 2 y 3 pasaron
primero por FAIL y se corrigieron). El PR #13 está fusionado en `main` (736f567) y su CI acabó en verde
tras corregir una excepción en `accesibilidad_test.dart` (la pista "dd/mm/aaaa" mide distinto en Linux;
regla anotada en `reglas-de-errores.md`). Hechas 33 de las 35 tareas; **T032 y T035 quedan sin marcar a
propósito** (ver condiciones). T033 (SC-001, comparación con las 15 láminas) hecha con Manuel el
2026-12-11: `verificacion-2026-12-11.md`.

Batería (`deuda-cierre.md`, bloque 7): API 917/917, app 1228 en verde (Windows, sin goldens), goldens
38/38 en Linux, analyze, typecheck, build, contrato, `swagger_parser` y `build_runner` sin cambios.

## Qué se entregó

- Diseño de las 15 láminas en la app: tema con `ColorScheme` explícito y test de contraste WCAG,
  Roboto empaquetada, logo e iconos de la marca, componentes compartidos en `lib/shared/ui/`.
- Navegación de cinco pestañas (Calendario, Cuadrante, Grupos, Social, Perfil) con tres anchos
  (compacto, medio, amplio) y detalle de tarea como estado.
- Calendario con Semana/Mes, Cuadrante en Día y Semana, Sin fecha, Plantillas, Grupos, Perfil, indicador
  de sincronización y "Sin subir", avisos con "Deshacer".
- Correos y página de nueva contraseña con la marca (API: solo `templates.ts` y `reset-pages.ts`).
- Golden tests en Linux con Docker, guardias de accesibilidad (360 dp, letra al 130 %), de `heroTag` y de
  rutas con el router real.
- **FR-026:** contrato, esquema (PostgreSQL y drift), motor de ocurrencias y sincronización sin cambios;
  en `apps/app/lib/sync/` solo lectura e interfaz (`sync_engine.dart` y `sync_scheduler.dart` intactos).
- Excepción al principio VI (Social como aviso "Próximamente", decidida por Manuel el 2026-12-10),
  documentada en Complexity Tracking.

## Decisiones de Manuel (T033, 2026-12-11)

- Aviso azul del paso 3 del registro (dif. 51): aceptado. "Próxima: hoy" (dif. 40): aceptada.
- Primera hora visible del Cuadrante (dif. 28): se mantiene. No se añade "Saltar esta vez" al detalle.
- Excepción 61 (Semana del Cuadrante a 360 dp): aceptada. Alta rápida en línea: retirada confirmada.
- Línea de ayuda "Edítala desde el Calendario" en Plantillas (dif. 67): hecha.

## Condiciones abiertas

| # | Condición | Responsable | Plazo |
| :-- | :--- | :--- | :--- |
| 1 | **T032**: medir en Android (móvil real; el emulador da ~20 ms hasta en pantallas triviales) y decidir sobre la semana del Cuadrante (9-10 de 52 fotogramas > 16,7 ms en duración total, `build` y `raster` bajo 16,7 ms) y Día ↔ Semana (20-27 ms de `build` en 2 de 36). Opciones: aceptar o tarea de optimización (menos widgets por bloque, cachear `WeekTimeline`; Opus solo si Sonnet falla) | Manuel (medida y decisión), Desarrollo si se optimiza | Antes del primer despliegue |
| 2 | **T035**: se marca al cerrar la condición 1 (lo demás de T035 está hecho y la CI del PR #13 en verde) | Director | Con la 1 |
| 3 | Diálogo de alarmas exactas (FR-022), "Sin subir" y notificación en un Android real (lámina 10) | Manuel | Antes del primer despliegue |
| 4 | Capturas de los tres correos en Mailpit y de la página de nueva contraseña en el navegador; confirmar el logo dibujado en HTML (dif. 54) y, si no se ve bien en Gmail, decidir el logo CID (toca `mailer.ts`, fuera de FR-026) | Manuel | Antes del primer despliegue |
| 5 | Icono de Windows de 256 px (QA bloque 1, hallazgo 2: una sola imagen en el ICO, ¿borroso a tamaños pequeños?) y capturas del icono en Windows y Android | Manuel; Desarrollo si hay que regenerar | Antes del primer despliegue |

## Deuda (`deuda-cierre.md`) y reparto

Salidas: **P** pasada de pulido tras la 005 · **S** siguiente spec · **M** Manuel · **A** aceptada.

| # | Punto | Gravedad | Salida |
| :-- | :--- | :--- | :--- |
| 1 | "Quitar animaciones" no se respeta en el `AnimatedContainer` de 150 ms de los círculos del formulario | Baja (accesibilidad) | **P, primera** (es de accesibilidad) |
| 2 | Al cerrar con Escape la columna fija del detalle (1280 dp) el foco no vuelve a la fila | Baja (accesibilidad) | **P** |
| 3 | Cuadrante Día ↔ Semana: dos fotogramas de 20-27 ms | Media | Condición 1 |
| 4 | El banco no termina solo en Windows tras `fin\|ok` | Baja | P (opcional; no es de la app) |
| 5 | `_cambioModal` del detalle tiene efectos en `build` | Baja | P (solo si se toca el detalle) |
| 6 | `session_controller_test.dart` compara con el reloj de pared (margen de 2 s) | Baja | **P**: posible test intermitente en CI; usar un reloj falso |
| 7 | Lo decidido en T033 | — | Resuelto arriba |

Leves de QA que siguen abiertos y que van a la misma pasada (qa-bloque-N.md): tests que faltan (teclado
del indicador, borrado de grupo con "Deshacer", camino de `exactAlarmExplainerProvider` sin router,
casos límite de `rule_text`, SC-003 con pantallas reales en el Cuadrante); a 360 dp, cabecera de la
semana por debajo de 48 dp (FR-025), séptimo círculo de días en segunda línea y tarjetas de la bandeja de
248 dp fijos con la letra al 130 %; contraste de `GroupChip` solo sobre `surface`; Roboto 600 no
empaquetada (se usa 500); una plantilla cuya próxima pendiente cae fuera del horizonte de 400 días. Ninguno
es de privacidad, de datos ni repetido. Propuesta: una pasada de pulido breve tras cerrar T032, con 1, 2 y 6
primero; lo demás es opcional y pasa a la siguiente spec si toca esas pantallas (Fase 2).

## Antes de seguir

Las condiciones 1, 3, 4 y 5 son previas al primer despliegue real, junto con lo que ya figura en
`specs/README.md` (T020, correo de IONOS y T033 del pulido). Renumeración del roadmap: la spec prevista
"005-widget-y-notificacion" pasa a 006 (propuesta en `specs/README.md`, sin ejecutar más cambios).

`data-model.md` y `CLAUDE.md` comprobados contra el código (proveedores, funciones puras, `windowClassFor`
y `windowClassOf`, rutas): coinciden, sin correcciones.
