// Forma y coherencia interna de la batería compartida de privacidad (T001; research R2, R3 y R12;
// contracts/casos-compartidos.md). No prueba el servidor (eso es `decideAccess`, `classifyTask` y
// el cuadrante, en el bloque 2 y 3): comprueba que el fichero es válido y que cada `esperado`
// respeta las reglas generales por sí mismo. No sustituye a la revisión a mano.
// Spec 009 (T001; research R6, R8 y R11): los casos `acceso` con `"ruta": "post"` y las secciones
// `comentarios` y `publicar`, con las mismas comprobaciones de forma y de reglas generales.
import { describe, expect, it } from 'vitest';
import {
  AMISTADES,
  BLOQUEOS_DUENIO,
  BLOQUEOS_QUIEN_MIRA,
  MODOS,
  RUTAS_ACCESO,
  accesoPost,
  accesoUsuario,
  privacidad,
  type HechosAcceso,
} from './privacidad.js';

const cmp = (a: string, b: string) => (a < b ? -1 : a > b ? 1 : 0);

function diaAnterior(dia: string): string {
  const d = new Date(`${dia}T00:00:00.000Z`);
  d.setUTCDate(d.getUTCDate() - 1);
  return d.toISOString().slice(0, 10);
}

describe('privacidad.json → acceso', () => {
  const casos = accesoUsuario;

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

describe('privacidad.json → acceso con "ruta": "post" (spec 009)', () => {
  const casos = accesoPost;

  it('cubre los doce casos mínimos, con ok, not_found y social_disabled', () => {
    for (let n = 1; n <= 12; n++) {
      expect(casos.some((c) => c.nombre.startsWith(`${n}.`)), `caso ${n}`).toBe(true);
    }
    expect(new Set(casos.map((c) => c.esperado))).toEqual(new Set(['ok', 'not_found', 'social_disabled']));
  });

  it('no hay dos casos con los mismos hechos', () => {
    const claves = casos.map((c) => JSON.stringify(c.hechos));
    expect(new Set(claves).size).toBe(claves.length);
  });

  it('los hechos son coherentes (una publicación que no existe no tiene autor ni hechos)', () => {
    for (const c of casos) {
      const h = c.hechos;
      const donde = c.nombre;
      // Sin publicación no hay autor: los mismos hechos que un destino inexistente de la 008.
      expect(h.targetExists, donde).toBe(h.post.exists);
      if (!h.post.exists) {
        expect(h.post, donde).toEqual({ exists: false, live: false, taskAlive: false, groupVisible: false, hiddenByViewer: false });
        expect(h.isSelf || h.targetSocial || h.targetShare || h.blockedByTarget || h.blockedByViewer, donde).toBe(false);
        expect(h.friendship, donde).toBe('none');
      }
      if (h.isSelf) {
        // Mi propia publicación: sin relación conmigo mismo. La API no deja ocultarla, pero un caso de
        // defensa en profundidad (QA del bloque 1, leve 4) la tiene oculta: rige la regla del autor.
        expect(h.friendship, donde).toBe('none');
        expect(h.blockedByTarget || h.blockedByViewer, donde).toBe(false);
        expect(h.targetSocial, donde).toBe(h.viewerSocial);
      }
    }
  });

  it('cada esperado respeta el orden de decideAccess("post") de data-model.md', () => {
    for (const c of casos) {
      const h = c.hechos;
      const p = h.post;
      const donde = c.nombre;
      // 1. Lo social apagado de quien mira va antes que todo, exista o no la publicación.
      expect(c.esperado === 'social_disabled', donde).toBe(!h.viewerSocial);
      if (!h.viewerSocial) continue;
      // 2. No existe, el autor está apagado o me bloqueó → 404.
      if (!p.exists || !h.targetSocial || h.blockedByTarget) {
        expect(c.esperado, donde).toBe('not_found');
        continue;
      }
      // 3. Mi propia publicación: solo si está viva (aunque su grupo ya no sea visible).
      if (h.isSelf) {
        expect(c.esperado, donde).toBe(p.live ? 'ok' : 'not_found');
        continue;
      }
      // 4. De otro: amistad aceptada, sin bloqueo mío, viva, tarea viva, grupo visible y no oculta.
      const ok =
        !h.blockedByViewer && h.friendship === 'accepted' && p.live && p.taskAlive && p.groupVisible && !p.hiddenByViewer;
      expect(c.esperado, donde).toBe(ok ? 'ok' : 'not_found');
    }
  });

  it('compartir el cuadrante no influye: solo hay ok con amistad aceptada o siendo el autor', () => {
    expect(casos.some((c) => c.esperado === 'ok' && !c.hechos.targetShare)).toBe(true);
    for (const c of casos.filter((x) => x.esperado === 'ok')) {
      expect(c.hechos.isSelf || c.hechos.friendship === 'accepted', c.nombre).toBe(true);
    }
  });
});

describe('privacidad.json → comentarios (spec 009)', () => {
  const casos = privacidad.comentarios;

  it('los nombres son únicos y cubren cada bloqueo en cada sentido', () => {
    const nombres = casos.map((c) => c.nombre);
    expect(new Set(nombres).size).toBe(nombres.length);
    for (const b of BLOQUEOS_QUIEN_MIRA) {
      expect(casos.some((c) => !c.hechos.esMio && c.hechos.bloqueoConQuienMira === b), `con quien mira: ${b}`).toBe(true);
    }
    for (const b of BLOQUEOS_DUENIO) {
      expect(casos.some((c) => !c.hechos.esMio && c.hechos.bloqueoConDuenio === b), `con el dueño: ${b}`).toBe(true);
    }
    expect(casos.some((c) => c.hechos.esMio)).toBe(true);
    expect(casos.some((c) => !c.hechos.esMio && !c.hechos.autorSocial)).toBe(true);
    expect(new Set(casos.map((c) => c.esperado))).toEqual(new Set(['visible', 'oculto']));
  });

  it('un comentario mío no tiene bloqueo conmigo mismo', () => {
    for (const c of casos.filter((x) => x.hechos.esMio)) expect(c.hechos.bloqueoConQuienMira, c.nombre).toBe('ninguno');
  });

  it('no hay dos casos con los mismos hechos', () => {
    const claves = casos.map((c) => JSON.stringify(c.hechos));
    expect(new Set(claves).size).toBe(claves.length);
  });

  it('cada esperado respeta la regla de research R8', () => {
    for (const c of casos) {
      const h = c.hechos;
      const visible = h.esMio || (h.autorSocial && h.bloqueoConQuienMira === 'ninguno' && h.bloqueoConDuenio === 'ninguno');
      expect(c.esperado, c.nombre).toBe(visible ? 'visible' : 'oculto');
    }
  });
});

describe('privacidad.json → publicar (spec 009)', () => {
  const casos = privacidad.publicar;

  it('cubre con la tarea viva una vez cada combinación (sin grupo, vivo × visible), y la tarea borrada', () => {
    const vivas = casos
      .filter((c) => c.tarea.viva && c.autorSocial !== false)
      .map((c) => (c.grupo === null ? 'null' : `${c.grupo.vivo}|${c.grupo.visible}`));
    expect([...vivas].sort()).toEqual(['null', 'false|false', 'false|true', 'true|false', 'true|true'].sort());
    expect(casos.some((c) => !c.tarea.viva && c.grupo?.vivo === true && c.grupo.visible)).toBe(true);
    const nombres = casos.map((c) => c.nombre);
    expect(new Set(nombres).size).toBe(nombres.length);
  });

  // T035 (decisión 11): lo social del autor no cambia la regla; los dos casos con autorSocial: false lo fijan.
  it('autorSocial: false con grupo vivo y visible (true) y sin grupo (false)', () => {
    const apagados = casos.filter((c) => c.autorSocial === false);
    expect(apagados.map((c) => [c.grupo === null ? 'null' : `${c.grupo.vivo}|${c.grupo.visible}`, c.esperado]).sort()).toEqual(
      [
        ['null', false],
        ['true|true', true],
      ].sort(),
    );
  });

  it('solo se publica con la tarea viva y un grupo vivo y visible', () => {
    for (const c of casos) {
      expect(c.esperado, c.nombre).toBe(c.tarea.viva && c.grupo !== null && c.grupo.vivo && c.grupo.visible);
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
