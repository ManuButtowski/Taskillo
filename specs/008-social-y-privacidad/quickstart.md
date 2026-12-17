# Quickstart: comprobar la spec 008 (social y privacidad)

Guion de verificación de extremo a extremo. Contratos en [contracts/api.md](contracts/api.md) y
reglas en [research.md](research.md). Resultados en
`.claude/informes/008-social-y-privacidad/verificacion.md` (Desarrollo, T027) y la auditoría de
privacidad en el informe de cierre de QA.

## Preparación

```bash
cp .env.example .env            # si no existe; RANKING_LATE_DAYS=7
pnpm install
docker compose up -d postgres mailpit
pnpm db:migrate                 # aplica la 0007
pnpm dev                        # API en http://localhost:3000
```

Tres cuentas de prueba (registro normal o el ayudante de tests): `ana`, `beto` y `caro`. En Git
Bash, un token por cuenta en `$TA`, `$TB`, `$TC` (respuesta de `/auth/login`). Ayudante:

```bash
api() { curl -s -w '\n%{http_code} %{size_download}\n' -H "Authorization: Bearer $1" \
  -H 'Content-Type: application/json' "http://localhost:3000/api/v1$2" "${@:3}"; }
```

## A. Amigos (US1)

1. `api $TA /friends/requests -d '{"username":"beto"}'` → `403 social_disabled` (lo social viene
   apagado, US2-1).
2. Encender lo social en las tres: `api $TX /me -X PATCH -d '{"socialEnabled":true}'`.
3. Ana busca a Beto: `api $TA /social/lookup -d '{"username":"beto"}'` → 200 con `relation: none`.
4. Ana envía y Beto acepta: `POST /friends/requests`, `GET /friends` en Beto (`incoming`),
   `POST /friends/requests/<idAna>/accept`. Los dos se ven en `friends`.
5. Solicitudes cruzadas: Ana y Caro se envían a la vez (dos `curl &`) → una sola amistad.
6. Rechazo: Caro solicita a Beto, Beto rechaza; Caro sigue viendo la solicitud en `outgoing`
   exactamente igual que antes (comparar el JSON).
7. Ana elimina a Beto (`DELETE /friends/<idBeto>`): desaparece de las dos listas.
8. En la app (Windows): Social > Amigos > Añadir amigo, buscar `beto`, Enviar; cronometrar desde la
   lista de amigos (SC-004, < 30 s).

## B. Privacidad del cuadrante (US2, US3; FR-009, FR-012, FR-013, FR-021)

1. Beto crea los grupos "Deporte" (visible), "Médico" (no visible, `OCUPADO`) y "Pareja" (no
   visible, `OCULTO`) y tareas de hoy con hora en cada uno y una sin grupo, con títulos y notas
   centinela (`SECRETO-…`). Activa compartir el cuadrante.
2. Ana: `api $TA "/friends/<idBeto>/schedule?date=$(date +%F)"` → solo "Deporte" con título; dos
   bloques `OCUPADO` (Médico y sin grupo); nada de "Pareja".
3. Oráculo manual: `| grep -ci secreto` → 0; ningún id del cuerpo existe en la base
   (`psql ... -c "select 1 from tasks where id = '<id>'"`).
4. Dos peticiones seguidas → los `id` de los bloques cambian.
5. Beto pasa "Deporte" a no visible desde la app (editor de grupo) → la siguiente petición de Ana ya
   lo da como `OCUPADO` (FR-011), sin sincronizar nada en el dispositivo de Ana.
6. Beto apaga compartir → 404 uniforme. Vuelve a encenderlo y apaga lo social → 404 uniforme y
   Beto desaparece de la lista de Ana y del ranking (SC-003).

## C. Rankings (US4; FR-014 a FR-019, SC-006)

1. Ana, Beto y Caro amigos entre sí, con copas esta semana en grupos visibles y no visibles.
2. `api $TA "/friends/ranking?period=week"` → ordenado por copas, empates por nombre, con racha.
3. `GET /friends/<idBeto>/cups?period=week` → grupos visibles con nombre y color; el resto en
   `others`; `total` igual a sus `cups` del ranking.
4. FR-019: con la base, retrasar la recepción de un completado de Beto
   (`UPDATE task_completions SET received_on = cup_date + 8 WHERE id = …`) → deja de contar en el
   ranking de Ana, sigue en las estadísticas de Beto. Equivalente con la app: en un dispositivo sin
   red, poner la fecha 10 días atrás, completar, volver a la fecha real y sincronizar.
5. Beto desmarca una copa de la semana pasada → `?date=<semana pasada>` la corrige.
6. Zona: Caro en `Pacific/Kiritimati`; sus copas cuentan por su día local.

## D. Bloqueo y enumeración (FR-001, FR-005, FR-010, SC-002)

1. Beto bloquea a Ana (`POST /blocks {"userId": idAna}`). Para Ana: buscar `beto`, solicitar,
   usar una invitación de Beto, ver su cuadrante y su desglose → el mismo 404 que con `noexiste`.
2. Comparar bytes: `api $TA /social/lookup -d '{"username":"beto"}' | sha256sum` frente a
   `'{"username":"noexiste_99"}'` y a un usuario con lo social apagado → mismo hash, mismo tamaño.
3. Once búsquedas en un minuto → la undécima da 429 exista o no el nombre.

## E. App sin conexión y datos residuales (R6)

1. Abrir Social con red (lista y ranking), cortar la red: se ven con "Sin conexión · actualizado el
   …"; enviar o aceptar está desactivado con "Necesitas conexión".
2. Cerrar sesión → en `shared_preferences` (Windows: `%APPDATA%\…\shared_preferences.json`; Android:
   `adb shell run-as dev.devkomp.taskillo cat shared_prefs/FlutterSharedPreferences.xml`) no queda
   `social_cache`. Igual tras apagar lo social y tras perder la sesión.
3. Iniciar sesión con otra cuenta en el mismo dispositivo → no ve nada de la anterior.

## F. Rendimiento (SC-005)

```bash
pnpm --filter api bench:ranking   # 200 amigos, un año de datos; escribe BENCH|ranking|…
```

Presupuesto del servidor: anual ≤ 500 ms (el resto hasta 2 s es red y pintado). En la app, abrir el
ranking anual con 200 amigos en Windows y en el emulador: < 2 s desde el toque.

## G. Tiempos del 404 (SC-002)

Script de T027 (`apps/api/scripts/timing-404.ts`, fuera de la CI): 200 peticiones de cada caso
(no existe, apagado, bloqueado, no amigo) por ruta, alternadas; medianas y percentil 90 dentro de
un ±10 % entre casos. Resultado en `verificacion.md`.

## H. Auditoría de privacidad de la Fase 4 (QA, cierre, con Opus)

Lista de pruebas adversarias de research R14 (enumeración, temporización, IDOR en cada ruta,
bloqueo, amigo eliminado, cambios entre consultas, oráculo en todas las respuestas con datos de
otros, datos residuales en la app y logs sin tokens ni nombres buscados). Cada una con su comando y
resultado en el informe de cierre.

## I. Enlace de invitación

1. Ana: Social > Añadir amigo > Invitar con un enlace > Copiar. El enlace es
   `http://localhost:3000/invitacion#…`. Abrirlo en el navegador: página genérica sin el nombre de
   Ana; en el log de la API no aparece el token.
2. Caro pega el enlace en Añadir amigo > Tengo una invitación → vista previa con Ana → Aceptar →
   amigas. Volver a usarlo → "La invitación no es válida o ha caducado." Revocar otra antes de
   usarla → igual.
3. Android (emulador): `adb shell am start -a android.intent.action.VIEW -d
   "http://10.0.2.2:3000/invitacion#<token>"` con la app sin sesión → inicio de sesión y después la
   vista previa (si T028 está hecha; si no, pegar el enlace).
