# Registro de errores convertidos en reglas

Principio IX de la constitución: un error que se repite (o que QA marca como grave) se
corrige con un guardia automático, no con más texto en los prompts. Aquí se anota cada
uno, para no volver a discutirlo. Lo actualiza quien añade el guardia (normalmente
Desarrollo, en la misma tarea de la corrección).

Preferencia de guardia: regla de lint → test → paso de CI → (último recurso) texto en
`CLAUDE.md` o en un agente, explicando por qué no se pudo automatizar.

| Fecha | Error | Guardia | Dónde vive | Origen |
| :--- | :--- | :--- | :--- | :--- |
| 2026-12-09 | Modelos Dart de la API editados a mano o sin regenerar | Paso de CI "Los modelos generados están al día" | `.github/workflows/ci.yml` | Ya existía |
| 2026-12-09 | Contrato OpenAPI sin regenerar tras cambiar las rutas Zod | Paso de CI "El contrato OpenAPI está al día" | `.github/workflows/ci.yml` | Ya existía |
| 2026-12-09 | Código de drift (`*.g.dart`) sin regenerar o sin subir | Paso de CI "El código generado por drift está al día" | `.github/workflows/ci.yml` | Ya existía |
