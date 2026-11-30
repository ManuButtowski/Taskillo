# Quickstart: Pasada de pulido tras la 004

Guiones de las pruebas que solo puede hacer Manuel (tareas `[MANUEL]`). T028 los completa; aquí
va el de la instancia única. Apuntar el resultado en
`.claude/informes/pulido-tras-004/verificacion-manual.md`.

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
