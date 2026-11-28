# T021 · Verificación de extremo a extremo · 2026-11-28

Recorrido de `quickstart.md` (escenarios 1 a 8) en local, hecho por Claude con permiso de
Manuel. Entorno: API con `pnpm dev`, PostgreSQL 16 y Mailpit en Docker, app Flutter en
Windows (debug y `--profile`) y en el emulador Android `Taskillo_Pixel` (API en
`10.0.2.2:3000`). La app de Windows se manejó con control del escritorio y la de Android
con `adb` (toques, `uiautomator dump` y capturas). Cada paso se contrastó con el log de la
API y con la tabla `task_groups` del servidor, no solo con la pantalla.

Cuentas: dos cuentas de prueba creadas para esta verificación en la base local (registro
por la API con el código de Mailpit). Sus credenciales no se guardan en el repositorio.

## Resultados por escenario

| # | Escenario | Resultado | Evidencia |
| :-- | :--- | :--- | :--- |
| 1 | Sin red: crear 3 grupos, reordenar, cambiar un color, borrar uno; cerrar y reabrir | OK | Android en modo avión y API parada: todo al instante; indicador "sin conexión" (nube tachada); tras `force-stop` y reabrir, la lista sigue igual. Windows: creación y reordenación con el asa al instante; tras reiniciar sin red el grupo creado sigue ahí. Ver anomalía A1 |
| 2 | Crear en el PC y cronometrar hasta verlo en Android (5 veces) | OK | 13,0 s · 27,4 s · 16,4 s · 25,1 s · 13,9 s (todas < 30 s). Medido desde el `push` del PC en el log de la API hasta que `uiautomator dump` del emulador contiene el nombre; el sondeo de la pantalla tarda ~2,3 s, así que cada medida es una cota superior |
| 3 | Android sin red crea, edita y borra; el PC borra otro; reconectar | OK | Servidor tras reconectar: `Movil` creado, `Medida1` en `#BA7D03`, `Medida2` y `Medida3` con `deleted_at`; Android y Windows muestran la misma lista (sin `Medida2` ni `Medida3`) |
| 4 | Los dos sin red editan el mismo grupo; reconecta primero el PC y luego Android | OK | Tras el PC: `Nombre_PC` versión 3. Tras Android: `Medida4Nombre_Movil` versión 4, y los dos dispositivos muestran el nombre de Android (el último en llegar) |
| 5 | Reordenar en el PC | OK | `Medida5` arrastrado al principio en Windows; Android muestra el mismo orden a los 30 s |
| 6 | `--profile`: de pulsar Guardar a ver el grupo, con y sin red | OK (ver nota) | Línea de tiempo del VM Service (Windows `--profile`). Con API: primer frame a +10,9 ms de Intro, ningún frame por encima de 3,0 ms. Sin API: primer frame a +14,3 ms, máximo 3,0 ms. La transición de vuelta a la lista dura 331–376 ms |
| 7 | Con cambios en cola, cerrar sesión | OK | Aviso "Cambios sin sincronizar" con 1 cambio; al confirmar, login; con otra cuenta, "Aún no tienes grupos". El grupo pendiente no llegó al servidor, como avisaba el diálogo |
| 8 | API parada con el PC conectado | OK | Indicador rojo con el texto "No se puede contactar con el servidor · 6 cambios pendientes", no "sin conexión" |

**Nota sobre SC-004 (escenario 6).** La app responde en un frame (11–14 ms) y la escritura
local no produce frames largos. Lo que tarda más de 100 ms es la animación de transición de
Material al cerrar el formulario (~330–376 ms), que es diseño y no espera. Si SC-004 se lee
como "el grupo está en la lista en menos de 100 ms", se cumple. Si se lee como "la pantalla
de la lista ha terminado de aparecer", la transición lo impide por diseño. Conviene que el
Director lo deje explícito al cerrar.

## Anomalías y deuda encontrada

- **A1 · Sesión no guardada en Windows (no reproducida).** En el primer arranque de la app
  de Windows se restauró la sesión de Manuel de la 001. Su `refresh` recibió un `500`
  porque la API no podía conectar con PostgreSQL, que acababa de arrancar
  (`ECONNREFUSED`). La app mostró el login, se entró con la cuenta de prueba y la app
  funcionó con ella. Sin embargo, `flutter_secure_storage.dat` y `shared_preferences.json`
  no cambiaron, y al reiniciar volvió a abrir la sesión de Manuel. En ese cambio de dueño,
  `ensureOwner` vació la base local, así que se perdieron los cambios sin subir de la
  cuenta de prueba (comportamiento correcto ante un cambio de dueño). Después de cerrar
  sesión y volver a entrar, el login sí se guardó (ficheros actualizados a las 19:16) y la
  sesión sobrevivió a dos reinicios. No se ha podido reproducir. Hipótesis: un estado
  intermedio tras el `500` del `refresh` en el arranque. Hay que investigarlo con un test
  del controlador de sesión: arranque con un `refresh` que falla con 5xx, login de otra
  cuenta y comprobación de que se persisten tokens y perfil. **Gravedad media**: si se
  repite, la app abre la cuenta anterior y vacía la base local.
- **A2 · La API responde `500` en `/auth/refresh` si PostgreSQL no acepta conexiones.**
  Sería más correcto un `503` (servicio no disponible) para que la app lo trate como fallo
  temporal. Leve.
- **A3 · Texto del aviso de cierre con un cambio:** "Tienes 1 cambio sin sincronizar; si
  cierras sesión se perderán." Con 1 debería decir "se perderá". Leve.
- **A4 · En la versión debug de Windows, la cinta DEBUG tapa el indicador** en la pantalla de
  Grupos (está debajo; el tooltip aparece al pasar el ratón). No afecta a release ni a
  profile. Solo informativo.
- **A5 · Herramienta:** el emulador ignora `input draganddrop`; reordenar con `adb` necesita
  `input motionevent DOWN/MOVE/UP` con una pausa de pulsación larga. Útil para las
  siguientes verificaciones.

## Estado al terminar

- La cuenta `prueba002b` tiene un grupo `Persiste` pendiente de subir en Windows (la API
  quedó parada al terminar el escenario 1).
- Las apps de Windows y Android siguen abiertas, la API parada, y Docker con PostgreSQL y
  Mailpit en marcha.
