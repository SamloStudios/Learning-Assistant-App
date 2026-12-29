// Se ejecuta dentro de una página para leer su texto y sus documentos.
// En Moodle deja fuera lo que no es la tarea: entregas, calificaciones, comentarios y mensajes de otros.
(() => {
  const moodle = !!document.querySelector('body[id^="page-mod-"],body[id^="page-course-"],body[id^="page-my-"]');
  const zona = moodle && (document.querySelector('#region-main') || document.querySelector('[role=main]'));
  const discusion = document.body.id === 'page-mod-forum-discuss';
  const primero = zona && discusion && zona.querySelector('.forumpost .post-content-container,.forumpost .posting,.forumpost');
  const raiz = primero || zona || document.querySelector('main,[role=main],article') || document.body;
  const limpio = t => (t || '').trim().replace(/\s+/g, ' ');

  const AJENO = '.submissionstatustable,.submissionsummarytable,.submissionlinks,.feedback,.feedbacktable,.quizattemptsummary,.quizattempt,' +
    '.discussion-list,.forumheaderlist,.forumpost .forumpost,.comment-ctrl,.comment-area,.userpicture,.activity-navigation,.completion-info,' +
    '[data-region="completion-info"],form,.accesshide,.sr-only,.visually-hidden';
  const ajeno = moodle ? [...raiz.querySelectorAll(AJENO)] : [];
  const plazos = [];
  for (const f of moodle ? raiz.querySelectorAll('.submissionstatustable tr,.submissionsummarytable tr') : []) {
    const c = [...f.cells].map(x => limpio(x.innerText));
    if (/^(fecha (de entrega|l[ií]mite)|due date|cut-?off date)/i.test(c[0] || '')) plazos.push(c.join(': '));
  }
  // innerText solo respeta la página ya dibujada: lo ajeno se esconde un instante y se devuelve igual
  const antes = ajeno.map(e => [e, e.getAttribute('style')]);
  ajeno.forEach(e => e.style.setProperty('display', 'none', 'important'));
  const adjuntos = [], vistos = new Set();
  let texto;
  try {
    texto = raiz.innerText || '';
    if (!moodle && texto.trim().length < 200 && raiz !== document.body) texto = document.body.innerText || '';
    const agrega = (dir, nombre, icono = '') => {
      let u; try { u = new URL(dir, location.href); } catch { return; }
      if (u.protocol !== 'https:' || vistos.has(u.href)) return;
      let ruta = u.pathname; try { ruta = decodeURIComponent(ruta); } catch { /* nombre mal escrito */ }
      const archivo = ruta.split('/').pop();
      const doc = /\.(pdf|docx|odt)\b/i;
      const recurso = /\/mod\/resource\/view\.php$/.test(ruta) && !/(powerpoint|spreadsheet|excel|calc|image|png|jpeg|audio|mp3|video|mp4|mpeg|archive)/i.test(icono.split('/').pop());
      const suelto = /pluginfile\.php\//.test(ruta) && !/\.\w{2,5}$/.test(archivo);
      if (!(doc.test(ruta) || doc.test(nombre) || doc.test(u.search) || recurso || suelto)) return;
      vistos.add(u.href);
      adjuntos.push({ url: u.href, nombre: (nombre || archivo).slice(0, 120) });
    };
    for (const a of (moodle ? raiz : document).querySelectorAll('a[href]')) {
      if (moodle && a.closest(AJENO)) continue;
      agrega(a.href, limpio(a.innerText || a.title || a.download), a.querySelector('img')?.src || a.closest('.activity')?.querySelector('img')?.src);
    }
    // Un PDF puede venir abierto dentro de la página
    for (const o of raiz.querySelectorAll('object[data],embed[src],iframe[src]')) {
      if (/\.pdf\b/i.test(o.data || o.src)) agrega(o.data || o.src, '');
    }
  } finally {
    for (const [e, s] of antes) { e.setAttribute('style', s || ''); if (s === null) e.removeAttribute('style'); }
  }
  // Según la versión de Moodle, el h1 es la actividad o el curso; en el segundo caso la actividad va en un h2
  const h2 = zona && [...zona.querySelectorAll('h2')].find(h => !h.closest('.no-overflow,#intro,.activity-description,.forumpost') && limpio(h.innerText) && document.title.includes(limpio(h.innerText)));
  const titulo = limpio((h2 || document.querySelector('h1'))?.innerText) || document.title;
  texto = [...plazos.filter(p => !texto.includes(p)), texto.replace(/\n{3,}/g, '\n\n').trim()].join('\n');
  return { url: location.href, moodle, titulo: titulo.slice(0, 160), texto: texto.slice(0, 60000), adjuntos: adjuntos.slice(0, 12), medios: raiz.querySelectorAll('img[src*="pluginfile"],video,iframe').length };
})();
