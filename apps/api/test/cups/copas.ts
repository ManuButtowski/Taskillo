// Esquema y carga de la batería compartida de copas (`packages/contrato/casos/copas.json`,
// specs/007-gamificacion/contracts/casos-compartidos.md). La usan el test de forma
// (`casos.test.ts`), el de la función SQL (`test/db/gamification-schema.test.ts`) y el del push.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { z } from 'zod';

const RUTA = fileURLToPath(new URL('../../../../packages/contrato/casos/copas.json', import.meta.url));

const Fecha = z.string().regex(/^\d{4}-\d{2}-\d{2}$/);
/** Instante en UTC con milisegundos, como lo devuelve la API. */
const Instante = z.string().regex(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/);
/** UUID en minúsculas: el desempate por id compara el texto en minúsculas (= orden de `uuid`). */
const Id = z.string().regex(/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/);

export const CATEGORIAS_COPAS = [
  'tope',
  'desmarcar',
  'revivir',
  'empate',
  'medianoche',
  'cambio-hora',
  'zona',
  'varios-dias',
] as const;

const Completado = z.strictObject({ id: Id, completedAt: Instante, deleted: z.boolean() });
const Esperado = z.strictObject({ cupDate: Fecha, pointsAwarded: z.union([z.literal(0), z.literal(1)]) });

export const CasoCopas = z.strictObject({
  nombre: z.string().min(1),
  categoria: z.enum(CATEGORIAS_COPAS),
  zona: z.string().min(1),
  tope: z.number().int().min(1).max(1000),
  completados: z.array(Completado).min(1),
  esperado: z.record(Id, Esperado),
});

const BateriaCopas = z.strictObject({ version: z.literal(1), casos: z.array(CasoCopas).min(1) });

export const copas = BateriaCopas.parse(JSON.parse(readFileSync(RUTA, 'utf8')));
export type CasoCopas = z.infer<typeof CasoCopas>;
