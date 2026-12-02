# Quickstart: Pasada de pulido tras la 004

Guiones de las pruebas que solo puede hacer Manuel (tareas `[MANUEL]`, T031 a T038). No bloquean
el cierre de la pasada, pero T031 y T033 son obligatorias antes del primer despliegue. Apuntar el
resultado de cada una (pasa o no, y qué se vio) en
`.claude/informes/pulido-tras-004/verificacion-manual.md`, con fecha y dispositivo.

## T031 · Instancia única en Windows (PU-03)

Requisito: `flutter build windows --release` desde `apps/app` (el ejecutable queda en
`apps/app/build/windows/x64/runner/Release/taskillo.exe`). Si la ruta del repositorio es larga
(worktree), compilar desde una unidad corta con `subst` para no pasar de 260 caracteres.

1. Abrir `taskillo.exe` e iniciar sesión. Mirar: la ventana se abre normal.
2. Con la ventana visible y detrás de otra aplicación, volver a lanzar `taskillo.exe`. Mirar: no
   aparece una segunda ventana ni un segundo icono en la barra de tareas; la ventana existente
   pasa al frente; el segundo proceso termina solo (comprobar en el Administrador de tareas que
   solo hay un `taskillo.exe`).
3. Minimizar la ventana y lanzar `taskillo.exe` otra vez. Mirar: la ventana se restaura y queda
   al frente.
4. Cerrar la app (no minimizar) y lanzarla de nuevo. Mirar: abre normalmente (el mutex se libera al
   salir).
5. Con la sesión de otro usuario de Windows abierta a la vez (opcional): cada sesión tiene su
   propia instancia (el mutex es `Local\`).

Apuntar: pasa o no cada paso y, si falla, qué se vio. Cierra V1 de la 004.

## T032 · SC-001 de la 001 con cronómetro (S7)

Mide que crear una cuenta y entrar lleva menos de 2 minutos, incluido recibir el código y escribirlo.

1. Preparar un correo nuevo que no esté en uso y la API con Mailpit (o el correo real si es el
   entorno desplegado). Tener a mano la bandeja donde llega el código.
2. Poner el cronómetro en marcha al pulsar "Crear cuenta" y pararlo al ver la pantalla de Hoy ya
   con la sesión iniciada. Incluir el tiempo de abrir el correo y escribir el código.
3. Repetir 3 veces con correos distintos.

Resultado esperado: cada medida por debajo de 120 s. Apuntar las tres y en qué paso se fue más
tiempo. Si supera 2 min de forma estable (dos de tres o más), se abre una tarea para revisar la UX
del paso 2 (código y contraseña).

## T033 · SC-003 y arranque en frío en el móvil Android (T015 de la 004, antes del primer despliegue)

Requisito: móvil Android real conectado por USB con depuración activada (`flutter devices` lo lista).
Desde `apps/app`:

1. `flutter run -d <android> --profile -t benchmark/rendimiento_main.dart`. El banco monta las
   pantallas con una base temporal (no toca la base real) y escribe líneas `BENCH|...` en la salida.
   Copiar esas líneas.
2. Mirar en ellas el mes con 50 tareas recurrentes y el desplazamiento del cuadrante. Esperado: sin
   frames por encima de 16 ms (SC-003 de la 004).
3. Arranque en frío: instalar la app normal con `flutter run -d <android> --profile`, iniciar sesión
   y dejar unas tareas en Hoy. Con el móvil en modo avión, matar la app y cronometrar desde pulsar
   el icono hasta ver la lista del día. Repetir 3 veces. Esperado: menos de 1 s.
4. Repetir el paso 3 con conexión.

Apuntar las líneas `BENCH`, el modelo del móvil y los tiempos de arranque. Si no cumple, la
optimización es lo primero de la siguiente pasada. Si cumple, marcar T015 de
`specs/004-lista-calendario-cuadrante/tasks.md` y anotarlo en
`.claude/informes/004-lista-calendario-cuadrante/cierre.md`.

## T034 · Sonido de la notificación en Windows

1. Con la app abierta en Windows, crear una tarea con alarma dentro de 2 minutos; volumen del equipo
   subido y sin "No molestar" ni asistente de concentración.
2. Esperar a la hora. Mirar y oír: aparece la notificación y suena.
3. Repetir con la ventana minimizada.

Resultado esperado: se ve la notificación y se oye el sonido en las dos situaciones. Apuntar si
suena o no. Si no suena, se abre tarea nueva para revisar el elemento `<audio>` de la notificación.

## T035 · Alarmas en Android: sesión caducada, permiso y TalkBack (PU-09, PU-10, H6)

Requisito: móvil Android con la app instalada y sesión iniciada, y el PC con la misma cuenta.

1. **Sesión caducada (PU-09).** Crear una tarea con alarma dentro de 5 minutos y otra a más de 20
   minutos. Desde el PC, "Cerrar sesión en todos los dispositivos". En el móvil, dejar la app
   abierta y esperar a que muestre el inicio de sesión (hasta 15 minutos: la app no se entera de
   la revocación hasta que caduca el token de acceso; en la prueba tardó 651 s). Apuntar a qué
   hora apareció. Esperado: las alarmas que caen antes de ese momento **pueden sonar, es por
   diseño**; la posterior se cancela y no suena.
2. **Permiso de alarmas exactas (PU-10).** Iniciar sesión otra vez y crear una tarea con alarma
   dentro de 10 minutos. En Ajustes, Aplicaciones, Taskillo, "Alarmas y recordatorios", quitar el
   permiso, esperar un minuto, devolverlo y volver a abrir la app. Esperado: la alarma suena a su
   hora (se reprograma al volver a primer plano).
3. **TalkBack (H6).** Activar TalkBack y abrir el calendario (Semana y Mes). Recorrer los días de la
   semana. Esperado: cada día se anuncia con su nombre completo y fecha, no solo la inicial, y los
   controles tienen nombre. Apuntar lo que se lee.

Apuntar el resultado de cada punto por separado.

## T036 · Base local movida en Windows (PU-07)

Requisito: un ejecutable de la versión anterior con datos locales (tareas y grupos) en
`Documentos\taskillo.sqlite`; si no hay, crearlos con la versión anterior antes de actualizar.

1. Cerrar la app. Comprobar que existe `Documentos\taskillo.sqlite` (y quizá `-wal` y `-shm`).
2. Abrir la versión nueva (`flutter build windows --release`) con la misma cuenta. Esperado: las
   tareas y los grupos siguen ahí.
3. Cerrar la app y mirar `Documentos`. Esperado: `taskillo.sqlite`, `-wal` y `-shm` ya no existen
   allí. La base está en el directorio de soporte de la app (buscar `taskillo.sqlite` en
   `%APPDATA%`).
4. Abrir de nuevo. Esperado: los datos siguen y no reaparece nada en `Documentos`.

Apuntar si la migración conservó todo y dónde quedó el fichero.

## T037 · Pasada visual en móvil y PC (PU-18 a PU-25)

En móvil y en PC recorrer Hoy, Cuadrante, Calendario (Mes y Semana), Sin fecha, Grupos (lista y
formulario), formulario de tarea y Perfil, con cada ajuste:

1. **Tema oscuro:** textos legibles; los días de otro mes del calendario se distinguen; el color de
   cada grupo se ve en los dos temas y el icono de grupo acompaña al color.
2. **Letra al 130 %** (accesibilidad del sistema): nada se corta ni se solapa; probar también los
   formularios de cuenta (inicio de sesión, registro, cambiar correo) y el de tarea.
3. **Foco con teclado en Windows:** con Tab y Mayús+Tab recorrer cada pantalla; el aro de foco se ve
   en todos los controles. En el mes, las flechas mueven el foco por semanas; tras pulsar un hueco
   del cuadrante el foco queda en un sitio razonable.
4. **Bloques cortos y mes:** una tarea de 15 min y otra a las 16:15 con marca a las 16:00: el título
   del bloque no queda tapado y el bloque se puede tocar (al menos 32 dp). En el mes aparece "+N"
   cuando hay más tareas de las que caben.
5. **Mes a Semana:** con un día seleccionado, Semana abre la semana de ese día; sin selección, la de
   hoy si está en el mes; si no, la primera.

Apuntar cada pantalla que falle, con el ajuste y, si se puede, una captura.

## T038 · SC-001 de la 002 y arranque sin red (D4; T022 tocó `sync_scheduler.dart`)

Requisito: PC con Windows y móvil Android con la misma cuenta, los dos con la app abierta y con
conexión, con el sondeo normal. Una tarea sin completar visible en Hoy en ambos.

**Medidas (3, cada una de 30 s o menos).**

1. Con el cronómetro, completar la tarea en el PC y pararlo al verla completada en el móvil, sin
   tocar el móvil.
2. Repetir con otra tarea.
3. Repetir una tercera vez.

Resultado esperado: cada medida de 30 s o menos (referencia anterior: 27,4 s como máximo, margen
estrecho). Apuntar las tres. Si alguna pasa de 30 s, no se acepta y se revisa el planificador.

**Arranque sin red y recuperación (1 prueba).**

4. Cerrar la app en el móvil, ponerlo en modo avión y abrirla. Esperado: arranca desde la base local
   y el indicador de sincronización muestra "sin conexión" desde el primer momento.
5. En el PC, completar una tarea. Quitar el modo avión en el móvil y cronometrar. Esperado: el ciclo
   se lanza al volver la red, sin esperar al sondeo de 25 s; la tarea aparece completada en pocos
   segundos y el indicador pasa a sincronizado.

Apuntar las tres medidas y el tiempo del paso 5.
