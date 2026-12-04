# Quickstart: pruebas y pasos manuales

Resultado de cada parte en `.claude/informes/seguridad-antes-despliegue/verificacion-manual.md`.
No escribas secretos en ningún informe.

## Parte A · Keystore de release (T018)

1. Genera el keystore fuera del repositorio (pide contraseñas y nómbralo con cuidado):
   `keytool -genkeypair -v -keystore <ruta-segura>/taskillo-release.jks -alias taskillo -keyalg RSA -keysize 2048 -validity 10000`
2. Haz copia de seguridad en dos sitios (si lo pierdes no podrás actualizar la app instalada).
3. Copia `apps/app/android/key.properties.example` a `apps/app/android/key.properties` y rellena
   contraseñas, alias y ruta. Está ignorado por Git.
4. Desde `apps/app`: `flutter build apk --release --dart-define=API_BASE_URL=https://<tu-dominio>`.
5. Comprueba la firma: `apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk`
   (no debe aparecer "Android Debug").

## Parte B · Proteger los tags `v*` (T019)

GitHub, repositorio, Settings > Rules > Rulesets > New tag ruleset: patrón `v*`, activar "Restrict
creations" y "Restrict updates/deletions" para todos salvo tú. Alternativa: en Settings > Environments,
crear `production` con "Required reviewers" (tú) y que `deploy.yml` use ese entorno. Comprueba
intentando crear un tag `v-prueba` desde otra cuenta o sin permiso, y bórralo si se creó.

## Parte C · IP real en el VPS (T020)

1. Con la API desplegada detrás de Caddy, haz una petición desde tu casa:
   `curl -s -o /dev/null https://<tu-dominio>/health` y otra desde el móvil con datos.
2. En el VPS mira el log de la API (`docker compose logs api --tail 50`) o, si no se registra la IP, el
   log de acceso de Caddy. Debe verse tu IP pública y distinta entre las dos peticiones, no la del
   puente de Docker (`172.x.x.x`).
3. Si sale la del puente (típico con docker-proxy e IPv6), avisa: se ajusta la red de Caddy o
   `clientIp` antes de abrir al público. Anota también si `dig AAAA <tu-dominio>` devuelve algo.
