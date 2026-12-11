# Contratos · 005-diseno-interfaz

## API

**Sin cambios de contrato** (FR-026): ni `packages/contrato/openapi.json` ni los modelos Dart
generados. Si Desarrollo cree que hace falta, para y consulta al Director.

Cambian solo dos salidas HTML de la API, que no forman parte del contrato OpenAPI:

| Salida | Fichero | Lo que no cambia |
| :--- | :--- | :--- |
| Tres correos (código, ya tienes cuenta, recuperar) | `apps/api/src/mail/templates.ts` | Asuntos, versión de texto plano, cabeceras, textos de privacidad, funciones exportadas y sus firmas, `escapeHtml` |
| Página de nueva contraseña (elegir, cambiada, enlace no válido) | `apps/api/src/routes/reset-pages.ts` | Rutas, método y campos del formulario, códigos de estado, cabecera `Content-Security-Policy` y demás cabeceras de seguridad |

## Rutas de la app (contrato interno)

| Ruta | Pantalla | Rama / navegador | Test en `router_rutas_test.dart` |
| :--- | :--- | :--- | :--- |
| `/` | Calendario (inicio) | rama 1 | sí (clave `pantalla-calendario`) |
| `/sin-fecha` | Sin fecha | rama 1 (hija de `/`) | sí |
| `/plantillas` | Plantillas | rama 1 (hija de `/`) | sí (nueva) |
| `/cuadrante` | Cuadrante Día/Semana | rama 2 | sí |
| `/grupos` | Grupos | rama 3 | sí |
| `/grupos/nuevo`, `/grupos/editar` | Editor de grupo | raíz | sí |
| `/social` | Social (aviso) | rama 4 | sí (nueva) |
| `/perfil` | Perfil | rama 5 | sí |
| `/tareas/nueva`, `/tareas/editar` | Formulario de tarea | raíz | sí |
| `/calendario` | redirige a `/` | — | sí (nueva) |
| `/tareas` | redirige a `/` | — | sí |
| `/cargando`, `/entrar`, `/registro`, `/olvide` | Acceso | raíz | sí |
