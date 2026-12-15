# Quickstart · 007 Gamificación personal

Guion para comprobar la spec de punta a punta. Detalles en `contracts/api.md`, `data-model.md` y
`research.md`. Desde la raíz, en Git Bash.

## Preparación

```bash
cp .env.example .env                    # una vez; DAILY_CUP_CAP=20 viene de ejemplo
pnpm install
docker compose up -d postgres mailpit
pnpm db:migrate                         # aplica la 0006 (copas, relleno de los completados previos)
pnpm test && pnpm contrato              # el contrato no debe cambiar tras regenerarlo
cd apps/app && flutter pub get && dart run swagger_parser && dart run build_runner build
flutter test --exclude-tags golden
```

## A. Servidor (automatizado; `pnpm test`)

1. **Tope y desmarcado** (`apps/api/test/cups/`): 22 completados en un día → 20 copas, las 2 de
   hora más tardía a 0. Desmarcar una de las primeras → la 21.ª pasa a 1 (total 20) y su
   `serverSeq` sube. Desmarcar otra → 19.
2. **Dos clientes** (`apps/api/test/routes/sync-two-clients.test.ts`): el cliente A desmarca; el
   cliente B hace `pull` y recibe la fila que ganó la copa con su `pointsAwarded = 1`.
3. **Concurrencia**: dos `push` simultáneos de 15 completados del mismo día → exactamente 20.
4. **El cliente no manda**: un `push` con `pointsAwarded: 1` en la entrada de un completado por
   encima del tope deja 0.
5. **Zona**: Europe/Madrid, 23:59 y 00:01 → dos días; último domingo de octubre → un solo día.
6. **Relleno de la 0006**: una base con completados creada con las migraciones hasta la 0005, al
   migrar, tiene `cup_date` y copas según la regla, sin pasar el tope.
7. **Purga**: una tarea borrada hace 100 días con completados vivos no se purga y sus copas
   siguen; sus completados desmarcados sí.

## B. App en Windows contra la API local

```bash
pnpm dev                                                   # otra terminal
cd apps/app && flutter run -d windows --dart-define=API_BASE_URL=http://localhost:3000
```

1. Usuario nuevo, sin copas: Perfil → "Tus copas" a cero → "Ver estadísticas" → estado vacío
   que explica cómo ganar copas (US3-6).
2. Completar 3 tareas hoy: cada fila muestra su trofeo; la cabecera del día dice "3 copas";
   Perfil → 3 copas, racha 1 (US1-1, US2-2).
3. **Sin red** (parar `pnpm dev`): completar otra → trofeo de contorno "pendiente de confirmar";
   en Estadísticas el día sale con la barra provisional y la leyenda. Volver a arrancar la API →
   tras sincronizar, el trofeo se rellena (US1-6, US3-5).
4. Estadísticas: cambiar Mes ↔ Año, mes anterior y siguiente; elegir un grupo con un toque
   (desde el Perfil, 2 toques: SC-005); la suma de grupos y "Sin grupo" en el ranking
   "Siempre" coincide con el total (US3).
5. Cambiar la meta diaria a 3 → "Se aplica desde mañana"; la racha de hoy no cambia (US2-5). Sin
   red, el cambio da un aviso y no se guarda.
6. Mover una tarea de grupo → sus copas pasan al grupo nuevo en el ranking (FR-014). Borrar un
   grupo dejando sus tareas → sus copas pasan a "Sin grupo". Borrar una tarea completada → el
   total no baja.
7. Ancho: compacto (< 600 dp), medio y amplio (≥ 1100 dp, dos columnas). Letra al 130 % a 360
   dp sin desbordes.

## C. Dos dispositivos (Windows + emulador Android)

```bash
flutter run -d <android> --dart-define=API_BASE_URL=http://10.0.2.2:3000
```

1. Misma cuenta en los dos. Completar 20 en Windows y 2 en Android → 20 copas en los dos tras
   sincronizar (SC-001).
2. Desmarcar en Android una de las 20 primeras → Windows, tras su sincronización (30 s o al
   volver a primer plano), sigue en 20 y la tarea que ganó la copa la muestra (SC-002).
3. **Widget** (spec 006): completar desde el widget con la app cerrada → al abrir la app, el
   completado tiene copa provisional o ya confirmada; las reglas son las mismas (US1-5).

## D. Rendimiento (SC-004)

- Automatizado: `apps/app/test/features/stats/stats_rendimiento_test.dart` (21 900 completados,
  base en memoria, presupuesto de 300 ms).
- En el móvil real **[MANUEL]**: con la base de prueba de 3 años generada por el test (o el banco
  de la 004 ampliado), abrir Estadísticas sin red y medir < 1 s desde el toque hasta ver el
  gráfico (cronómetro o `BENCH|`). Resultado en `.claude/informes/007-gamificacion/`.
- En ese mismo móvil, comprobar que las estadísticas salen con algún día **provisional** (completar
  sin red): sus consultas usan `json_each` de SQLite, comprobado en Windows y Linux pero no en un
  Android real (QA del bloque 3, hallazgo 5). Si fallara, el resumen o el mes no cargarían.

## E. Lo que debe seguir igual

- `pnpm test`, `flutter test --exclude-tags golden`, `scripts/goldens.sh --check`, la CI.
- Widget y notificación de Android sin cambios visibles.
