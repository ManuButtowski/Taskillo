// Esquemas del protocolo de sincronización (T002): normalización, límites y combinaciones de PushChange.
import { describe, expect, it } from 'vitest';
import { getSyncEntity, SYNC_ENTITY_REGISTRY } from '../../src/sync/entities.js';
import {
  PullResponse,
  PushChange,
  PushRequest,
  PushResult,
  SYNC_ENTITIES,
  TaskCompletionInput,
  TaskCompletionInputBody,
  TaskExceptionInput,
  TaskExceptionInputBody,
  TaskGroupInput,
  TaskInput,
  TaskInputBody,
} from '../../src/sync/schemas.js';

const U1 = '0193a000-0000-7000-8000-000000000001';
const U2 = '0193a000-0000-7000-8000-000000000002';
const U3 = '0193a000-0000-7000-8000-000000000003';
const group = { name: 'Gimnasio', colorHex: '#22c55e', icon: 'fitness_center', sortOrder: 0 };

describe('TaskGroupInput', () => {
  it('recorta el nombre y pasa el color a mayúsculas', () => {
    const r = TaskGroupInput.parse({ ...group, name: '  Gimnasio  ' });
    expect(r.name).toBe('Gimnasio');
    expect(r.colorHex).toBe('#22C55E');
  });

  it('nombre: 1 a 80 tras recortar', () => {
    expect(TaskGroupInput.safeParse({ ...group, name: '' }).success).toBe(false);
    expect(TaskGroupInput.safeParse({ ...group, name: '   ' }).success).toBe(false);
    expect(TaskGroupInput.safeParse({ ...group, name: 'a'.repeat(80) }).success).toBe(true);
    expect(TaskGroupInput.safeParse({ ...group, name: 'a'.repeat(81) }).success).toBe(false);
    expect(TaskGroupInput.safeParse({ ...group, name: ` ${'a'.repeat(80)} ` }).success).toBe(true);
  });

  it('color: #RRGGBB en hexadecimal', () => {
    for (const bad of ['22c55e', '#22c55', '#22c55e0', '#gggggg', '#22c5 5', '']) {
      expect(TaskGroupInput.safeParse({ ...group, colorHex: bad }).success).toBe(false);
    }
    expect(TaskGroupInput.safeParse({ ...group, colorHex: '#aAbBcC' }).success).toBe(true);
  });

  it('icono: clave [a-z0-9_]{1,50} o null', () => {
    expect(TaskGroupInput.safeParse({ ...group, icon: null }).success).toBe(true);
    expect(TaskGroupInput.safeParse({ ...group, icon: 'a'.repeat(50) }).success).toBe(true);
    for (const bad of ['', 'a'.repeat(51), 'Mayus', 'con-guion', 'con espacio']) {
      expect(TaskGroupInput.safeParse({ ...group, icon: bad }).success).toBe(false);
    }
  });

  it('sortOrder: entero >= 0', () => {
    expect(TaskGroupInput.safeParse({ ...group, sortOrder: 0 }).success).toBe(true);
    expect(TaskGroupInput.safeParse({ ...group, sortOrder: -1 }).success).toBe(false);
    expect(TaskGroupInput.safeParse({ ...group, sortOrder: 1.5 }).success).toBe(false);
  });

  it('exige todos los campos', () => {
    const { icon: _icon, ...sinIcon } = group;
    expect(TaskGroupInput.safeParse(sinIcon).success).toBe(false);
  });
});

describe('PushChange', () => {
  const base = { changeId: U1, entity: 'taskGroup', id: U2 };

  it('upsert con taskGroup es válido (con y sin baseVersion)', () => {
    expect(PushChange.safeParse({ ...base, op: 'upsert', baseVersion: null, taskGroup: group }).success).toBe(true);
    expect(PushChange.safeParse({ ...base, op: 'upsert', baseVersion: 3, taskGroup: group }).success).toBe(true);
  });

  it('upsert sin taskGroup es inválido', () => {
    expect(PushChange.safeParse({ ...base, op: 'upsert', baseVersion: null }).success).toBe(false);
  });

  it('delete sin taskGroup es válido; con taskGroup, inválido', () => {
    expect(PushChange.safeParse({ ...base, op: 'delete', baseVersion: 2 }).success).toBe(true);
    expect(PushChange.safeParse({ ...base, op: 'delete', baseVersion: 2, taskGroup: group }).success).toBe(false);
  });

  it('baseVersion: null o entero >= 1, y es obligatorio', () => {
    expect(PushChange.safeParse({ ...base, op: 'delete', baseVersion: 0 }).success).toBe(false);
    expect(PushChange.safeParse({ ...base, op: 'delete', baseVersion: 1.5 }).success).toBe(false);
    expect(PushChange.safeParse({ ...base, op: 'delete' }).success).toBe(false);
  });

  it('rechaza entidad u operación desconocidas y uuid mal formados', () => {
    expect(PushChange.safeParse({ ...base, entity: 'nota', op: 'delete', baseVersion: 1 }).success).toBe(false);
    expect(PushChange.safeParse({ ...base, op: 'merge', baseVersion: 1 }).success).toBe(false);
    expect(PushChange.safeParse({ ...base, id: 'no-uuid', op: 'delete', baseVersion: 1 }).success).toBe(false);
    expect(PushChange.safeParse({ ...base, changeId: 'x', op: 'delete', baseVersion: 1 }).success).toBe(false);
  });

  it('en el sobre solo valida la forma del grupo: las reglas de la fila no dan 422', () => {
    const bad = { name: '', colorHex: 'verde', icon: 'X Y', sortOrder: -1 };
    const r = PushChange.safeParse({ ...base, op: 'upsert', baseVersion: null, taskGroup: bad });
    expect(r.success).toBe(true);
    for (const wrong of [{ ...group, name: 5 }, { ...group, icon: undefined }, { ...group, sortOrder: 1.5 }]) {
      expect(PushChange.safeParse({ ...base, op: 'upsert', baseVersion: null, taskGroup: wrong }).success).toBe(false);
    }
  });
});

describe('PushRequest', () => {
  const change = (changeId: string) => ({ changeId, entity: 'taskGroup', op: 'delete', id: U2, baseVersion: 1 });
  const many = (n: number) =>
    Array.from({ length: n }, (_, i) => change(`0193a000-0000-7000-8000-${String(i).padStart(12, '0')}`));

  it('admite de 1 a 200 cambios', () => {
    expect(PushRequest.safeParse({ changes: many(1) }).success).toBe(true);
    expect(PushRequest.safeParse({ changes: many(200) }).success).toBe(true);
    expect(PushRequest.safeParse({ changes: [] }).success).toBe(false);
    expect(PushRequest.safeParse({ changes: many(201) }).success).toBe(false);
  });

  it('rechaza changeId repetido', () => {
    expect(PushRequest.safeParse({ changes: [change(U1), change(U3)] }).success).toBe(true);
    expect(PushRequest.safeParse({ changes: [change(U1), change(U1)] }).success).toBe(false);
  });

  it('exige changes', () => {
    expect(PushRequest.safeParse({}).success).toBe(false);
  });
});

describe('respuestas', () => {
  const row = {
    id: U1,
    name: 'Gimnasio',
    colorHex: '#22C55E',
    icon: null,
    sortOrder: 0,
    isVisibleInWidget: true,
    isVisibleToFriends: false, // spec 008
    privateScheduleMode: 'BUSY',
    createdAt: '2026-12-01T10:00:00.000Z',
    updatedAt: '2026-12-01T10:00:00.000Z',
    deletedAt: null,
    version: 1,
    serverSeq: 120,
  };

  it('PushResult admite fila, null o error', () => {
    expect(PushResult.safeParse({ changeId: U1, status: 'applied', taskGroup: row }).success).toBe(true);
    expect(PushResult.safeParse({ changeId: U1, status: 'gone', taskGroup: null }).success).toBe(true);
    expect(
      PushResult.safeParse({ changeId: U1, status: 'rejected', error: { code: 'id_conflict', message: 'x' } }).success,
    ).toBe(true);
    expect(PushResult.safeParse({ changeId: U1, status: 'raro' }).success).toBe(false);
  });

  it('PullResponse exige cursor, hasMore y los cuatro arrays', () => {
    const vacio = { taskGroups: [], tasks: [], taskExceptions: [], taskCompletions: [] };
    expect(PullResponse.safeParse({ cursor: 0, hasMore: false, ...vacio }).success).toBe(true);
    expect(PullResponse.safeParse({ cursor: 120, hasMore: true, ...vacio, taskGroups: [row] }).success).toBe(true);
    expect(PullResponse.safeParse({ cursor: -1, hasMore: false, ...vacio }).success).toBe(false);
    expect(PullResponse.safeParse({ cursor: 0, hasMore: false }).success).toBe(false);
    expect(PullResponse.safeParse({ cursor: 0, hasMore: false, taskGroups: [] }).success).toBe(false);
  });
});

describe('registro de entidades', () => {
  it('contiene las cuatro entidades de la 003 con su política (research R2)', () => {
    expect(SYNC_ENTITY_REGISTRY.map((e) => [e.name, e.pullKey, e.pushField, e.policy])).toEqual([
      ['taskGroup', 'taskGroups', 'taskGroup', 'tombstone'],
      ['task', 'tasks', 'task', 'tombstone'],
      ['taskException', 'taskExceptions', 'taskException', 'revive'],
      ['taskCompletion', 'taskCompletions', 'taskCompletion', 'revive'],
    ]);
    // Cada entidad del contrato está en el registro y no hay otras.
    expect(SYNC_ENTITY_REGISTRY.map((e) => e.name).sort()).toEqual([...SYNC_ENTITIES].sort());
    expect(getSyncEntity('note')).toBeUndefined();
  });

  it('toRow, toValues y sameContent', () => {
    const def = getSyncEntity('taskGroup')!;
    const db = {
      id: U1,
      userId: U2,
      name: 'Gimnasio',
      colorHex: '#22C55E',
      icon: 'fitness_center',
      sortOrder: 2,
      isVisibleInWidget: false,
      createdAt: new Date('2026-12-01T10:00:00.000Z'),
      updatedAt: new Date('2026-12-02T10:00:00.000Z'),
      deletedAt: null,
      version: 3,
      serverSeq: 120,
    };
    const row = def.toRow(db);
    expect(row).toEqual({
      id: U1,
      name: 'Gimnasio',
      colorHex: '#22C55E',
      icon: 'fitness_center',
      sortOrder: 2,
      isVisibleInWidget: false,
      createdAt: '2026-12-01T10:00:00.000Z',
      updatedAt: '2026-12-02T10:00:00.000Z',
      deletedAt: null,
      version: 3,
      serverSeq: 120,
    });
    expect(row).not.toHaveProperty('userId');
    expect(def.toRow({ ...db, deletedAt: new Date('2026-12-03T00:00:00.000Z') }).deletedAt).toBe(
      '2026-12-03T00:00:00.000Z',
    );

    const input = { name: 'Gimnasio', colorHex: '#22C55E', icon: 'fitness_center', sortOrder: 2 };
    expect(def.toValues(input)).toEqual(input);
    expect(def.sameContent(db, input)).toBe(true);
    expect(def.sameContent(db, { ...input, name: 'Otro' })).toBe(false);
    expect(def.sameContent(db, { ...input, icon: null })).toBe(false);
    expect(def.sameContent(db, { ...input, sortOrder: 3 })).toBe(false);
    // El campo del widget solo cuenta si viene (spec 006): null es como no enviarlo.
    expect(def.toValues({ ...input, isVisibleInWidget: null })).toEqual(input);
    expect(def.toValues({ ...input, isVisibleInWidget: true })).toEqual({ ...input, isVisibleInWidget: true });
    expect(def.sameContent(db, { ...input, isVisibleInWidget: false })).toBe(true);
    expect(def.sameContent(db, { ...input, isVisibleInWidget: true })).toBe(false);
  });
});

// ---------------------------------------------------------------------------------------------
// 003 · tareas, excepciones y completados (T002)
// ---------------------------------------------------------------------------------------------

const task = {
  groupId: null,
  title: 'Pagar el alquiler',
  notes: null,
  scheduledDate: '2026-12-07',
  startTime: null,
  durationMinutes: null,
  alarmOffsetMinutes: null,
  alarmTime: null,
  recurrenceType: null,
  recurrenceDays: null,
  recurrenceStartDate: null,
  recurrenceEndDate: null,
};
const weekly = {
  ...task,
  scheduledDate: null,
  recurrenceType: 'WEEKLY',
  recurrenceDays: [1, 3],
  recurrenceStartDate: '2026-12-01',
};
const ok = (v: unknown) => TaskInput.safeParse(v).success;

describe('TaskInput', () => {
  it('acepta una tarea "Sin fecha", una puntual y las tres recurrencias', () => {
    expect(ok({ ...task, scheduledDate: null })).toBe(true);
    expect(ok({ ...task, startTime: '18:30', durationMinutes: 45, alarmOffsetMinutes: 10 })).toBe(true);
    expect(ok({ ...weekly, recurrenceType: 'DAILY', recurrenceDays: null })).toBe(true);
    expect(ok(weekly)).toBe(true);
    expect(ok({ ...weekly, recurrenceType: 'MONTHLY', recurrenceDays: [31], recurrenceEndDate: '2027-01-01' })).toBe(true);
  });

  it('normaliza: recorta el título, notes vacía a null, días ordenados y sin repetidos', () => {
    const r = TaskInput.parse({ ...weekly, title: '  Correr  ', notes: '', recurrenceDays: [5, 1, 5, 3, 1] });
    expect(r.title).toBe('Correr');
    expect(r.notes).toBeNull();
    expect(r.recurrenceDays).toEqual([1, 3, 5]);
    expect(TaskInput.parse({ ...task, notes: 'algo' }).notes).toBe('algo');
  });

  it('título: 1 a 200 tras recortar', () => {
    expect(ok({ ...task, title: '' })).toBe(false);
    expect(ok({ ...task, title: '   ' })).toBe(false);
    expect(ok({ ...task, title: 'a'.repeat(200) })).toBe(true);
    expect(ok({ ...task, title: 'a'.repeat(201) })).toBe(false);
    expect(ok({ ...task, title: ` ${'a'.repeat(200)} ` })).toBe(true);
  });

  it('notas: hasta 2000 caracteres', () => {
    expect(ok({ ...task, notes: 'a'.repeat(2000) })).toBe(true);
    expect(ok({ ...task, notes: 'a'.repeat(2001) })).toBe(false);
  });

  it('fechas y horas con formato válido', () => {
    expect(ok({ ...task, scheduledDate: '2026-02-30' })).toBe(false);
    expect(ok({ ...task, scheduledDate: '2026-2-3' })).toBe(false);
    expect(ok({ ...task, scheduledDate: '2028-02-29' })).toBe(true);
    for (const bad of ['24:00', '7:30', '18:60', '18:30:00', '']) {
      expect(ok({ ...task, startTime: bad })).toBe(false);
    }
    expect(ok({ ...task, startTime: '00:00' })).toBe(true);
    expect(ok({ ...task, startTime: '23:59' })).toBe(true);
  });

  it('duración: 1..1440 y exige startTime', () => {
    expect(ok({ ...task, startTime: '10:00', durationMinutes: 0 })).toBe(false);
    expect(ok({ ...task, startTime: '10:00', durationMinutes: 1441 })).toBe(false);
    expect(ok({ ...task, startTime: '10:00', durationMinutes: 1440 })).toBe(true);
    expect(ok({ ...task, startTime: '10:00', durationMinutes: 1.5 })).toBe(false);
    expect(ok({ ...task, durationMinutes: 30 })).toBe(false);
  });

  it('alarma relativa: 0..1440 y exige startTime', () => {
    expect(ok({ ...task, startTime: '10:00', alarmOffsetMinutes: 0 })).toBe(true);
    expect(ok({ ...task, startTime: '10:00', alarmOffsetMinutes: 1440 })).toBe(true);
    expect(ok({ ...task, startTime: '10:00', alarmOffsetMinutes: -1 })).toBe(false);
    expect(ok({ ...task, startTime: '10:00', alarmOffsetMinutes: 1441 })).toBe(false);
    expect(ok({ ...task, alarmOffsetMinutes: 10 })).toBe(false);
  });

  it('alarma a hora fija: exige no tener startTime ni offset', () => {
    expect(ok({ ...task, alarmTime: '07:30' })).toBe(true);
    expect(ok({ ...task, alarmTime: '07:30', startTime: '10:00' })).toBe(false);
    expect(ok({ ...task, alarmTime: '07:30', alarmOffsetMinutes: 5 })).toBe(false);
    expect(ok({ ...task, alarmTime: '7:30' })).toBe(false);
  });

  it('la hora y la alarma exigen fecha o recurrencia', () => {
    const sinFecha = { ...task, scheduledDate: null };
    expect(ok({ ...sinFecha, startTime: '10:00' })).toBe(false);
    expect(ok({ ...sinFecha, alarmTime: '07:30' })).toBe(false);
    expect(ok({ ...weekly, startTime: '10:00', alarmOffsetMinutes: 5 })).toBe(true);
    expect(ok({ ...weekly, alarmTime: '07:30' })).toBe(true);
  });

  it('con recurrencia: scheduledDate null y fecha de inicio obligatoria', () => {
    expect(ok({ ...weekly, scheduledDate: '2026-12-07' })).toBe(false);
    expect(ok({ ...weekly, recurrenceStartDate: null })).toBe(false);
  });

  it('sin recurrencia no hay días ni fechas de recurrencia', () => {
    expect(ok({ ...task, recurrenceDays: [1] })).toBe(false);
    expect(ok({ ...task, recurrenceStartDate: '2026-12-01' })).toBe(false);
    expect(ok({ ...task, recurrenceEndDate: '2026-12-31' })).toBe(false);
  });

  it('el fin de recurrencia no puede ser anterior al inicio', () => {
    expect(ok({ ...weekly, recurrenceEndDate: '2026-11-30' })).toBe(false);
    expect(ok({ ...weekly, recurrenceEndDate: '2026-12-01' })).toBe(true);
  });

  it('DAILY: sin días', () => {
    const daily = { ...weekly, recurrenceType: 'DAILY' };
    expect(ok({ ...daily, recurrenceDays: null })).toBe(true);
    expect(ok({ ...daily, recurrenceDays: [1] })).toBe(false);
    expect(ok({ ...daily, recurrenceDays: [] })).toBe(false);
  });

  it('WEEKLY: de 1 a 7 días entre 1 y 7', () => {
    expect(ok({ ...weekly, recurrenceDays: null })).toBe(false);
    expect(ok({ ...weekly, recurrenceDays: [] })).toBe(false);
    expect(ok({ ...weekly, recurrenceDays: [0] })).toBe(false);
    expect(ok({ ...weekly, recurrenceDays: [8] })).toBe(false);
    expect(ok({ ...weekly, recurrenceDays: [1, 2, 3, 4, 5, 6, 7] })).toBe(true);
    expect(ok({ ...weekly, recurrenceDays: [1.5] })).toBe(false);
  });

  it('MONTHLY: exactamente un día entre 1 y 31', () => {
    const monthly = { ...weekly, recurrenceType: 'MONTHLY' };
    expect(ok({ ...monthly, recurrenceDays: [1] })).toBe(true);
    expect(ok({ ...monthly, recurrenceDays: [31] })).toBe(true);
    expect(ok({ ...monthly, recurrenceDays: [0] })).toBe(false);
    expect(ok({ ...monthly, recurrenceDays: [32] })).toBe(false);
    expect(ok({ ...monthly, recurrenceDays: [1, 15] })).toBe(false);
    expect(ok({ ...monthly, recurrenceDays: [15, 15] })).toBe(true); // tras quitar repetidos queda uno
    expect(ok({ ...monthly, recurrenceDays: null })).toBe(false);
  });

  it('recurrenceType desconocido, groupId no uuid y campos ausentes', () => {
    expect(ok({ ...weekly, recurrenceType: 'YEARLY' })).toBe(false);
    expect(ok({ ...task, groupId: 'no-uuid' })).toBe(false);
    expect(ok({ ...task, groupId: U1 })).toBe(true);
    const { notes: _n, ...sinNotes } = task;
    expect(ok(sinNotes)).toBe(false);
  });
});

describe('TaskInputBody (forma)', () => {
  it('no valida las reglas, solo campos y tipos', () => {
    expect(TaskInputBody.safeParse({ ...task, title: '', startTime: '99', recurrenceDays: [99] }).success).toBe(true);
    expect(TaskInputBody.safeParse({ ...task, title: 5 }).success).toBe(false);
    expect(TaskInputBody.safeParse({ ...task, recurrenceType: 'YEARLY' }).success).toBe(false);
    expect(TaskInputBody.safeParse({ ...task, recurrenceDays: 'lunes' }).success).toBe(false);
    expect(TaskInputBody.safeParse({ ...task, durationMinutes: 1.5 }).success).toBe(false);
    const { alarmTime: _a, ...sinAlarma } = task;
    expect(TaskInputBody.safeParse(sinAlarma).success).toBe(false);
  });
});

const exc = {
  taskId: U1,
  occurrenceDate: '2026-12-10',
  kind: 'MOVE',
  newDate: null,
  newStartTime: '20:00',
  newDurationMinutes: null,
};

describe('TaskExceptionInput', () => {
  it('SKIP sin valores nuevos; MOVE con al menos uno', () => {
    const skip = { ...exc, kind: 'SKIP', newStartTime: null };
    expect(TaskExceptionInput.safeParse(skip).success).toBe(true);
    expect(TaskExceptionInput.safeParse({ ...skip, newDate: '2026-12-11' }).success).toBe(false);
    expect(TaskExceptionInput.safeParse({ ...skip, newDurationMinutes: 30 }).success).toBe(false);
    expect(TaskExceptionInput.safeParse(exc).success).toBe(true);
    expect(TaskExceptionInput.safeParse({ ...exc, newStartTime: null }).success).toBe(false);
    expect(TaskExceptionInput.safeParse({ ...exc, newStartTime: null, newDate: '2026-12-11' }).success).toBe(true);
    expect(TaskExceptionInput.safeParse({ ...exc, newStartTime: null, newDurationMinutes: 60 }).success).toBe(true);
  });

  it('formatos y rangos', () => {
    expect(TaskExceptionInput.safeParse({ ...exc, newStartTime: '25:00' }).success).toBe(false);
    expect(TaskExceptionInput.safeParse({ ...exc, occurrenceDate: '2026-13-01' }).success).toBe(false);
    expect(TaskExceptionInput.safeParse({ ...exc, newDurationMinutes: 0 }).success).toBe(false);
    expect(TaskExceptionInput.safeParse({ ...exc, newDurationMinutes: 1441 }).success).toBe(false);
    expect(TaskExceptionInput.safeParse({ ...exc, kind: 'COPY' }).success).toBe(false);
    expect(TaskExceptionInput.safeParse({ ...exc, taskId: 'x' }).success).toBe(false);
  });

  it('la forma del sobre solo exige campos, tipos y el enum', () => {
    expect(TaskExceptionInputBody.safeParse({ ...exc, kind: 'SKIP', newDate: '2026-12-11' }).success).toBe(true);
    expect(TaskExceptionInputBody.safeParse({ ...exc, kind: 'COPY' }).success).toBe(false);
    expect(TaskExceptionInputBody.safeParse({ ...exc, newDate: 5 }).success).toBe(false);
  });
});

describe('TaskCompletionInput', () => {
  const comp = { taskId: U1, occurrenceDate: '2026-12-07', completedAt: '2026-12-07T17:10:00.000Z' };

  it('valida fecha y marca de tiempo', () => {
    expect(TaskCompletionInput.safeParse(comp).success).toBe(true);
    expect(TaskCompletionInput.safeParse({ ...comp, occurrenceDate: '2026-12-32' }).success).toBe(false);
    expect(TaskCompletionInput.safeParse({ ...comp, completedAt: 'ayer' }).success).toBe(false);
    expect(TaskCompletionInput.safeParse({ ...comp, taskId: 'x' }).success).toBe(false);
  });

  it('la forma del sobre no valida reglas', () => {
    expect(TaskCompletionInputBody.safeParse({ ...comp, completedAt: 'ayer' }).success).toBe(true);
    expect(TaskCompletionInputBody.safeParse({ ...comp, completedAt: 5 }).success).toBe(false);
  });
});

describe('PushChange con las entidades nuevas', () => {
  const comp = { taskId: U1, occurrenceDate: '2026-12-07', completedAt: '2026-12-07T17:10:00.000Z' };
  const payload: Record<string, unknown> = { task, taskException: exc, taskCompletion: comp };

  for (const entity of ['task', 'taskException', 'taskCompletion'] as const) {
    describe(entity, () => {
      const base = { changeId: U1, entity, id: U2 };

      it('upsert con su campo es válido; sin él o con el de otra entidad, no', () => {
        expect(PushChange.safeParse({ ...base, op: 'upsert', baseVersion: null, [entity]: payload[entity] }).success).toBe(true);
        expect(PushChange.safeParse({ ...base, op: 'upsert', baseVersion: null }).success).toBe(false);
        const otro = entity === 'task' ? 'taskCompletion' : 'task';
        expect(PushChange.safeParse({ ...base, op: 'upsert', baseVersion: null, [otro]: payload[otro] }).success).toBe(false);
        expect(
          PushChange.safeParse({ ...base, op: 'upsert', baseVersion: null, [entity]: payload[entity], [otro]: payload[otro] })
            .success,
        ).toBe(false);
      });

      it('delete sin campo es válido; con campo, no', () => {
        expect(PushChange.safeParse({ ...base, op: 'delete', baseVersion: 2 }).success).toBe(true);
        expect(PushChange.safeParse({ ...base, op: 'delete', baseVersion: 2, [entity]: payload[entity] }).success).toBe(false);
      });
    });
  }

  it('taskGroup no admite el campo de otra entidad', () => {
    const c = { changeId: U1, entity: 'taskGroup', id: U2, op: 'upsert', baseVersion: null, taskGroup: group };
    expect(PushChange.safeParse(c).success).toBe(true);
    expect(PushChange.safeParse({ ...c, task }).success).toBe(false);
  });

  it('en el sobre una tarea con reglas rotas pasa (será rejected), pero un tipo equivocado no', () => {
    const c = { changeId: U1, entity: 'task', id: U2, op: 'upsert', baseVersion: null };
    expect(PushChange.safeParse({ ...c, task: { ...task, title: '' } }).success).toBe(true);
    expect(PushChange.safeParse({ ...c, task: { ...task, recurrenceType: 'YEARLY' } }).success).toBe(false);
    expect(PushChange.safeParse({ ...c, task: { ...task, title: 7 } }).success).toBe(false);
  });
});

describe('respuestas con las entidades nuevas', () => {
  const meta = {
    createdAt: '2026-12-01T10:00:00.000Z',
    updatedAt: '2026-12-01T10:00:00.000Z',
    deletedAt: null,
    version: 1,
    serverSeq: 130,
  };

  it('PushResult y PullResponse admiten task, taskException y taskCompletion', () => {
    const t = { id: U1, ...task, ...meta };
    const e = { id: U2, ...exc, ...meta };
    const c = {
      id: U3,
      taskId: U1,
      occurrenceDate: '2026-12-07',
      completedAt: '2026-12-07T17:10:00.000Z',
      pointsAwarded: 1,
      cupDate: '2026-12-07',
      // Spec 009: la parte social, obligatoria en la fila (null o false si no hay).
      comment: null,
      publishedAt: null,
      postId: null,
      hasPhoto: false,
      ...meta,
    };
    expect(PushResult.safeParse({ changeId: U1, status: 'applied', task: t }).success).toBe(true);
    expect(PushResult.safeParse({ changeId: U1, status: 'applied', taskException: e }).success).toBe(true);
    expect(PushResult.safeParse({ changeId: U1, status: 'applied', taskCompletion: c }).success).toBe(true);
    // Spec 007: la copa (0 o 1) y el día de copas son obligatorios en TaskCompletionRow.
    for (const bad of [{ pointsAwarded: 2 }, { pointsAwarded: -1 }, { pointsAwarded: 0.5 }, { pointsAwarded: undefined }, { cupDate: undefined }, { hasPhoto: undefined }, { comment: undefined }, { postId: 'no-uuid' }]) {
      expect(PushResult.safeParse({ changeId: U1, status: 'applied', taskCompletion: { ...c, ...bad } }).success).toBe(false);
    }
    expect(PushResult.safeParse({ changeId: U1, status: 'gone', task: null }).success).toBe(true);
    expect(PushResult.safeParse({ changeId: U1, status: 'applied', task: { ...t, version: 0 } }).success).toBe(false);
    expect(
      PullResponse.safeParse({
        cursor: 130,
        hasMore: false,
        taskGroups: [],
        tasks: [t],
        taskExceptions: [e],
        taskCompletions: [c],
      }).success,
    ).toBe(true);
  });
});

describe('rango de fechas 2000-01-01..2100-12-31 (T016)', () => {
  const dentro = ['2000-01-01', '2100-12-31', '2028-02-29'];
  const fuera = ['1999-12-31', '2101-01-01', '0001-01-01', '9999-12-31'];

  it('TaskInput: scheduledDate y recurrenceStartDate/EndDate respetan los bordes', () => {
    for (const d of dentro) {
      expect(ok({ ...task, scheduledDate: d })).toBe(true);
      expect(ok({ ...weekly, recurrenceStartDate: d, recurrenceEndDate: null })).toBe(true);
    }
    for (const d of fuera) {
      expect(ok({ ...task, scheduledDate: d })).toBe(false);
      expect(ok({ ...weekly, recurrenceStartDate: d, recurrenceEndDate: null })).toBe(false);
      expect(ok({ ...weekly, recurrenceStartDate: '2026-12-01', recurrenceEndDate: d })).toBe(false);
    }
  });

  it('TaskExceptionInput y TaskCompletionInput rechazan fechas fuera de rango', () => {
    const comp = { taskId: U1, occurrenceDate: '2026-12-07', completedAt: '2026-12-07T17:10:00.000Z' };
    for (const d of dentro) {
      expect(TaskCompletionInput.safeParse({ ...comp, occurrenceDate: d }).success).toBe(true);
    }
    for (const d of fuera) {
      expect(TaskCompletionInput.safeParse({ ...comp, occurrenceDate: d }).success).toBe(false);
      expect(TaskExceptionInput.safeParse({ ...exc, occurrenceDate: d }).success).toBe(false);
      expect(TaskExceptionInput.safeParse({ ...exc, newDate: d }).success).toBe(false);
    }
  });
});
