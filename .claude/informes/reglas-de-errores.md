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
| 2026-12-10 | Un token de color del tema baja el contraste de texto o de bordes por debajo de WCAG AA (SC-006) | Test de contraste en claro y oscuro: texto >= 4,5:1 sobre fondo y superficies, avisos sobre su fondo suave, bordes de campo e indicadores >= 3:1 | `apps/app/test/core/theme_contrast_test.dart` | Spec 005, T001 |
| 2026-12-10 | Una pantalla o el tema cambian de aspecto sin que nadie lo note | Golden tests (`@Tags(['golden'])`) con referencias generadas en Linux por `scripts/goldens.sh`; la CI los compara en `flutter test` y un golden desfasado rompe el PR | `apps/app/test/goldens/`, `scripts/goldens.sh`, `.github/workflows/ci.yml` | Spec 005, T002 (research R16) |
| 2026-12-10 | Un test con la app completa que sale de una pantalla con consultas de drift vigiladas (`go` a un formulario, cerrar sesión) se queda colgado al acabar: el `Timer.run` con el que drift cierra la consulta queda en el reloj simulado y `db.close` del tearDown lo espera para siempre (pasó dos veces en T006) | La base del arnés se abre con `DatabaseConnection(..., closeStreamsSynchronously: true)`, así ningún test que use `montarApp` puede caer en el cuelgue | `apps/app/test/support/app_harness.dart` | Spec 005, T006 |
| 2026-12-10 | (Repetido) Un token pensado para iconos (3:1) se usa como color de texto y queda por debajo de 4,5:1: "Sin conexión" del indicador en `warning` `#B26A00`, 4,24:1 en claro (QA del bloque 2 de la 005, hallazgo 2) | Ampliación del guardia de contraste: cada token que se pinta como texto (`success`, `warningText`, `error`, `info`, `onSurfaceVariant`) se prueba como texto (4,5:1) sobre superficie y fondo de página en claro y oscuro, y `warningText` sobre `warningSoft`; además, `meetsGuideline(textContrastGuideline)` del indicador en sus cuatro estados en amplio, claro y oscuro. Para texto ámbar se usa `warningText`; `warning` queda para iconos y bordes | `apps/app/test/core/theme_contrast_test.dart`, `apps/app/test/sync/sync_indicator_test.dart` | Spec 005, T008 |
| 2026-12-10 | Un aviso con acción ("Deshacer") no se cierra solo: con `material_ui` un `SnackBar` con `action` tiene `persist = true` por defecto y `duration` no sirve; "Deshacer" se seguía ofreciendo cuando el borrado ya estaba escrito (QA del bloque 3 de la 005, hallazgo 1; ya estaba en `main`) | Los dos avisos con acción (`TaskActions.aviso`, que usa "Ocurrencia saltada.", y `avisarBorradoConDeshacer`, que usan tareas y grupos) llevan `persist: false` y `duration: kVentanaDeshacer`; dos tests esperan 7 s y comprueban que "Ocurrencia saltada." y "Tarea borrada." han desaparecido y que "Deshacer" ya no se ofrece | `apps/app/test/features/tasks/task_tile_test.dart` | Spec 005, T011 |
