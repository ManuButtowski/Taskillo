// Vuelca a packages/contrato/casos/zonas.json las zonas horarias que el servidor puede guardar en
// el perfil: el nombre canónico (`canonicalTimezone`, el mismo que usan el registro y `PATCH /me`)
// de cada zona que conoce `Intl` en Node 24, más `UTC` y los `Etc/GMT±N`, que `Intl` acepta aunque
// `supportedValuesOf` no los liste. La app comprueba que su base de zonas las conoce todas
// (apps/app/test/alarms/zonas_del_servidor_test.dart). Regenerar con `pnpm zonas` tras subir de
// versión Node (su ICU trae la lista).
import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { canonicalTimezone } from '../../../apps/api/src/auth/registration.js';

const candidatas = [
  ...Intl.supportedValuesOf('timeZone'),
  'UTC',
  'Etc/UTC',
  'Etc/GMT',
  ...Array.from({ length: 12 }, (_, i) => `Etc/GMT+${i + 1}`),
  ...Array.from({ length: 14 }, (_, i) => `Etc/GMT-${i + 1}`),
];
const zonas = [
  ...new Set(candidatas.map(canonicalTimezone).filter((z): z is string => z !== null)),
].sort();

const destino = fileURLToPath(new URL('../casos/zonas.json', import.meta.url));
writeFileSync(
  destino,
  `${JSON.stringify({ version: 1, node: process.versions.node, icu: process.versions.icu, zonas }, null, 2)}\n`,
);
console.log(`${zonas.length} zonas en ${destino}`);
