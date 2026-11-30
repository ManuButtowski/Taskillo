# Rendimiento · 004-lista-calendario-cuadrante · 2026-11-30

Alcance: T015 (SC-001, SC-002, SC-003 de la 004; D20 de la 002 = SC-004 de la 002; D4: la
sincronización no cambia). Las medidas salen del banco `apps/app/benchmark/rendimiento_main.dart`,
que monta las pantallas reales (`TodayScreen`, `CalendarScreen`, `DayScreen`, `GroupsScreen`) en
modo `--profile`, con una base temporal en fichero abierta en segundo plano (como la de la app) y
estos datos: 50 recurrentes (20 diarias, 20 semanales, 10 mensuales, con hora y duración, desde
hace 60 días), 15 puntuales de hoy (la mitad con hora), 5 sin fecha y 5 grupos. Sin red.

Cómo repetirlo (desde `apps/app`):
`flutter run -d windows --profile -t benchmark/rendimiento_main.dart` (o `-d <android>`); las
líneas `BENCH|...` salen por la consola y el proceso termina solo.

## Resultado

| Criterio | Windows (perfil) | Emulador Android (perfil) | Estado |
| :--- | :--- | :--- | :--- |
| D4: `sync_scheduler.dart` y `sync_engine.dart` sin cambios respecto a `main` | `git diff main` vacío; ningún commit de la rama toca `lib/sync` | - | Cumplido |
| SC-001: lista de Hoy visible < 1 s (5 medidas) | 5,8 a 29,3 ms; medianas 14,4 y 19,8 ms (2 pasadas) | 13,5 a 30,3 ms; mediana 15,0 ms | Cumplido en lo medido (ver límites) |
| SC-002: completar < 100 ms (5 medidas) | 20,3 a 45,8 ms; medianas 34,1 y 24,6 ms | 43,8 a 50,7 ms; mediana 46,0 ms | Cumplido |
| SC-003: mes con 50 recurrentes sin frames > 16 ms | 24 saltos de mes: 1 fotograma de 17,8 ms de 49 (pasada 1) y 0 de 51 (pasada 2); cambio mes/semana: máx. 26,7 ms (3 de 37) y 0 de 40 | 48 de 49 fotogramas por encima de 16,7 ms (mediana 20,6 ms) | Windows: cumplido. Android: **no confirmado** (ver límites) |
| SC-003: desplazamiento del cuadrante | 1005 y 1007 fotogramas; p99 6,1 a 7,3 ms; 2 o 3 por encima de 16,7 ms (máx. 27,5 y 28,3 ms, el arranque de la animación) | 906 fotogramas; mediana 20,4 ms; 684 por encima de 16,7 ms (raster p50 15,4 ms) | Windows: cumplido. Android: **no confirmado** |
| D20 de la 002 (SC-004 de la 002): crear un grupo < 100 ms hasta el primer fotograma | 14,1 a 34,7 ms | 15,7 a 33,0 ms | Cumplido |

Tiempos de construcción (hilo de interfaz, código nuestro) en el emulador: mes `build` p50 3,5 ms
y máximo 10,3 ms; cuadrante `build` p50 1,6 ms y máximo 5,0 ms. Ningún `build` supera 16,7 ms salvo uno de 16,7 ms al pasar de mes a semana (Windows, pasada 1), en
ninguna otra medida. El cuadrante construye solo los bloques visibles (34 en Windows, 25 en el
emulador).

## Medidas reales y límites

Medido de verdad (cifras copiadas de la salida del banco): lo de las tablas, en Windows 11
(Build 26300, `--profile`, dos pasadas) y en el emulador `Taskillo_Pixel` (Android 16, x86_64,
`--profile`, una pasada, GPU del anfitrión).

- **El emulador no es un móvil.** Sus fotogramas tardan unos 20 ms **también en pantallas
  triviales**: el mes (20,6), la semana (20,5) y el cuadrante (20,4) dan la misma mediana, y el
  tiempo lo domina el raster (13 a 15 ms), no el `build`. Eso indica el coste de emular la GPU y no
  un problema del mes. Por eso SC-003 en Android queda **pendiente de medir en un móvil real**
  (T017 o la verificación manual); no se da por cumplido ni por incumplido.
- **Optimización:** no hacía falta. En Windows el mes no supera los 16,7 ms salvo un fotograma
  aislado de 17,8 ms en una pasada y ninguno en la otra; el `build` del mes nunca pasa de 10 ms.
  No se ha tocado el proveedor ni las celdas.
- **SC-001 mide montar la pantalla con la base ya abierta**, hasta el primer fotograma con filas.
  No incluye el arranque en frío de la app (apertura de la base, restauración de la sesión,
  zona horaria): ese tiempo queda para la verificación manual.
- **"Con y sin conexión":** el banco no usa la red, así que mide el caso sin conexión. La lista del
  día lee solo la base local y `sync_scheduler.dart` y `sync_engine.dart` no cambian (D4), por lo
  que no hay camino por el que la red intervenga; aun así, la medida con la API arriba y la
  sincronización en marcha queda para la verificación manual.
- "Completar" se mide desde el cambio de la casilla (el mismo manejador que el toque) hasta el
  primer fotograma con la casilla marcada. No incluye el dedo ni el ratón.
- Una primera versión del banco daba esperas de 8 s al completar: era un fallo del propio banco
  (un `ProviderContainer` creado a mano y pasado a `UncontrolledProviderScope` no recibe el
  `vsync` de Riverpod y retrasa las notificaciones). Se corrigió montando un `ProviderScope`
  real, como la app, y las cifras de arriba son todas de esa versión. La app no tiene ese fallo.

## Pendiente

- SC-003 (mes con 50 recurrentes y desplazamiento del cuadrante) en un móvil Android real,
  con DevTools o `--profile`.
- Arranque en frío hasta ver la lista y la lista con conexión y sincronización activa (T017).

## Decisión sobre el banco

Se queda en `apps/app/benchmark/` (fuera de `lib/` y `test/`, pasa `flutter analyze`, no lo
compila la app ni la CI). Sirve para repetir las medidas en un móvil y en futuras specs.
