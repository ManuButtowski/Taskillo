// Forma y coherencia interna de la batería compartida de privacidad (T001; research R2, R3 y R12;
// contracts/casos-compartidos.md). No prueba el servidor (eso es `decideAccess`, `classifyTask` y
// el cuadrante, en el bloque 2 y 3): comprueba que el fichero es válido y que cada `esperado`
// respeta las reglas generales por sí mismo. No sustituye a la revisión a mano.
import { describe, expect, it } from 'vitest';
import { AMISTADES, MODOS, RUTAS_ACCESO, privacidad, type HechosAcceso } from './privacidad.js';

const cmp = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0);

function diaAnterior(dia: string): string {
  const d = new Date(`${dia}T00:00:00.000Z`);
  d.setUTCDate(d.getUTCDate() - 1);
  return d.toISOString().slice(0, 10);
}

describe('privacidad.json → acceso', () => {
  const casos = privacidad.acceso;

  it('cubre las seis rutas y los doce casos mínimos', () => {
    expect([...new Set(casos.map((c) => c.ruta))].sort()).toEqual([...RUTAS_ACCESO].sort());
    for (let n = 1; n <= 12; n++) {
      expect(casos.some((c) => c.nombre.startsWith(`${n}.`) || c.nombre.startsWith(`${n}b.`)), `caso ${n}`).toBe(true);
    }
    for (const ruta of RUTAS_ACCESO) {
      expect(casos.some((c) => c.ruta === ruta && c.esperado === 'ok'), `${ruta} con ok`).toBe(true);
      expect(casos.some((c) => c.ruta === ruta && c.esperado === 'not_found'), `${ruta} con not_found`).toBe(true);
    }
  });

  it('no hay dos casos con la misma ruta y los mismos hechos', () => {
    const claves = casos.map((c) => `${c.ruta}|${JSON.stringify(c.hechos)}`);
    expect(new Set(claves).size).toBe(claves.length);
  });

  it('los hechos son coherentes (un destino inexistente no tiene relación; yo mismo, tampoco)', () => {
    const coherentes = (h: HechosAcceso) => {
      if (!h.targetExists) {
        return !h.isSelf && !h.targetSocial && !h.targetShare && h.friendship === 'none' && !h.blockedByTarget && !h.blockedByViewer;
      }
      if (h.isSelf) {
        return h.friendship === 'none' && !h.blockedByTarget && !h.blockedByViewer && h.targetSocial === h.viewerSocial;
      }
      return AMISTADES.includes(h.friendship);
    };
    for (const c of casos) expect(coherentes(c.hechos), `${c.nombre} (${c.ruta})`).toBe(true);
  });

  it('cada esperado respeta las reglas generales de R2', () => {
    for (const c of casos) {
      const h = c.hechos;
      const donde = `${c.nombre} (${c.ruta})`;
      // 1. Lo social apagado de quien llama va antes que todo lo demás.
      expect(c.esperado === 'social_disabled', donde).toBe(!h.viewerSocial);
      if (!h.viewerSocial) continue;
      // 2. Inexistente, me bloqueó o apagado: el 404 uniforme en todas las rutas.
      if (!h.targetExists || h.blockedByTarget || !h.targetSocial) expect(c.esperado, donde).toBe('not_found');
      // 3. `self` solo en las tres rutas por nombre o token.
      if (c.esperado === 'self') expect(['lookup', 'request', 'invite'], donde).toContain(c.ruta);
      // 4. `blocked_by_you` solo en solicitud e invitación.
      if (c.esperado === 'blocked_by_you') expect(['request', 'invite'], donde).toContain(c.ruta);
      // Lecturas de amigo: amistad aceptada, sin bloqueos y, en el cuadrante, compartir encendido.
      if (c.esperado === 'ok' && (c.ruta === 'schedule' || c.ruta === 'cups')) {
        expect(h.friendship, donde).toBe('accepted');
        expect(h.blockedByTarget || h.blockedByViewer, donde).toBe(false);
        if (c.ruta === 'schedule') expect(h.targetShare, donde).toBe(true);
      }
      // Aceptar: solo una solicitud suya pendiente hacia mí.
      if (c.ruta === 'accept' && c.esperado === 'ok') expect(h.friendship, donde).toBe('pending_in');
      if (c.ruta === 'accept') expect(['ok', 'not_found', 'social_disabled'], donde).toContain(c.esperado);
    }
  });
});

describe('privacidad.json → clasificacion', () => {
  it('cubre una vez cada combinación (sin grupo, vivo × visible × modo)', () => {
    const claves = privacidad.clasificacion.map((c) =>
      c.grupo === null ? 'null' : `${c.grupo.vivo}|${c.grupo.visible}|${c.grupo.modo}`,
    );
    const todas = ['null'];
    for (const vivo of [true, false]) for (const visible of [true, false]) for (const modo of MODOS) todas.push(`${vivo}|${visible}|${modo}`);
    expect([...claves].sort()).toEqual(todas.sort());
  });

  it('solo un grupo vivo puede dar visible u oculto', () => {
    for (const c of privacidad.clasificacion) {
      if (c.esperado !== 'busy') expect(c.grupo?.vivo, c.nombre).toBe(true);
    }
  });
});

describe('privacidad.json → cuadrante', () => {
  it('los nombres son únicos', () => {
    const nombres = privacidad.cuadrante.map((c) => c.nombre);
    expect(new Set(nombres).size).toBe(nombres.length);
  });

  describe.each(privacidad.cuadrante.map((c) => [c.nombre, c] as const))('%s', (_nombre, caso) => {
    it('las claves de grupo y de tarea son únicas y existen donde se usan', () => {
      const grupos = caso.grupos.map((g) => g.clave);
      const tareas = caso.tareas.map((t) => t.clave);
      expect(new Set(grupos).size).toBe(grupos.length);
      expect(new Set(tareas).size).toBe(tareas.length);
      for (const t of caso.tareas) if (t.grupo !== null) expect(grupos, t.clave).toContain(t.grupo);
      for (const e of caso.excepciones) {
        const tarea = caso.tareas.find((t) => t.clave === e.tarea);
        expect(tarea, e.tarea).toBeDefined();
        expect(tarea!.recurrencia, `excepción de ${e.tarea} sobre una tarea recurrente`).not.toBeNull();
      }
    });

    it('cada tarea tiene fecha o recurrencia, no las dos', () => {
      for (const t of caso.tareas) expect(t.fecha !== null && t.recurrencia !== null, t.clave).toBe(false);
    });

    it('el esperado solo tiene elementos del día o del anterior, en el orden de R3', () => {
      const dias = [caso.dia, diaAnterior(caso.dia)];
      for (const item of caso.esperado) expect(dias).toContain(item.date);
      for (let i = 1; i < caso.esperado.length; i++) {
        const a = caso.esperado[i - 1]!;
        const b = caso.esperado[i]!;
        const orden =
          cmp(a.date, b.date) ||
          cmp(a.startTime, b.startTime) ||
          (a.durationMinutes === b.durationMinutes ? 0 : a.durationMinutes === null ? -1 : b.durationMinutes === null ? 1 : a.durationMinutes - b.durationMinutes) ||
          (a.masked === b.masked ? 0 : a.masked ? 1 : -1) ||
          cmp(a.title, b.title);
        expect(orden, `posiciones ${i - 1} y ${i}`).toBeLessThanOrEqual(0);
      }
    });

    it('un elemento visible lleva el nombre y el color de un grupo vivo y visible del caso', () => {
      for (const item of caso.esperado) {
        if (item.masked) continue;
        const grupo = caso.grupos.find((g) => g.nombre === item.groupName && g.color === item.colorHex);
        expect(grupo, item.title).toBeDefined();
        expect(grupo!.visible && !grupo!.borrado, item.title).toBe(true);
      }
    });

    it('ninguna cadena prohibida aparece en el esperado', () => {
      const cuerpo = JSON.stringify(caso.esperado).toLowerCase();
      for (const p of caso.prohibido) expect(cuerpo.includes(p.toLowerCase()), p).toBe(false);
    });
  });
});
