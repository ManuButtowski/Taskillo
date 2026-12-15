# QA pulido-tras-006 · cierre · 2026-12-15

**Resultado:** FAIL (un hallazgo medio repetido sin guardia, de arreglo pequeño; todo lo demás en verde)

Commits revisados: `8fbc31f` (segunda revisión), `070bfe3` (T008), `856e3eb` (T009) y `d467169` (cierre). Modelo: Sonnet.

## Tests ejecutados
- `pnpm typecheck`: sin errores.
- `pnpm test` (PostgreSQL y Mailpit en Docker): 47 ficheros, 1041 aprobados, 0 fallidos.
- `pnpm contrato`: sin diferencias (`git status` solo muestra `.claude/settings.json`, que no se ha tocado).
- `flutter analyze`: sin problemas.
- `flutter test --exclude-tags golden`: 1580 aprobados, 0 fallidos.
- `scripts/goldens.sh --check`: 38 aprobados.
- `./gradlew :app:testDebugUnitTest --rerun`: BUILD SUCCESSFUL, 38 tests, 0 fallos.
- Secretos en el diff contra `main`: ninguno (solo aparece la palabra «secretos» en un informe). No se ha leído `.env`.

## Segunda revisión de los hallazgos 1 y 2 (`8fbc31f`)
Mutaciones temporales, revertidas con `git checkout` (árbol igual que al empezar):

| Mutación | Resultado |
| :--- | :--- |
| Comentar `revocarPendiente()` tras login (`_activar`) | falla «tras iniciar sesión también se reintenta» |
| Comentar `revocarPendiente()` en `iniciar()` | falla «iniciar() cierra en el servidor la sesión pendiente» |
| Quitar `onRedRecuperada?.call()` del planificador | falla «al recuperar la red avisa...» |
| `_anotarRevocacion` sobrescribe en vez de añadir | falla «dos cierres sin red seguidos» |
| **Quitar el cableado `onRedRecuperada: ... revocarPendiente()` de `syncSchedulerProvider`** | **ninguno (hallazgo 1)** |

Análisis de pérdidas, carreras y sesiones ajenas (por inspección del código):
- **Revocación perdida:** una por una, `_revocarTodas` relee el almacén antes de cada escritura y solo quita el token original o su rotado; un cierre sin red anotado durante una pasada no se pisa (la pasada trabaja con una copia de la lista, pero lo nuevo queda en el almacén). Con red caída, el token conservado es el último rotado.
- **Dos disparadores a la vez:** `_revocando ??=` los une en una sola pasada; no hay doble `logout`. Ver hallazgos 2 y 3 para los huecos.
- **Sesión viva cerrada por error:** no. Cada login crea dispositivo y familia nuevos; los apuntes son de cierres anteriores y la petición es pública (`extraPublica`, `Authorization` propio, sin pasar por `TokenStore`). Un apunte con un token ya rotado acaba en 401 y se borra (si fue reutilización, el servidor cierra justo la familia que se quería cerrar).
- **Token ajeno:** no hay ruta por la que el apunte reciba un token de otra cuenta: solo lo escribe `_anotarRevocacion`, con el refresh del propio almacén de tokens, antes de `clearLocal`.

## T008 y T009
- T008: solo presentación del widget (`today_row_narrow.xml`, `TodayLayoutRules`, `onAppWidgetOptionsChanged`). No cambia los datos que salen ni los permisos; `widgetId` inválido cae a la fila normal. `getViewTypeCount` pasa a 2, coherente con los dos layouts. JUnit y goldens en verde. Capturas del emulador presentes en `capturas/`.
- T009: `widget.json` es solo una lista de nombres (sin valores sensibles); lo leen `widget_contrato_test.dart` y `TodayContractTest`, ambos en verde. Sin regresión de seguridad.

## cierre.md y tasks.md frente al código
- La batería del cierre coincide con lo que he ejecutado (1041 / 1580 / 38 goldens / JUnit sin fallos).
- T001-T010 marcadas `[x]` y respaldadas por commits y tests.
- Una frase de `cierre.md` es más amplia que el código (hallazgo 2).

## Hallazgos
1. **[medio]** (**repetido**: misma clase que el hallazgo 2 del QA anterior, «nada comprueba que el disparador esté conectado») El cableado `syncSchedulerProvider -> onRedRecuperada -> revocarPendiente()` no tiene guardia. El test del planificador solo comprueba que invoca el callback que él mismo recibe.
   - Pasos: sustituir `unawaited(ref.read(authRepositoryProvider).revocarPendiente())` por `null` en `apps/app/lib/sync/sync_scheduler.dart`, y ejecutar `flutter test test/sync test/core test/features/auth`.
   - Esperado: algún test falla. Obtenido: 414 aprobados.
   - Guardia propuesto: test con `ProviderContainer`, almacén pendiente `MemoryRefreshStorage('R1')`, adaptador que responde a `/auth/refresh` y `/auth/logout`, y `syncSchedulerProvider` real con conectividad simulada (o inyectando el flujo); al pasar `none` y luego `wifi` debe haber una llamada a `/auth/logout` y el apunte vacío. Anotarlo en la fila de `reglas-de-errores.md` (la fila 92 ya afirma que este camino está cubierto).
2. **[medio]** El reintento «al volver la red» solo ocurre con sesión activa. `cerrarSesion()` llama a `syncScheduler.stop()`, que cancela la suscripción a la conectividad; si se cierra sesión sin red y la app se queda en la pantalla de acceso (Windows abierto días), la red vuelve y nadie reintenta hasta el siguiente inicio de sesión o arranque. Es justo el caso del hallazgo 1 original, ahora con ventana acotada pero no cerrada. `reglas-de-errores.md` lo dice bien («con la sesión activa»); `cierre.md` dice «al volver la red» sin esa condición.
   - Esperado: ajustar el texto de `cierre.md` o escuchar la red también sin sesión (p. ej. un temporizador o suscripción propia mientras haya apuntes).
   - No exige guardia nuevo si solo se corrige el texto.
3. **[leve]** `_revocando ??=` descarta un disparador que llega con una pasada en vuelo. Si esa pasada trabaja sin red (esperando el tiempo máximo de Dio) y la red vuelve en ese rato, el reintento de la vuelta de red se pierde, y un apunte añadido durante la pasada espera al siguiente disparador. Mismo tipo de ventana que el hallazgo 2, sin pérdida de datos.
4. **[leve]** Carrera de milisegundos entre `_anotarRevocacion` y la escritura de `_revocarTodas` (ambas leen, modifican y escriben el mismo valor con `await` entre medias): un cierre sin red que coincida con el final de una pasada podría perder el apunte nuevo. Requiere cerrar sesión sin red en el instante exacto en que acaba una pasada; se acepta, anotado por si se quiere serializar con un cerrojo.
5. **[leve]** Se mantienen los leves 3, 4 y 5 del informe anterior (otros 4xx persistentes, marca de sesión caducada tras cierre voluntario en vuelo, mutex `Local\`), ya reconocidos en `cierre.md`.

## Conclusión
Los dos medios del informe anterior están corregidos en lo esencial (lista de apuntes, reintento tras login y en `iniciar()`, guardias que fallan al romperlos), pero el tercer disparador queda sin guardia (hallazgo 1, repetido). Corregirlo con el test propuesto y revisar la frase de `cierre.md` (hallazgo 2); después QA solo repite ese test y el cierre pasa a PASS. T008 y T009 sin objeciones.
