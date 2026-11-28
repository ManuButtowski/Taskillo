// Esquemas del protocolo de sincronización (T002): normalización, límites y combinaciones de PushChange.
import { describe, expect, it } from 'vitest';
import { getSyncEntity, SYNC_ENTITY_REGISTRY } from '../../src/sync/entities.js';
import { PullResponse, PushChange, PushRequest, PushResult, TaskGroupInput } from '../../src/sync/schemas.js';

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
    expect(PushChange.safeParse({ ...base, entity: 'task', op: 'delete', baseVersion: 1 }).success).toBe(false);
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

  it('PullResponse exige cursor, hasMore y taskGroups', () => {
    expect(PullResponse.safeParse({ cursor: 0, hasMore: false, taskGroups: [] }).success).toBe(true);
    expect(PullResponse.safeParse({ cursor: 120, hasMore: true, taskGroups: [row] }).success).toBe(true);
    expect(PullResponse.safeParse({ cursor: -1, hasMore: false, taskGroups: [] }).success).toBe(false);
    expect(PullResponse.safeParse({ cursor: 0, hasMore: false }).success).toBe(false);
  });
});

describe('registro de entidades', () => {
  it('solo contiene taskGroup, con política tombstone', () => {
    expect(SYNC_ENTITY_REGISTRY.map((e) => e.name)).toEqual(['taskGroup']);
    const def = getSyncEntity('taskGroup')!;
    expect(def.policy).toBe('tombstone');
    expect(def.pullKey).toBe('taskGroups');
    expect(def.pushField).toBe('taskGroup');
    expect(getSyncEntity('task')).toBeUndefined();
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
  });
});
