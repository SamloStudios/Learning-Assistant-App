// Une la página con la app de escritorio. Se inyecta antes de cargar la página.
(ini => {
  const H = webkit.messageHandlers.monito;
  const llama = async (op, d = {}) => {
    const r = JSON.parse(await H.postMessage(JSON.stringify({ ...d, op })));
    if (r.gasto !== undefined) { M.gasto = r.gasto; M.tope = r.tope; }
    if (!r.ok) throw { code: r.code || 'upstream_error', error: r.error || 'Algo falló' };
    return r;
  };
  const datos = {}; let reloj = 0, ultima = 0, flotaAntes = '';
  const envia = () => { reloj = 0; ultima = Date.now(); if (datos.S) llama('guardar', { estado: { S: datos.S, img: datos.img || {}, visto: datos.visto, ...(datos.fondo ? { fondo: datos.fondo } : {}) } }).catch(() => {}); };
  const oyen = new Map(); let sig = 1;
  const b64 = async b => { const u = new Uint8Array(await b.arrayBuffer()); let s = ''; for (let i = 0; i < u.length; i += 32768) s += String.fromCharCode(...u.subarray(i, i + 32768)); return btoa(s); };
  const sample = async (texto, o = {}) => {
    if (o.signal?.aborted) throw { code: 'cancelled' };
    const id = sig++; let t = '';
    oyen.set(id, d => { t += d; o.onText?.({ text: t, delta: d }); });
    const corta = new Promise((_, no) => o.signal?.addEventListener('abort', () => { llama('cancela', { id }).catch(() => {}); no({ code: 'cancelled' }); }));
    try {
      const imagenes = await Promise.all((o.images || []).map(b64));
      const r = await Promise.race([llama('ia', { id, modelo: o.model, esfuerzo: o.effort, texto, imagenes, salida: o.salida }), corta]);
      return { text: r.texto, truncated: r.cortado };
    } finally { oyen.delete(id); }
  };
  sample.json = async (texto, o) => {
    const { text } = await sample(texto, { ...o, onText: undefined });
    const a = text.search(/[{[]/), z = Math.max(text.lastIndexOf('}'), text.lastIndexOf(']'));
    try { return JSON.parse(text.slice(a, z + 1)); } catch { throw { code: 'invalid_json' }; }
  };
  sample.limits = async () => ({ images: { maxCount: 3 } });
  const M = window.MONITO = { ...ini, llama, sample,
    guarda(k, v) {
      if (ini.rol !== 'alumno') return;
      if (k.endsWith('.visto')) { datos.visto = v; if (Date.now() - ultima > 20000) envia(); return; }
      if (k.endsWith('.img')) datos.img = v; else if (k.endsWith('.fondo')) datos.fondo = v; else if (k === 'monito.v1') datos.S = v; else return;
      if (!reloj) reloj = setTimeout(envia, 400);
    },
    flota(e) { if (ini.rol !== 'alumno') return; const j = JSON.stringify(e); if (j !== flotaAntes) { flotaAntes = j; llama('flota', { e }).catch(() => {}); } },
    trozo: (id, d) => oyen.get(id)?.(d) };
  datos.img = ini.estado?.img; datos.fondo = ini.estado?.fondo;
})(__INI__);
