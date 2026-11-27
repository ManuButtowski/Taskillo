# Quickstart · 002-grupos-y-sincronizacion

Guía para comprobar la spec de extremo a extremo. Comandos generales en `CLAUDE.md`
("Comandos"); diseño en `research.md`, `data-model.md` y `contracts/api.md`.

## Preparación

```bash
cp .env.example .env               # si no existe
pnpm install
docker compose up -d postgres mailpit
pnpm db:migrate                    # aplica 0001 y 0002
pnpm dev                           # API en http://localhost:3000
cd apps/app && flutter pub get && dart run build_runner build --delete-conflicting-outputs
```

Una cuenta creada con la 001 en los dos dispositivos (misma cuenta).

## Tests automáticos

```bash
pnpm test                          # API: esquema, push, pull, purga, rutas, dos clientes
pnpm typecheck && pnpm contrato    # contrato al día (git diff vacío)
cd apps/app && flutter analyze && flutter test
dart run build_runner build --delete-conflicting-outputs && git diff --exit-code lib/
```

Esperado: todo en verde; los tests del protocolo (principio VII) cubren idempotencia,
conflictos, borrados con un dispositivo sin conexión, paginación, cerrojo por usuario,
purga y `410`.

## Escenarios manuales (Windows + emulador Android)

PC: `flutter run -d windows --dart-define=API_BASE_URL=http://localhost:3000`.
Android: `flutter run -d <emulador> --dart-define=API_BASE_URL=http://10.0.2.2:3000`.

| # | Escenario | Esperado | Criterio |
| :-- | :--- | :--- | :--- |
| 1 | Sin red (PC: API parada; Android: modo avión), crear 3 grupos, reordenar, cambiar un color, borrar uno; cerrar y reabrir la app | Todo aparece al instante y sigue igual tras reabrir; indicador "sin conexión" o "error" sin bloquear nada | US1, US3-1, US3-4 |
| 2 | Con ambos abiertos y con red, crear un grupo en el PC y cronometrar hasta que aparece en Android (5 veces) | Siempre < 30 s; anotar las cinco medidas | SC-001, US2-1 |
| 3 | Android en modo avión: crear, editar y borrar un grupo. En el PC, borrar otro grupo. Quitar el modo avión | Los tres cambios del móvil llegan al PC; el grupo borrado en el PC desaparece del móvil | SC-002, US3-2, US3-3 |
| 4 | Ambos sin red, editar el mismo grupo con nombres distintos; reconectar primero el PC y luego Android | Los dos acaban con el nombre de Android (el último en llegar) | US4-1 |
| 5 | Reordenar en el PC | Android muestra el mismo orden | US1-2 |
| 6 | Medir con `flutter run --profile` el tiempo entre pulsar "Guardar" y ver el grupo en la lista, con y sin red | < 100 ms | SC-004 |
| 7 | Con cambios en cola (sin red), cerrar sesión | Aviso de cambios sin sincronizar; al confirmar, la base local queda vacía; al entrar con otra cuenta no se ven los grupos de la primera | Casos límite |
| 8 | Parar la API con el PC conectado a internet | El indicador pasa a "error" ("No se puede contactar con el servidor"), no a "sin conexión" | FR-013, deuda 11 |

## Purga y resincronización (API)

Cubiertas por tests automáticos (no hace falta esperar 90 días): una fila borrada con
`deleted_at` retrasado 91 días se purga, la marca del usuario sube y un `pull` con un cursor
anterior responde `410 resync_required`; con `since=0` responde `200`.
