# Cierre · 004-lista-calendario-cuadrante · 2026-11-30

## Veredicto

**CERRADA CON CONDICIONES (PASS).** Los cinco bloques están en PASS de QA (el último, el 5, con
condiciones: `qa-2026-11-30-bloque5.md`). Hechas 17 de las 18 tareas de `tasks.md`; T015 queda sin
marcar a propósito. Batería local completa en verde (`t018-bateria-y-deuda.md`: API 817/817, app
785/785, typecheck, build, analyze, contrato, modelos de `swagger_parser` y `build_runner` al día),
sin secretos en `git diff main` y sin cambios en la sincronización (D4: `lib/sync` idéntico a
`main`). Verificación manual de los 10 escenarios del quickstart en Windows y emulador Android en
PASS (`verificacion-2026-11-30.md`), con el fallo grave de `/tareas/nueva` encontrado y corregido
(e1ff812).

## Qué se entregó

- **Vistas de M04:** Hoy (lista del día con completar), Cuadrante (día con bloques por hora,
  asignar hora arrastrando, bandeja de tareas sin hora, flechas de teclado), Calendario (mes y
  semana, ocurrencias de recurrentes), Sin fecha y Grupos, con la navegación y las rutas descritas
  en `CLAUDE.md` (`/`, `/cuadrante`, `/calendario`, `/sin-fecha`, `/grupos`, `/perfil`, y `/tareas`
  redirige a Hoy sin tapar `/tareas/nueva`).
- Zonas táctiles de 48 dp en marcas y "+N", contraste de bloques hechos, texto con `textScaler`
  al 130 %, ratón en la bandeja (T014).
- Banco de rendimiento `apps/app/benchmark/rendimiento_main.dart` (T015, fuera de `lib/` y `test/`).
- **Heredado de la 003 resuelto:** F1 (verificación en Windows, T001: SC-001 y escenario 9 en PASS,
  `.claude/informes/003-tareas-recurrencias-alarmas/verificacion-windows.md`) y F2 (orden de "sin
  fecha" y sustitución de la pantalla de Tareas, puntos 9 y 19 a, b de la 003). **El punto 18 de la
  003 queda cerrado por T001.** No hizo falta el plan B `local_notifier`.
- Documentación: `CLAUDE.md` (rutas y banco), `quickstart.md`, informes de diseño, rendimiento y
  verificación.

## Qué quedó fuera

- SC-003 en un móvil Android real y arranque en frío medido a mano (T015).
- La lista con conexión y sincronización activa medida a mano (el banco mide sin red; D4 asegura que
  la red no interviene).
- Todo lo de la tabla de deuda, que va a la pasada de pulido.

## Condiciones abiertas

1. **T015 sin marcar** hasta medir en el móvil real de Manuel: SC-003 (mes con 50 recurrentes y
   desplazamiento del cuadrante, `flutter run -d <android> --profile -t benchmark/rendimiento_main.dart`)
   y el arranque en frío hasta ver la lista. Windows cumple; el emulador no vale para SC-003 (20 ms
   también en pantallas triviales, raster de la GPU emulada). **No se marca T015 sin esa medida.**
   Plazo: antes del primer despliegue. Si el móvil no cumple, la optimización es lo primero de la
   pasada de pulido.
2. **CI en verde en el PR antes del merge a `main`.** No se ha hecho push; la CI comprueba lo que QA
   no repitió (modelos generados, drift, APK debug). Si la CI falla, se corrige en la rama, igual
   que en la 003 (compileSdk, ruta de `ocurrencias.json`).

## Deuda y decisiones

Salidas: **P** pasada de pulido tras la 004 · **P-pre** pasada de pulido y obligatoria antes del
primer despliegue · **A** se acepta tal cual · **M** medida/confirmación de Manuel.

| # | Origen | Punto | Gravedad | Salida | Porqué |
| :-- | :--- | :--- | :--- | :--- | :--- |
| 1 | T015 | SC-003 y arranque en frío en móvil real | Media | **M, antes del primer despliegue** | Medida de hardware que el emulador no puede dar (condición 1) |
| 2 | T001/V1, QA b5 h1 | Windows permite dos instancias sobre la misma base local (tarea perdida en local, alarmas repetidas) | Media | **P-pre** | Instancia única con mutex en `windows/runner/main.cpp` que traiga al frente la ventana existente. Es un fallo de la 003, no de la 004; el servidor conserva los datos, pero no se despliega a usuarios sin esto. Con test manual de dos arranques |
| 3 | QA b5 h2, T018 | Los tests de pantalla usan un router de prueba (`montarVista`) y no vieron el fallo de `/tareas/nueva` | Media (proceso) | **P, primera tarea de test** | Un test con el router real que recorra todas las rutas y sus hijas (`/tareas/editar`, `/grupos/nuevo`, `/grupos/editar`, `/perfil`, `/sin-fecha`, `/cuadrante`, `/calendario`). Regla para specs siguientes: cada ruta nueva lleva su test con el router real en la misma tarea |
| 4 | T017/V2 | Marca a las 16:00 tapa el título de un bloque de las 16:15 | Baja | P | Diseño |
| 5 | T017/V3 | Mes a Semana muestra la semana del ancla, no la primera del mes | Baja | P | Decidir criterio antes de tocarlo (propongo: semana de la fecha seleccionada, y si no hay, la de hoy si está en el mes) |
| 6 | T017/V4 | Puntos de días de otro mes poco visibles en tema oscuro | Baja | P | Diseño; entra en la revisión `/impeccable` |
| 7 | T001 | Sonido de la notificación de Windows no comprobado de oído | Baja | **M** | Manuel lo confirma al usar la app; si no suena, se revisa `<audio>` |
| 8 | T001 | Base local en `Documents\taskillo.sqlite` en Windows | Baja | P (valorar) | Mover al directorio de soporte de la app exige migrar la base existente; solo si se hace antes del primer despliegue, cuando no hay datos que migrar. Si no se hace, aceptado |
| 9 | T014 | Bloques < 48 dp en el eje, tabulación del mes, foco tras pulsar un hueco, dos botones de crear en Hoy vacío, "+" sin número en el mes, colores de grupo sin tono por tema | Baja | P | Detalle en `diseno-2026-11-30.md`; junto con la revisión `/impeccable` (D17 de la 002) |
| 10 | QA b1-b4 | `localMinuteIn` sin test directo | Baja | P | Test unitario sencillo |
| 11 | QA b1-b4 | Sin test de "tarea borrada durante el arrastre" | Baja | P | Test de widget |
| 12 | QA b1-b4 | Solapamiento calculado solo en el día de inicio | Baja | P | Afecta a bloques que cruzan medianoche; comprobar contra el criterio §6.3 (23:00 y 120 min en ambos días) y corregir si el segundo día no coloca bien el bloque |
| 13 | QA b1-b4 | `writeStartTime` con instantánea | Baja | P | Releer la fila dentro de la escritura |
| 14 | QA b5 h4 | `swagger_parser` y `build_runner` no repetidos por QA | Leve | A | Los repite la CI del PR (condición 2) |

### Reparto de la deuda

- **Antes del primer despliegue (obligatoria):** 2 (instancia única), 1 (medida en móvil, de
  Manuel) y los pendientes ya recogidos de 001 a 003 en `specs/README.md` (S4, 003 puntos 1 y 11,
  001 S3, 002 D1, entre otros).
- **Pasada de pulido:** 3 (primero, para proteger las demás), 4 a 6, 8 y 9 a 13.
- **Manuel:** 7 y la medida del 1.
- **Aceptada:** 14.

Los puntos de la pasada se suman a los de las specs 001 a 003 ya listados en `specs/README.md`; no
se repiten aquí.

## Seguimiento

- La pasada de pulido se abre en rama propia al cerrar esta spec (Manuel, 2026-11-27), sin esperar
  a que se la pidan. Orden propuesto: D1 de la 002, test de rutas con router real (punto 3),
  instancia única (punto 2), y después el resto.
- Restricción vigente: no alargar el sondeo de 25 s ni añadir pasos al ciclo de sincronización.

## Antes del PR

PR de `004-lista-calendario-cuadrante` a `main` sin líneas de atribución. `.claude/settings.json`
no entra en el PR (cambio local ajeno a la spec). Esperar a la CI en verde antes de fusionar.
