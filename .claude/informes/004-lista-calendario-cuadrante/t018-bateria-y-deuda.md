# T018 · Batería completa, secretos y deuda · 004

Fecha: 2026-11-30. Rama `004-lista-calendario-cuadrante` (último commit antes de este informe:
`ac7cd50`).

## Batería local: en verde

| Comprobación | Resultado |
| :--- | :--- |
| `pnpm typecheck` | OK (`packages/contrato` y `apps/api`) |
| `pnpm test` (API) | 35 ficheros, 817/817 |
| `pnpm build` | OK |
| `pnpm contrato` | Sin diferencias |
| `dart run swagger_parser` | Modelos al día (sin diferencias) |
| `dart run build_runner build` | Código de drift al día (sin diferencias) |
| `flutter analyze` | Sin incidencias |
| `flutter test` | 785/785 |

**CI de GitHub: pendiente.** Hace falta subir la rama y abrir el PR a `main`; no se ha hecho push.

## Secretos

`git diff main` revisado (64 ficheros): ningún `.env`, clave, certificado ni valor con forma de
contraseña o token. La contraseña de la cuenta de prueba local de T017 no está en el repositorio.
`.env.example` no cambia.

## Estado de las tareas

- T001 a T014, T016 y T017: hechas.
- **T015 sin marcar:** lo medido (Windows y emulador) cumple; queda SC-003 en un móvil Android real
  (en el emulador el raster de la GPU emulada pasa de 16 ms) y el arranque en frío medido a mano.
  Ver `rendimiento-2026-11-30.md`.
- T018: esta batería; falta la CI del PR.

## Deuda para el cierre del Director

| Origen | Punto | Gravedad | Propuesta |
| :--- | :--- | :--- | :--- |
| T015 | SC-003 en móvil real y arranque en frío | Media | Medir en el móvil de Manuel antes del primer despliegue |
| T001 / V1 | Windows permite dos instancias sobre la misma base local (pérdida local y alarmas repetidas) | Media | Instancia única (mutex en `windows/runner/main.cpp`); pasada de pulido |
| T017 / V2 | Marca a las 16:00 tapa el título de un bloque de las 16:15 | Baja | Pulido |
| T017 / V3 | Mes → Semana muestra la semana de la fecha ancla, no la primera del mes | Baja | Decidir criterio; pulido |
| T017 / V4 | Puntos de días de otro mes poco visibles en tema oscuro | Baja | Pulido |
| T001 | Sonido de la notificación de Windows no comprobado de oído | Baja | Manuel lo confirma al usarla |
| T001 | Base local en `Documents\taskillo.sqlite` en Windows | Baja | Valorar el directorio de soporte de la app |
| T014 | Bloques < 48 dp en el eje, tabulación del mes, foco tras pulsar un hueco, dos botones de crear en Hoy vacío, "+" sin número en el mes, colores de grupo sin tono por tema | Baja | Pulido (detalle en `diseno-2026-11-30.md`) |
| QA b1–b4 | `localMinuteIn` sin test directo; sin test de "tarea borrada durante el arrastre"; solapamiento solo del día de inicio; `writeStartTime` con instantánea | Baja | Pulido |
| Proceso | Los tests de pantallas usan un router de prueba (`montarVista`) y no detectaron el fallo de `/tareas/nueva` | Media | Añadir un test por ruta con el router real cuando se cree una ruta nueva (ya hay uno para `/tareas/nueva`) |
