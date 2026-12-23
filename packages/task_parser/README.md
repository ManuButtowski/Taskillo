# task_parser

Parser local de frases a tareas de Taskillo (spec 010, asistente). Dart puro: sin reloj, red, ficheros ni
Flutter en `lib/` (lo vigila `test/pureza_test.dart`).

```dart
final tarea = parseTask(
  'los lunes y jueves de 9 a 9:30 pesas en Gimnasio',
  today: '2026-12-22',   // YYYY-MM-DD en la zona del usuario
  nowMinutes: 600,       // 0 a 1439, hora actual del usuario
  groups: [ParserGroup(id: 'g1', name: 'Gimnasio')],
);
```

- Devuelve un `ParsedTask` (título, notas, fecha, hora, duración, repetición, grupo, aviso) y un conjunto de
  `ParseIssue` con lo que no se ha podido entender o es ambiguo. Nunca lanza por el contenido del texto.
- Solo sale del título lo que acaba en un campo: nada se pierde sin avisar.
- La gramática está en `specs/010-asistente/contracts/gramatica.md`; las decisiones, en
  `.claude/informes/010-asistente/decisiones.md`.
- Los casos están en `packages/contrato/casos/asistente.json` (ver el README de esa carpeta). Una frase nueva o
  corregida se añade **solo ahí**.

```bash
dart pub get && dart analyze && dart test
```

El banco de rendimiento (500 caracteres, primera llamada incluida) está en
`apps/app/benchmark/rendimiento_main.dart`, sección H.
