# Verificación de la spec 007 en Windows y emulador Android (T021)

Fecha: 2026-12-16. Rama `007-gamificacion`. Hecha por Desarrollo (Sonnet) con la app de Windows en modo
depuración (`flutter run -d windows`) y el AVD `Taskillo_Pixel` (Android 16, `-read-only`, 1080x2400) contra
la API local reconstruida (`docker compose up -d --build api`, migración 0006 ya aplicada). Escenarios B y C
de `specs/007-gamificacion/quickstart.md`. Capturas en `capturas/`.

## Cuenta y datos de prueba

Cuenta local `verif007@example.test` creada por la API (código de verificación leído de Mailpit), con dos
grupos (Casa, Trabajo), 25 tareas para hoy y dos recurrentes diarias (Meditar, Informe) con 48 completados
de los últimos 60 días sembrados por `POST /sync/push` (los días 8 y 9 antes de hoy sin completar, para
cortar la racha). Esa siembra y los completados "de otro dispositivo" usan la misma API que la app. La
interfaz se usó para iniciar sesión, completar, desmarcar, cambiar la meta, filtrar y mirar las pantallas.
Al acabar se borró la cuenta de la base (cascada; 0 filas huérfanas) y sus tres correos de Mailpit, y los
ficheros temporales con la contraseña.

## Qué funciona (con capturas)

| Escenario | Resultado |
| :--- | :--- |
| B2: completar tareas y ver la copa | Tres completadas: cada fila con su trofeo y cabecera "27 tareas · 3 hechas · 3 copas". Perfil 51 copas (48 sembradas + 3), racha actual 8 días, máxima 12, completadas 51. Coincide con lo sembrado (días 8 y 9 cortan la racha en 8; el tramo más largo es de 12). `win-amplio-oscuro-hoy-3-copas.jpg`, `win-amplio-oscuro-perfil-copas.jpg` |
| Tope de 20 | 22 completados más desde otro dispositivo (API): el servidor deja 20 copas (17 de los nuevos + las 3 de la app, por hora) y las 5 últimas a 0. Windows y Android muestran "25 hechas · 20 copas" y sin trofeo las que pasan del tope. `win-amplio-oscuro-tope-20-copas.jpg`, `and-compacto-claro-hoy-20-copas.png` |
| Desmarcar (C2, SC-002) | Desmarcar en Windows una de las 20 primeras: sigue en 20 (la 21.ª gana la copa) y Android lo recibe. Desmarcar en Android la 08: la base queda en 23 completados vivos y 20 copas, y Windows lo refleja tras sincronizar. `win-amplio-oscuro-desmarcado-sigue-20.jpg`, `win-amplio-oscuro-sincroniza-desmarcado-android.jpg` |
| Sin conexión (B3, Android) | Con wifi y datos apagados (`svc`): desmarcar 4 y completar 1 funciona; la fila nueva sale con trofeo de contorno "pendiente de confirmar" y "Sin subir", la cabecera "20 copas · pendiente". Perfil y Estadísticas sin red muestran "Pendiente de confirmar" y el gráfico del día con la parte provisional y su leyenda; el ranking dice "· pendiente". Las consultas con `json_each` funcionan en Android real (QA bloque 3, hallazgo 5). Al reconectar (unos 45 s), la base queda en 20 completados y 20 copas y la fila lleva el trofeo relleno. `and-compacto-claro-offline-copa-provisional.png`, `and-compacto-claro-perfil-offline-pendiente.png`, `and-compacto-claro-estadisticas-offline-provisional.png`, `and-compacto-claro-racha-ranking-offline.png`, `and-compacto-claro-reconectado-copa-confirmada.png` |
| Cambiar la meta (B5) | En Windows: 1 a 3, "Desde mañana: 3 copas" y la racha de hoy sigue en 8. Sin red (Android): aviso "Sin conexión. Cambiar la meta necesita conexión..." y no se guarda. `win-amplio-oscuro-estadisticas-anio.jpg`, `and-compacto-claro-meta-sin-red-aviso.png` |
| Gráficos y filtro (B4) | Mes (con semanas parciales en los bordes: 1-6, 7-13, 14-20, 21-27, 28-31) y Año; el filtro por grupo (Casa: 14 copas en diciembre) cambia el gráfico y no la racha ni el ranking. Ranking Siempre: Casa 43 + Trabajo 25 = 68 = total del Perfil. `win-amplio-oscuro-estadisticas-mes.jpg`, `win-amplio-oscuro-estadisticas-filtro-casa.jpg`, `win-amplio-oscuro-estadisticas-anio-68-copas.jpg` |
| Widget y notificación de la 006 (C3) | Con el widget en la pantalla de inicio, completar Tarea 17 desde él: desaparece al instante y el servidor la recibe (con el día lleno, sin copa; tras dos desmarcados desde otro cliente el servidor le reparte la copa). Completar Tarea 08 con el día en 19: copa 1. "Completar siguiente" de la notificación "Tareas de hoy" completa Tarea 24 (21.ª del día: 0 copas, cuenta como completada: Perfil 68 copas, 69 completadas). Windows recibe todo por sincronización. `and-widget-tras-completar-tarea-17.png`, `and-widget-tras-completar-tarea-08.png`, `and-notificacion-tareas-de-hoy.png` |
| Tema claro y oscuro | Los dos en Windows (Estadísticas y Perfil) y en Android (Calendario, Perfil, Estadísticas). |
| Anchos y letra (B7) | Windows amplio (>= 1100 dp, dos columnas), medio (una columna con raíl) y compacto (barra inferior): `win-amplio-claro-estadisticas-mes.jpg`, `win-medio-claro-estadisticas.jpg`, `win-compacto-claro-estadisticas.jpg`. Android compacto con letra al 130 % en oscuro, sin desbordes en Perfil, Estadísticas ni ranking (las etiquetas de la barra inferior "Calendario" y "Cuadrante" quedan justas pero enteras): `and-compacto-oscuro-letra130-*.png`. |

## Lo que no se probó

- **B1 (usuario nuevo, estado vacío)**: la cuenta de pruebas ya tenía datos; lo cubren los tests de widget y los goldens.
- **B6 (mover tarea de grupo, borrar grupo, borrar tarea)**: no se hizo a mano; lo cubren los tests de la API y de las consultas de la app.
- **Windows sin red**: no se paró el contenedor `api` (lo usa Manuel); la prueba sin red se hizo en Android apagando wifi y datos.
- **C1 con 20 + 2 completados hechos desde la interfaz**: los completados hasta 20 se hicieron en parte por la API (otro dispositivo) por no repetir 22 pulsaciones; la regla y su resultado en los dos dispositivos son los mismos.
- **Ancho medio en Android, escritorio con letra al 130 %, TalkBack** y **T022** (móvil real, SC-004 con tres años de datos): quedan para Manuel.
- **Notificación**: solo Android 16 del AVD (con aviso de permiso ya concedido); Android 12 a 14 sigue pendiente (T031 de la 006).

## Fallos y observaciones (ninguno bloquea)

1. **(Leve, a valorar) Cifra de copas del día sin red tras desmarcar.** Estando sin conexión, tras desmarcar 4 de las 20 copas la cabecera dice "16 copas" aunque quedan 19 completados: las 3 que estaban a 0 por el tope no suben hasta que las reparte el servidor, y solo al añadir un completado provisional la app reestima el día entero ("20 copas · pendiente"). Pasos: con un día lleno (23 hechas, 20 copas), apagar la red, desmarcar 4 de las que tienen trofeo y mirar la cabecera del día; completar otra y volver a mirar. Es coherente con "la copa la decide el servidor", pero las dos cifras no encajan entre sí.
2. **(Leve, anterior a la 007) Perfil > Dispositivos** muestra "No hay conexión a internet" tras haber estado sin red, aunque ya haya conexión, hasta pulsar "Reintentar". Pasos: abrir Perfil en Android, apagar la red, reabrir Perfil (error), volver a encender la red y volver a mirar.
3. **(Observación)** `POST /auth/login` limita por intentos (`429 rate_limited`) tras unas pocas llamadas seguidas; lo noté con los guiones de prueba, no con la app.
4. La base local de Windows tenía una sesión anterior (cuenta `qa_004`); se cerró la sesión para entrar con la de pruebas, y también se cerró la de pruebas al acabar.

## Estado del entorno

Se arrancaron y se pararon: `flutter run` de Windows y de Android, `taskillo.exe`, y el emulador (`adb emu kill`). Los contenedores `postgres` y `mailpit` estaban parados y los arranqué; el `api` se reconstruyó (`--build`). Los tres siguen en marcha.
