// Ids deterministas de excepciones y completados (data-model.md "Ids deterministas", research R1).
// Misma fórmula que `apps/api/src/sync/ids.ts`; los vectores están en
// `packages/contrato/casos/ocurrencias.json`.
import 'package:uuid/uuid.dart';

import 'occurrences/local_date.dart';

const nsTaskillo = '09e8260a-af3c-48dd-b80b-f6519273c822';

const _uuid = Uuid();

String exceptionId(String taskId, LocalDate occurrenceDate) =>
    _uuid.v5(nsTaskillo, 'exception:${taskId.toLowerCase()}:$occurrenceDate');

String completionId(String taskId, LocalDate occurrenceDate) =>
    _uuid.v5(nsTaskillo, 'completion:${taskId.toLowerCase()}:$occurrenceDate');
