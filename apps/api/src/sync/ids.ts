// Ids deterministas de excepciones y completados (data-model.md "Ids deterministas", research R1).
// Misma fórmula en la app (`apps/app/lib/domain/ids.dart`); los vectores están en
// `packages/contrato/casos/ocurrencias.json`. `occurrenceDate` es YYYY-MM-DD.
import { v5 as uuidv5 } from 'uuid';

export const NS_TASKILLO = '09e8260a-af3c-48dd-b80b-f6519273c822';

export function exceptionId(taskId: string, occurrenceDate: string): string {
  return uuidv5(`exception:${taskId.toLowerCase()}:${occurrenceDate}`, NS_TASKILLO);
}

export function completionId(taskId: string, occurrenceDate: string): string {
  return uuidv5(`completion:${taskId.toLowerCase()}:${occurrenceDate}`, NS_TASKILLO);
}
