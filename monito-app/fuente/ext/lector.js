// Se ejecuta dentro de una página para leer su texto y sus documentos.
// En Moodle deja fuera lo que no es la tarea: entregas, calificaciones, comentarios y mensajes de otros.
(() => {
  const hoja = /\/mod\/(\w+)\/(\w+)\.php$/.exec(location.pathname) || [];
  const moodle = !!hoja[1] || !!document.querySelector('body[id^="page-mod-"],body[id^="page-course-"],body[id^="page-my-"]');
  const zona = moodle && (document.querySelector('#region-main') || document.querySelector('[role=main]'));
  const discusion = document.body.id === 'page-mod-forum-discuss';
  const primero = zona && discusion && zona.querySelector('.forumpost .post-content-container,.forumpost .posting,.forumpost');
  const raiz = primero || zona || document.querySelector('main,[role=main],article') || document.body;
  // Manda la dirección: hay aulas que cambian el identificador de la página de inicio y parecía un intento
  const cuestionario = hoja[1] === 'quiz' ? hoja[2] : /^page-mod-quiz-(\w+)/.exec(document.body.id)?.[1];
  // Las preguntas y las respuestas de un cuestionario no se leen nunca
  if (cuestionario && cuestionario !== 'view') return { url: location.href, moodle, intento: true, titulo: '', texto: '', rubrica: '', adjuntos: [], medios: 0 };
  const limpio = t => (t || '').trim().replace(/\s+/g, ' ');

  const AJENO = '.que,.submissionstatustable,.submissionsummarytable,.submissionlinks,.feedback,.feedbacktable,.quizattemptsummary,.quizattempt,.continuebutton,' +
    '.discussion-list,.forumheaderlist,.forumpost .forumpost,.comment-ctrl,.comment-area,.userpicture,.activity-navigation,.completion-info,' +
    '[data-region="completion-info"],form,.accesshide,.sr-only,.visually-hidden';
  const ajeno = moodle ? [...raiz.querySelectorAll(AJENO)] : [];
  const plazos = [];
  for (const f of moodle ? raiz.querySelectorAll('.submissionstatustable tr,.submissionsummarytable tr') : []) {
    const c = [...f.cells].map(x => limpio(x.innerText));
    if (/^(fecha (de entrega|l[ií]mite)|due date|cut-?off date)/i.test(c[0] || '')) plazos.push(c.join(': '));
  }
  for (const f of moodle ? document.querySelectorAll('[data-region="activity-dates"],.activity-dates') : []) if (!raiz.contains(f)) plazos.push(...f.innerText.split('\n').map(limpio).filter(Boolean));

  // La rúbrica viene dentro del estado de la entrega: se copian los criterios y sus puntos, no el estado ni la calificación
  let rubrica = '';
  const estado = moodle && raiz.querySelector('.submissionstatustable'), tablas = estado ? [...estado.querySelectorAll('[class*="gradingform"] table')].filter(t => !t.parentElement.closest('table')) : [];
  if (tablas.length) {
    const fuera = [...estado.querySelectorAll('table,form,.submissionsummarytable,.comment-ctrl,.accesshide,.sr-only,h3')].filter(e => !e.contains(tablas[0]) || e === tablas[0]);
    const eran = fuera.map(e => [e, e.getAttribute('style')]);
    fuera.forEach(e => e.style.setProperty('display', 'none', 'important'));
    rubrica = estado.innerText.trim();
    for (const [e, s] of eran) { e.setAttribute('style', s || ''); if (s === null) e.removeAttribute('style'); }
    for (const f of tablas.flatMap(t => [...t.rows])) {
      const [criterio, niveles] = f.cells;
      if (!niveles) continue;
      const n = [...niveles.querySelectorAll('.level')].map(x => limpio(x.innerText)).filter(Boolean);
      rubrica += '\n- ' + limpio(criterio.innerText) + '\n  ' + (n.length ? n.join(' | ') : limpio(niveles.innerText));
    }
    rubrica = rubrica.replace(/\n{3,}/g, '\n\n').slice(0, 8000);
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
  // El encabezado de esta página puede ser el curso: la pestaña dice «curso: actividad», así que vale el que aparece más al final
  const llano = t => limpio(t).toLowerCase().replace(/\.$/, ''), pestana = llano(document.title);
  const nombres = [...document.querySelectorAll('h1,h2,h3,.breadcrumb li:last-child')].map(h => limpio(h.innerText)).filter(t => t && pestana.includes(llano(t))).sort((a, b) => (pestana.lastIndexOf(llano(b)) + llano(b).length) - (pestana.lastIndexOf(llano(a)) + llano(a).length) || b.length - a.length);
  const titulo = (moodle && nombres[0]) || limpio(document.querySelector('h1')?.innerText) || document.title.replace(/\s*\|[^|]*$/, '').replace(/^[^:]{1,40}:\s*/, '') || document.title;
  // En un cuestionario, lo que sigue a las instrucciones son los intentos y la calificación del alumno
  let terminados = 0, hecha = !!raiz.querySelector('.submissionstatussubmitted');
  if (cuestionario) {
    const corte = texto.search(/^\s*(calificaci[oó]n m[aá]s alta: ?\d|(su|tu) calificaci[oó]n|(sus|tus) intentos|(resumen de )?(sus |tus )?intentos (previos|anteriores)|resumen de (sus|tus) intentos|highest grade: ?\d|your attempts|summary of your (previous )?attempts)/im);
    const fin = [...(corte < 0 ? '' : texto.slice(corte)).matchAll(/(?:^|[\n\t])[ \t]*(?:(?:estado|estatus|status|state)\s*:?\s*)?(?:terminado|finalizado|finished)\b/gi)].length;
    terminados = Math.max(fin, raiz.querySelectorAll('.quizattemptsummary .statedetails').length);
    hecha = terminados > 0;
    if (corte >= 0) texto = texto.slice(0, corte);
    texto = 'Cuestionario que se contesta en el aula.\n' + texto.trim();
  }
  // Hay aulas que ponen las instrucciones fuera de la región principal
  if (moodle && !discusion) {
    const fuera = [...document.querySelectorAll('.activity-header,.activity-description,#intro')].filter(e => !raiz.contains(e) && !e.contains(raiz));
    for (const e of fuera.filter(e => !fuera.some(o => o !== e && o.contains(e)))) { const t = (e.innerText || '').trim(); if (t && !texto.includes(t)) texto = t + '\n' + texto; }
    if (!cuestionario && texto.trim().length < 60) {
      const caja = document.querySelector('#page-content') || document.querySelector('#page') || document.body;
      const quita = [...caja.querySelectorAll(AJENO + ',nav,header,footer,aside,[role=navigation],.usermenu')], eran = quita.map(e => [e, e.getAttribute('style')]);
      quita.forEach(e => e.style.setProperty('display', 'none', 'important'));
      const t = (caja.innerText || '').trim();
      for (const [e, s] of eran) { e.setAttribute('style', s || ''); if (s === null) e.removeAttribute('style'); }
      if (t.length > texto.trim().length) texto = t;
    }
  }
  texto = [...plazos.filter(p => !texto.includes(p)), texto.replace(/\n{3,}/g, '\n\n').trim()].join('\n');
  return { url: location.href, moodle, titulo: titulo.slice(0, 160), texto: texto.slice(0, 60000), adjuntos: adjuntos.slice(0, 12), rubrica, hecha, terminados, curso: /(?:^|\s)course-(\d+)/.exec(document.body.className)?.[1] || '', medios: raiz.querySelectorAll('img[src*="pluginfile"],video,iframe').length };
})();
