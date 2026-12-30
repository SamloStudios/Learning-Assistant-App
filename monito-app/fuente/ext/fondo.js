const HOST = 'mx.monito.puente';
let puerto = null, portales = ['sep.gob.mx'], sig = 1;
const espera = new Map(), clics = new Map(), ofrecidas = new Map();

const esPortal = url => {
  try { const u = new URL(url), h = u.hostname.toLowerCase(); return u.protocol === 'https:' && portales.some(p => h === p || h.endsWith('.' + p)); } catch { return false; }
};
const conecta = () => {
  if (puerto) return;
  try { puerto = chrome.runtime.connectNative(HOST); } catch { puerto = null; return; }
  puerto.onMessage.addListener(m => {
    if (m.id && espera.has(m.id)) { espera.get(m.id)(m); espera.delete(m.id); }
    else if (m.portales) portales = m.portales;
    else if (m.evento) evento(m.evento).catch(e => console.warn('monito', e));
  });
  puerto.onDisconnect.addListener(() => {
    puerto = null;
    for (const f of espera.values()) f({ ok: false, error: 'Se cortó la conexión con el monito' });
    espera.clear();
  });
};
const pide = m => new Promise(ok => {
  conecta();
  if (!puerto) return ok({ ok: false, error: 'Sin conexión con el monito' });
  const id = sig++;
  espera.set(id, ok);
  puerto.postMessage({ ...m, id });
});
const aApp = dato => pide({ op: 'a_app', dato });

// Brave tarda unos segundos en leer la lista nueva: se insiste hasta que la página abra
const insiste = new Map();
const PAUSAS = [3000, 4000, 5000, 6000, 8000, 10000];
const abre = (id, url) => { insiste.set(id, { url, n: 0 }); otra(id); };
const otra = id => {
  const p = insiste.get(id);
  if (!p) return;
  if (p.n >= PAUSAS.length) { insiste.delete(id); aApp({ tipo: 'aviso', texto: 'La página no abrió. Vuelve a tocar el enlace en un momento.' }); return; }
  setTimeout(() => insiste.get(id) === p && chrome.tabs.update(id, { url: p.url }).catch(() => insiste.delete(id)), PAUSAS[p.n++]);
};

// ---- Leer la tarea ----
const lee = async tab => {
  const partes = await chrome.scripting.executeScript({ target: { tabId: tab.id, allFrames: true }, files: ['lector.js'] });
  // Los marcos de video solo aportan botones del reproductor
  const r = partes.map(p => p.result).filter((x, i) => x && (i === 0 || !/^https:\/\/([\w-]+\.)*(youtube|youtube-nocookie|vimeo|google|spotify)\.com\//.test(x.url)));
  const principal = r[0] || { titulo: tab.title, texto: '', adjuntos: [] };
  // El contenido puede venir en un marco interno: se juntan los que tengan texto
  const texto = r.map(x => x.texto).filter((t, i, l) => t.length > 40 && l.indexOf(t) === i).join('\n\n').slice(0, 60000);
  const urls = new Set();
  const adjuntos = r.flatMap(x => x.adjuntos).filter(a => !urls.has(a.url) && urls.add(a.url)).slice(0, 12);
  return { url: tab.url, moodle: !!principal.moodle, intento: !!principal.intento, hecha: !!principal.hecha, rubrica: principal.rubrica || '', medios: principal.medios || 0, titulo: principal.titulo || tab.title || '', texto, adjuntos };
};
const parece = p => {
  if (p.moodle) {
    const u = new URL(p.url), [, tipo, hoja] = u.pathname.match(/\/mod\/(\w+)\/(\w+)\.php$/) || [];
    // El tablero, el curso y las calificaciones nombran muchas tareas, pero no son una
    if (p.hecha || /no est[aá] disponible actualmente|not currently available/i.test(p.texto)) return false;
    if (!tipo || /^(edit|grad)/.test(u.searchParams.get('action') || '')) return false;
    if (/^(assign|workshop|quiz)$/.test(tipo)) return hoja === 'view' && (p.texto.length > 60 || p.adjuntos.length > 0);
    if (tipo === 'forum') return /^(view|discuss)$/.test(hoja) && p.texto.length > 150;
    if (hoja !== 'view') return false;
  }
  const t = (p.titulo + '\n' + p.texto).toLowerCase();
  const pistas = [/actividad(es)? integradora/, /\bcasos?\b/, /instrucciones|indicaciones/, /r[uú]brica|criterios de evaluaci[oó]n/, /fecha (l[ií]mite|de entrega)|entregar|env[ií]o|agregar entrega/, /qu[eé] (voy a|vas a|necesito) (hacer|aprender)/, /\bforo\b/];
  return t.length > 300 && pistas.filter(x => x.test(t)).length >= 2;
};
const enB64 = async b => { const u = new Uint8Array(b); let s = ''; for (let i = 0; i < u.length; i += 32768) s += String.fromCharCode(...u.subarray(i, i + 32768)); return btoa(s); };
const documento = async (url, nombre, dentro = false) => {
  const r = await fetch(url, { credentials: 'include' });
  if (!r.ok) return { ok: false, error: 'El portal no dejó bajar el documento' };
  const b = await r.arrayBuffer();
  if (b.byteLength > 25e6) return { ok: false, error: 'El documento pasa de 25 MB' };
  if (/text\/html/.test(r.headers.get('content-type') || '')) {
    if (/\/login\//.test(r.url)) return { ok: false, error: 'La sesión del portal se cerró. Entra otra vez y vuelve a intentarlo.' };
    // Moodle puede mostrar el documento dentro de una página: se busca su dirección real, una sola vez
    const html = new TextDecoder().decode(b).replace(/&amp;/g, '&');
    const real = [...html.matchAll(/(?:href|src|data)="([^"]+pluginfile\.php\/[^"]+)"/g)].map(x => new URL(x[1], r.url)).find(x => x.origin === new URL(r.url).origin && /\.(pdf|docx|odt)$/i.test(x.pathname));
    if (real && !dentro) return documento(real.href, nombre, true);
  }
  if (/text\/html/.test(r.headers.get('content-type') || '')) return { ok: false, error: 'Ese enlace abre una página, no un documento. Ábrelo y toca «Leer esta tarea»' };
  return pide({ op: 'extraer', nombre: nombre || url.split('/').pop().split('?')[0], b64: await enB64(b) });
};
const activa = async () => (await chrome.tabs.query({ active: true, lastFocusedWindow: true }))[0];

async function evento(e) {
  if (e.tipo === 'lee_activa') {
    const tab = await activa();
    if (!tab?.url || !/^https?:/.test(tab.url)) return aApp({ tipo: 'tarea', re: e.re, error: 'Abre la tarea en Brave y déjala al frente.' });
    try {
      if (/\.pdf($|\?)/i.test(tab.url)) { const d = await documento(tab.url); return aApp(d.ok ? { tipo: 'tarea', re: e.re, url: tab.url, titulo: d.nombre, texto: d.texto, adjuntos: [] } : { tipo: 'tarea', re: e.re, error: d.error }); }
      const p = await lee(tab);
      if (p.intento) return aApp({ tipo: 'tarea', re: e.re, error: 'Estás dentro del cuestionario y aquí no leo las preguntas. Si un tema se te complica, pregúntame por el tema.' });
      if (p.texto.length < 40 && !p.adjuntos.length) return aApp({ tipo: 'tarea', re: e.re, error: p.medios ? 'Aquí las instrucciones vienen en una imagen o un video. Escríbelas con tus palabras en «Cambiar de tarea».' : 'En esta página no veo instrucciones. Abre la actividad y vuelve a intentarlo.' });
      return aApp({ tipo: 'tarea', re: e.re, ...p });
    } catch { return aApp({ tipo: 'tarea', re: e.re, error: 'No pude leer esa página. Copia las instrucciones y pégalas.' }); }
  }
  if (e.tipo === 'baja') {
    // Solo documentos de la página que se leyó, con la sesión del alumno
    let d; try { d = await documento(e.url, e.nombre); } catch { d = { ok: false, error: 'No pude bajar el documento' }; }
    return aApp({ tipo: 'documento', re: e.re, ok: d.ok, error: d.error, nombre: e.nombre, texto: d.texto });
  }
  if (e.tipo === 'descanso') {
    // Se retoma lo que quedó abierto en el descanso anterior
    const { guardadas = [] } = await chrome.storage.local.get('guardadas');
    await chrome.storage.local.set({ guardadas: [] });
    const urls = guardadas.length ? guardadas : ['https://www.youtube.com/'];
    for (const [i, url] of urls.slice(0, 5).entries()) abre((await chrome.tabs.create({ active: i === 0 })).id, url);
  }
  if (e.tipo === 'revisa_pestanas') await revisa();
  if (e.tipo === 'que_sitio') { ultimo = ''; avisaSitio(); }
  if (e.tipo === 'vuelve') await vuelveATarea();
}
// La política no cierra lo que ya está abierto: al terminar el descanso lo cierra la extensión
async function revisa() {
  const tabs = (await chrome.tabs.query({})).filter(t => /^https?:/.test(t.url || ''));
  const cierra = [];
  for (const t of tabs) { const r = await pide({ op: 'permitido', url: t.url }); if (r.ok && r.permitido === false) cierra.push(t); }
  if (!cierra.length) return;
  // Para el siguiente descanso solo se guardan los videos
  const { guardadas = [] } = await chrome.storage.local.get('guardadas');
  await chrome.storage.local.set({ guardadas: [...new Set([...cierra.map(t => t.url).filter(u => /^https:\/\/([\w-]+\.)*youtube\.com\//.test(u)), ...guardadas])].slice(0, 5) });
  if (cierra.length >= (await chrome.tabs.query({})).length) await chrome.tabs.create({});
  await chrome.tabs.remove(cierra.map(t => t.id));
}

// ---- Avisar cuando se abre una tarea del portal ----
chrome.tabs.onUpdated.addListener((id, c, tab) => {
  if (c.status !== 'complete' || !esPortal(tab.url)) return;
  setTimeout(async () => {
    try { const p = await lee(tab); if (p.hecha) aApp({ tipo: 'aula', url: p.url }); if (parece(p) && Date.now() - (ofrecidas.get(tab.url) || 0) > 3e5) { ofrecidas.set(tab.url, Date.now()); aApp({ tipo: 'parece_tarea', ...p }); } } catch { /* la pestaña se cerró */ }
  }, 1200);
});

// ---- Sitio al frente: solo su nombre y el título; la app lo usa durante una meta y no lo guarda ----
let ultimo = '', rSitio = 0;
const avisaSitio = () => {
  clearTimeout(rSitio);
  rSitio = setTimeout(async () => {
    const w = await chrome.windows.getLastFocused().catch(() => null), t = w?.focused && !w.incognito ? await activa() : null;
    const u = t && /^https?:/.test(t.url || '') ? new URL(t.url) : null, propio = u && (u.hostname === '127.0.0.1' || esPortal(t.url));
    const sitio = u && !propio ? u.hostname.replace(/^www\./, '') : '', titulo = sitio ? (t.title || '').slice(0, 120) : '';
    const intento = !!u && esPortal(t.url) && /\/mod\/quiz\/(attempt|summary|review|startattempt)\.php$/.test(u.pathname);
    const clave = sitio + titulo + intento;
    if (clave === ultimo) return;
    ultimo = clave;
    aApp({ tipo: 'sitio', sitio, titulo, intento });
  }, 1000);
};
chrome.tabs.onActivated.addListener(avisaSitio);
chrome.tabs.onUpdated.addListener((id, c) => { if (c.url || c.title || c.status === 'complete') avisaSitio(); });
chrome.windows.onFocusChanged.addListener(avisaSitio);
// Vuelve a la página del portal que estaba abierta, o a la página de inicio
const vuelveATarea = async () => {
  const t = (await chrome.tabs.query({})).filter(x => esPortal(x.url)).sort((a, b) => (b.lastAccessed || 0) - (a.lastAccessed || 0))[0];
  if (!t) { await chrome.tabs.create({}); return; }
  await chrome.tabs.update(t.id, { active: true });
  await chrome.windows.update(t.windowId, { focused: true });
};

// ---- Enlaces del portal ----
chrome.runtime.onMessage.addListener((m, de) => {
  if (m.tipo === 'clic' && de.tab && esPortal(de.url)) clics.set(de.tab.id, { origen: de.url, t: Date.now() });
});
const hijas = new Map();
chrome.webNavigation.onCreatedNavigationTarget.addListener(d => hijas.set(d.tabId, d.sourceTabId));
chrome.webNavigation.onErrorOccurred.addListener(async d => {
  if (d.frameId !== 0 || !/BLOCKED_BY_ADMINISTRATOR/.test(d.error) || !/^https?:/.test(d.url)) return;
  if (insiste.has(d.tabId)) return otra(d.tabId);
  const c = clics.get(d.tabId) || clics.get(hijas.get(d.tabId));
  if (!c || Date.now() - c.t > 20000) return;
  c.t = 0;
  const r = await pide({ op: 'enlace', url: d.url, origen: c.origen });
  if (r.ok) { abre(d.tabId, d.url); aApp({ tipo: 'aviso', texto: 'Es un enlace de tu tarea. Lo abro en unos segundos.' }); }
  else aApp({ tipo: 'aviso', texto: 'No pude abrir ese enlace: ' + (r.error || 'intenta otra vez') });
});
// La página de inicio (127.0.0.1) carga en toda pestaña nueva y no cuenta como abierta
chrome.webNavigation.onCompleted.addListener(d => { if (d.frameId === 0 && insiste.get(d.tabId)?.url && /^https?:/.test(d.url) && new URL(d.url).hostname !== '127.0.0.1') insiste.delete(d.tabId); });
chrome.tabs.onRemoved.addListener(id => { insiste.delete(id); clics.delete(id); hijas.delete(id); });

chrome.alarms.create('viva', { periodInMinutes: 0.5 });
chrome.alarms.onAlarm.addListener(conecta);
chrome.runtime.onStartup.addListener(conecta);
chrome.runtime.onInstalled.addListener(async () => {
  conecta();
  // Las páginas del portal que ya estaban abiertas aún no tienen el aviso de clics
  for (const t of await chrome.tabs.query({})) if (esPortal(t.url)) chrome.scripting.executeScript({ target: { tabId: t.id, allFrames: true }, files: ['pagina.js'] }).catch(() => {});
});
conecta();
