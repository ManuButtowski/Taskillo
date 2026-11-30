# T029 · Batería completa y deuda · pasada de pulido tras la 004 · 2026-12-01

## Batería local (rama `pulido-tras-004`, tras T028)

| Comprobación | Resultado |
| :--- | :--- |
| `flutter analyze` (apps/app) | Sin problemas |
| `flutter test` (apps/app) | 912 aprobados, 0 fallidos |
| `dart run build_runner build` | Sin diff (drift al día) |
| `dart run swagger_parser` | Sin diff (modelos generados al día) |
| `pnpm typecheck` | Correcto |
| `pnpm test` (API, `TEST_DATABASE_URL` de `.env.example`) | 831 aprobados, 0 fallidos (35 ficheros) |
| `pnpm build` | Correcto |
| `pnpm contrato` | Sin diff en `packages/contrato/openapi.json` |
| actionlint | No hacía falta: `git diff --name-only origin/main..HEAD` no toca ningún workflow ni `deploy/` |

`git status` limpio tras regenerar todo.

## Secretos

Revisado `git diff origin/main..HEAD` (93 ficheros, sin leer `.env`) con patrones de claves, contraseñas,
tokens, claves privadas y URL con credenciales: sin secretos. Las únicas coincidencias son literales de
tests que comprueban justo lo contrario (`secreto-refresh-8841` no aparece en el log; `usuario:secreto@`
en `validarApiBaseUrl` no se vuelca en el mensaje de error; el título "Secreto" no sale en el aviso de
`HH:MM` mala). No hay `.env`, claves ni almacenes de firma entre los ficheros cambiados.

## `lib/sync` solo cambió donde estaba previsto

Ficheros de `apps/app/lib/sync` distintos de `main`: `retry_after.dart` y `sync_engine.dart` (T021, y
la corrección del tope), `sync_scheduler.dart` (T022), `sync_entities.dart` y `sync_engine.dart` (T024) y
`sync_indicator.dart` (T027, excepción siguiente). Ningún otro.

**Excepción de UI de `lib/sync/sync_indicator.dart` en T027:** se añadió "Sincronizar ahora" al diálogo de
rechazos. Es solo interfaz: llama a `syncSchedulerProvider.notifyLocalChange()` (canal que ya existía) y
no borra los avisos; no toca motor, sondeo ni planificador. QA del bloque 5 la aceptó. Como T022 sí
tocó el planificador, T038 (remedir SC-001 de la 002) sigue aplicando.

## Deuda que queda

### Hallazgos leves de QA sin corregir

Bloque 1 (`qa-2026-11-30-bloque1.md`)
- Ventana mínima en la rama 401 de `_renovar`: la comprobación del refresh token y el `clear()` están
  separados por un `await`. Aceptable salvo que se quiera hacer atómico.
- `validarApiBaseUrl`: sin test de `HTTP://LOCALHOST` (aceptado, correcto) ni de `localhost.` con punto
  final (rechazado, correcto).
- `main.cpp`: `FindWindowW` depende del título "taskillo"; si el segundo arranque ocurre antes de crear
  la ventana, sale sin traer nada al frente. Se comprueba en T031.
- `accessToken` (memoria) se lee sin pasar por la cola; inocuo.

Bloque 2 (`qa-2026-11-30-bloque2.md`)
- T014: la cola tras medianoche se calcula como `hora + duración - 1440`; en días de cambio de hora
  (23 o 25 h) el aviso informativo podría errar 60 min. Sin test; no bloquea el guardado.
- T008, T012, T013: el foco con teclado depende de widget tests; la prueba real es T037.
- T012: dejar constancia en la spec de que un bloque corto con otro detrás se queda en 22 dp.

Bloque 3 (`qa-2026-12-01-bloque3.md`)
- T015: con otra instancia abierta, la copia de principal, `-wal` y `-shm` no es atómica y el borrado del
  origen falla en silencio; sin test (lo cubre la instancia única; comprobación real en T036).

Bloque 4 (`qa-2026-12-01-bloque4.md`)
- T019: el test solo simula la base inaccesible desde el inicio, no una caída a mitad de petición.
- Con la base caída, las demás rutas siguen devolviendo 500; solo `/auth/refresh` da 503 (declarado en
  T027b). Ampliarlo sería una tarea con cambio de comportamiento.
- T021: durante una espera, los tics del sondeo se descartan con un log por tic (ruido cada 25 s).
- T022: tras `stop` y `start` rápidos, una lectura de red antigua pendiente puede fijar `_online` de la
  sesión nueva (mismo valor en la práctica); sin test.

Bloque 5 (`qa-2026-12-01-bloque5.md`)
- T024: la fila mala se descarta y el cursor avanza; la copia local anterior queda con su versión vieja
  hasta que el servidor emita otro cambio de esa fila (es lo que pide el criterio).
- T024: `applyPushResult` no está cubierto y no captura `FormatException`; improbable (el servidor
  devuelve la fila que el cliente envió ya validada).
- T024: el `catch` es un `on FormatException` general y el aviso siempre dice "hora no válida".
- T027: la salida durante `_guardando` no pregunta; no se pierde el guardado.

### P3 de `impeccable.md` no resueltos

- **#11** (Hoy): icono de grupo de 14 dp; el color no es la única pista. Sin hacer.
- **#12** (Armazón): el menú "Más opciones" esconde Sin fecha, Grupos y Perfil; en móvil no se descubren.
  Sin hacer.
- **#13** y **#14**: letra al 130 % en formularios de cuenta y foco visible del teclado. No son código:
  se resuelven con la pasada visual T037.

Dynamic Color: no se hace (decisión registrada).

## Obligatorias antes del primer despliegue (siguen abiertas)

- **T033** (T015 de la 004): SC-003 y arranque en frío en el móvil Android real. Sin marcar.
- **T031**: instancia única en Windows (dos arranques); cierra V1.
- T035 y T036 cubren PU-09/PU-10 en dispositivo y PU-07 con datos reales; no bloquean, pero conviene
  hacerlas antes de publicar.

## Pendiente para Manuel

T031 a T038 con los guiones de `specs/pulido-tras-004/quickstart.md`; resultados en
`.claude/informes/pulido-tras-004/verificacion-manual.md`.
