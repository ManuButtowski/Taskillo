# API del parser y casos compartidos

## Paquete `packages/task_parser`

Dart puro: sin Flutter, sin dependencias de ejecución, sin reloj, red ni ficheros. No importa `apps/app`.

```dart
ParsedTask parseTask(
  String text, {
  required String today,      // 'YYYY-MM-DD', en la zona del usuario
  required int nowMinutes,    // 0-1439, en la zona del usuario
  List<ParserGroup> groups = const [],  // id y name, en el orden de la app
});
```

Nunca lanza por el contenido de `text`. Campos de `ParsedTask` en `../data-model.md`. Las fechas cruzan la
frontera como `YYYY-MM-DD`: la app las convierte a `LocalDate` (que vive en `apps/app`).

## `packages/contrato/casos/asistente.json`

```json
{
  "contexto": {
    "hoy": "2026-12-22", "ahora": "10:00",
    "grupos": [{ "id": "g1", "nombre": "Gimnasio" }, { "id": "g2", "nombre": "Casa" }]
  },
  "casos": [
    {
      "categoria": "hora",
      "frase": "mañana de 9 a 9:30 dentista",
      "esperado": { "titulo": "Dentista", "fecha": "2026-12-23", "hora": "09:00", "duracion": 30 }
    },
    {
      "categoria": "repeticion",
      "frase": "los lunes y jueves a las 18:00 pesas en gimnasio",
      "esperado": {
        "titulo": "Pesas", "hora": "18:00", "grupo": "g1",
        "repeticion": { "tipo": "weekly", "dias": [1, 4], "inicio": "2026-12-24" }
      }
    }
  ]
}
```

- Un caso puede llevar su propio `contexto` (medianoche, bisiesto, fin de año).
- `esperado` es **completo**: un campo ausente significa que el parser no debe darlo. `titulo` siempre está.
  Otros campos: `notas`, `aviso` (minutos antes), `avisos` (códigos) y `horaAlternativa`.
- Categorías: `fecha`, `hora`, `tramo`, `duracion`, `repeticion`, `no-admitida`, `grupo`, `alarma`,
  `titulo`, `nada`, `trampa` (parece fecha u hora y no lo es). Mínimo 150 casos y 8 por categoría.
- Lo lee `packages/task_parser/test/`. Servirá para medir el LLM si llega su spec. Un caso nuevo, solo aquí.
