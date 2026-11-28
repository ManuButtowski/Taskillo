# Cierre · 002-grupos-y-sincronizacion · 2026-11-28

## Veredicto

**CERRADA (PASS), condicionada a ver la CI de GitHub en verde tras el push. **Condición cumplida el 2026-11-28:** CI en verde en el PR ManuButtowski/Taskillo#3 (API y app; el primer intento del job de la app falló al descargar una dependencia de Gradle de Maven Central y pasó al relanzarlo sin cambios).** Bloques 1 a 6 en PASS de QA (bloques 2, 4 y 5 tras re-revisión; último: `qa-2026-11-28-bloque-6.md`), 22 tareas de `tasks.md` en [x], batería local completa (`t022-bateria-y-deuda.md`: API 429/429, app 288/288, typecheck, build, analyze, contrato y modelos al día, actionlint limpio) y verificación de extremo a extremo en Windows y Android (`verificacion-2026-11-28.md`, escenarios 1 a 8). La CI no se ha podido ver porque la rama no está subida: si falla, se corrige antes del PR.

## Qué se entregó

- **API:** tabla `task_groups`, secuencia `sync_seq` y disparador común (migraciones `0001_sync_tables` y `0002_sync_triggers`); `POST /sync/push` idempotente por `changeId`, `GET /sync/pull` paginado con cursor y filas borradas, `410` y resincronización completa si el cursor es anterior a la purga; purga diaria de borrados de más de 90 días dentro del proceso de la API.
- **App:** base local SQLite (drift) con cola de cambios, UUIDv7 en el cliente, motor de sincronización genérico (abrir, reconectar, tras cada cambio, sondeo de 25 s), indicador de estado (sincronizado, sincronizando, sin aviso de red, error), pantalla de grupos (crear, editar, reordenar, borrar con aviso de cambios sin sincronizar al cerrar sesión) y revisión de diseño `/impeccable` (`impeccable-t019.md`).
- Documentación: `quickstart.md`, `CLAUDE.md`, `deploy/README.md`.

## Cobertura de requisitos

| Requisito | Estado | Evidencia |
| :--- | :--- | :--- |
| FR-001 | Cubierto | QA bloque 5 (T016 a T018); T021 escenarios 1, 3 y 5 |
| FR-002 | **Cubierto en lo posible**: borrado lógico sí; la pregunta "borrar tareas o dejarlas sin grupo" no aplica hasta que existan tareas | Spec US1-3 ya lo condiciona; la 003 debe implementarla (ver seguimiento F1) |
| FR-003 | Cubierto | Test del bloque 1: sin columnas de privacidad ni de widget |
| FR-004 | Cubierto | QA bloques 3 y 4; T021 escenarios 1 y 3 (sin red, todo al instante y persistente) |
| FR-005 | Cubierto | UUIDv7 en el cliente (QA bloques 3 y 4) |
| FR-006 | Cubierto | Tests del disparador (QA bloque 1) |
| FR-007, FR-008 | Cubiertos | Tests de push (QA bloque 2); T021 escenario 4 (gana el último en llegar) |
| FR-009 | Cubierto | Paginación de 1200 filas y filas borradas (QA bloque 2) |
| FR-010 | Cubierto | QA bloque 4; T021 escenarios 2 y 3. Margen de SC-001 estrecho (ver deuda) |
| FR-011 | Cubierto | `410` y descarga desde 0 (QA bloque 2); purga con test de servicio. Sin test de `scheduleSyncMaintenance` (deuda) |
| FR-012 | Cubierto | Motor genérico por entidad (QA bloques 2 y 4) |
| FR-013 | Cubierto | T021 escenarios 1 y 8 (indicador "sin conexión" y "No se puede contactar con el servidor · 6 cambios pendientes") |
| SC-001 | Cumple, margen estrecho | 13,0; 27,4; 16,4; 25,1; 13,9 s (cota superior; sondeo de pantalla ~2,3 s) |
| SC-002 | Cumple | Test de API (bloque 2) y T021 escenario 3 |
| SC-003 | Cumple | Test de reenvío del lote (bloque 2) |
| SC-004 | **Aceptado con la lectura de abajo** | T021 escenario 6 |

## Decisiones de cierre

1. **SC-004.** Se decide que el criterio se lee como "el grupo está en la lista en menos de 100 ms desde que se pulsa Guardar", no como "la animación de salida ha terminado". Motivo: con la escritura local primero (FR-004), lo que debe ser independiente de red y datos es la respuesta de la interfaz; el primer frame con el grupo llegó a +10,9 ms con API y +14,3 ms sin ella, sin frames por encima de 3,0 ms. La transición de Material (331 a 376 ms) es diseño, no espera a datos ni a red y se mantiene. Conforme con QA. Límite de la evidencia: solo medido en Windows `--profile`; en Android no hay línea de tiempo (informativo). Se remedirá en Android cuando se mida el rendimiento de la 004.
2. **A1 (sesión de Windows no guardada), gravedad media, no bloquea.** No reproducida, y QA no encuentra un camino en el código que explique las tres observaciones juntas (hipótesis: ficheros de otra ruta o compilación). Sí hay un defecto latente confirmado por lectura: `_renovar` (`apps/app/lib/core/api_client.dart`) lee el refresh token antes del `await`, y un `401 invalid_refresh_token` tardío puede ejecutar `tokens.clear()` y `sesionCaducada()` sobre una sesión nueva guardada entretanto. **Dónde va:** **pasada de pulido tras la 004**, como primera tarea de la pasada; no se adelanta a la 003. Motivo: probabilidad baja (refresh en vuelo durante un login), sin pérdida de datos del servidor, y la 003 no toca la sesión. Alcance: test del controlador de sesión con (a) arranque con refresh `5xx`, login de otra cuenta y comprobación de que tokens y perfil se persisten, y (b) la carrera del refresh lento que acaba en 401 mientras termina `iniciarSesion` de otra cuenta (esperado: se conserva la sesión nueva), y corrección en `_renovar` (comparar el refresh token vigente tras el `await` antes de borrar). **Condición de adelanto:** si A1 se vuelve a ver en uso real, pasa a ser lo primero de la 003.
3. **CI.** El cierre queda condicionado a la CI en verde tras el push. La CI además comprobará por primera vez la apertura de SQLite en memoria bajo `flutter test` en el runner Linux (requisito de T008, hallazgo 7 del bloque 3), que ningún informe ha podido verificar.

## Deuda técnica

Ninguna bloquea. Origen y detalle en `t022-bateria-y-deuda.md` y los informes de QA; aquí la lista con destino.

| # | Punto | Destino |
| :-- | :--- | :--- |
| D1 | A1: test del controlador de sesión y arreglo de `_renovar` | Pasada de pulido (primera tarea) |
| D2 | A2: `/auth/refresh` responde 500 y no 503 sin PostgreSQL | Pasada de pulido |
| D3 | A3: "se perderán" con 1 cambio (singular) | Pasada de pulido |
| D4 | Margen de SC-001: 27,4 s con sondeo de 25 s. **La 003 no debe alargar el sondeo ni añadir pasos al ciclo**; si se toca, volver a medir | Restricción para la 003 |
| D5 | CI pendiente, incluida SQLite en memoria en el runner Linux | Cerrada: CI en verde en el PR #3 (2026-11-28), con los tests de la app en Linux |
| D6 | La purga no toma `lockUserSync` (informativo, coherente con `data-model.md`) | Registrado; revisar si la purga pasa a un proceso aparte |
| D7 | `runSyncMaintenance` con `batchSize <= 0` entra en bucle (solo en tests) | Pasada de pulido (validar el parámetro) |
| D8 | Faltan tests: dos usuarios en un lote de purga, `scheduleSyncMaintenance`, el log de la purga sin datos de filas | Pasada de pulido |
| D9 | Mismo `changeId` simultáneo de dos usuarios da `validation_error` en vez de `id_conflict`; `id_conflict` con `baseVersion = null` confirma que un UUID existe en otra cuenta | Aceptar (lo pide el contrato; sin fuga explotable). Revisar en la auditoría de privacidad de la Fase 4 |
| D10 | Un `rejected` borra en silencio un grupo creado en local (o restaura la versión del servidor): falta aviso a la persona | **003** (cuando haya más entidades); mínimo, aviso en el indicador |
| D11 | No se respeta `Retry-After` en 429 | Pasada de pulido |
| D12 | Sin red al arrancar, la primera conexión no dispara un ciclo inmediato (espera al sondeo) | Pasada de pulido; se acerca al límite de SC-001, vigilar con D4 |
| D13 | El indicador solo escucha al motor desde que se monta la pantalla de inicio | Pasada de pulido |
| D14 | `_reordenar` solo captura `ArgumentError`; un `pull` simultáneo puede hacer parpadear el orden | Pasada de pulido |
| D15 | `_color` de `group_form.dart` duplica `colorDeGrupo` (código muerto) | Pasada de pulido |
| D16 | Grupos con colores antiguos de la paleta conservan su tono (algunos bajo 3:1) hasta que se editan | Aceptar; se corrige al editar |
| D17 | Diseño P3 (`impeccable-t019.md`): pulsación larga para reordenar no se descubre; Esc/Atrás descartan el formulario sin aviso; el estado vacío no explica qué es un grupo; el error de lectura local no ofrece reintento; los iconos del selector no muestran su nombre en escritorio; valorar Dynamic Color | Pasada de pulido, dentro de la revisión `/impeccable` ya prevista |
| D18 | Borrado de grupo con "Deshacer" | **003**, cuando decida qué pasa con las tareas del grupo (F1) |
| D19 | Evidencias de T021 no archivadas (logs, volcados `uiautomator`, línea de tiempo) | En futuras verificaciones guardar un extracto en `.claude/informes/` |
| D20 | SC-004 sin medida en Android | Informativo; medir con la 004 |

## Seguimiento

- **F1 (003):** implementar la pregunta de FR-002 (borrar tareas o dejarlas sin grupo) y el "Deshacer" (D18) cuando existan tareas.
- **F2 (003):** respetar el límite de sondeo de 25 s (D4) y avisar de los `rejected` (D10).
- **Pasada de pulido tras la 004:** D1 a D3, D7, D8, D11 a D15 y D17, añadidos a `specs/README.md`.
- **Pendiente de la 001 ya planificado:** S3, S4, S6, S7 y deuda 10. La deuda 6, 7 y 11 de la 001 quedaron resueltas o recogidas aquí (id de dispositivo, cola de operaciones y estado de conexión).

## Antes del PR

1. Subir la rama (`git push -u origin 002-grupos-y-sincronizacion`) y esperar la CI en verde; si falla, corregir antes de abrir el PR.
2. Abrir el PR a `main` (sin líneas de atribución). `.claude/settings.json` no entra en la spec.
