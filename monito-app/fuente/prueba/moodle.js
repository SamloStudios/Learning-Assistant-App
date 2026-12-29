// Prueba el lector y la detección con páginas armadas como las de Moodle 3 y 4 (tema tipo Boost/Moove).
// Son imitaciones: la página real pide la sesión del alumno.
const { chromium } = require('/opt/node22/lib/node_modules/playwright'), fs = require('fs'), assert = require('assert');
const B = 'https://g01.prepaenlinea.sep.gob.mx/c1';
const ALUMNO = 'NOMBRE_DEL_ALUMNO', OTRO = 'NOMBRE_DE_OTRO', INTRO = 'Elabora un texto de una cuartilla donde compares la célula animal y la vegetal. Investiga en al menos dos fuentes confiables y cítalas en formato APA.';
const marco = (id, title, h1, main) => `<!doctype html><meta charset=utf-8><title>${title}</title><body id="${id}"><nav class="navbar"><div class="usermenu">${ALUMNO}</div></nav><div id="page"><header id="page-header"><h1>${h1}</h1></header><section id="region-main"><div role="main">${main}</div></section><aside id="block-region-side-pre">Mensajes de ${OTRO} <a href="${B}/mod/resource/view.php?id=999">Reglamento</a></aside></div>`;
const estado = `<div class="submissionstatustable"><h3>Estado de la entrega</h3><table><tr><th>Estatus</th><td>Enviado por ${ALUMNO}</td></tr><tr><th>Fecha de entrega</th><td>domingo, 11 de enero de 2027, 23:59</td></tr><tr><th>Archivos enviados</th><td><a href="${B}/pluginfile.php/7/assignsubmission_file/submission_files/1/${ALUMNO}.docx">${ALUMNO}.docx</a></td></tr></table></div><div class="feedback"><h3>Comentario</h3><p>Muy bien, ${ALUMNO}. 95</p></div><form><button>Editar entrega</button></form>`;
const adj = `<div id="assign_files_tree"><a href="${B}/pluginfile.php/7/mod_assign/introattachment/0/M03_S1_Actividad%20integradora.pdf?forcedownload=1">M03_S1_Actividad integradora.pdf</a></div>`;
const casos = {
  tarea4: { ruta: '/mod/assign/view.php?id=10', html: marco('page-mod-assign-view', 'Actividad integradora 1. La célula | Aula', 'Actividad integradora 1. La célula', `<div class="activity-header"><div data-region="activity-dates">Cierre: domingo, 11 de enero de 2027, 23:59</div><div class="activity-description" id="intro"><div class="no-overflow"><h2>Instrucciones</h2><p>${INTRO}</p></div>${adj}</div></div>${estado}`),
    ve: p => { assert.equal(p.titulo, 'Actividad integradora 1. La célula'); assert(p.texto.includes(INTRO) && p.texto.includes('11 de enero')); assert.equal(p.adjuntos.length, 1); }, ofrece: true },
  tarea3: { ruta: '/mod/assign/view.php?id=11', html: marco('page-mod-assign-view', 'M03: Actividad integradora 2', 'Módulo 3. Lectura y redacción', `<h2>Actividad integradora 2</h2><div id="intro" class="box"><div class="no-overflow"><h2>Instrucciones</h2><p>${INTRO}</p></div></div>${estado}`),
    ve: p => { assert.equal(p.titulo, 'Actividad integradora 2'); assert(p.texto.includes('Fecha de entrega: domingo')); }, ofrece: true },
  editando: { ruta: '/mod/assign/view.php?id=10&action=editsubmission', html: marco('page-mod-assign-editsubmission', 'Actividad integradora 1', 'Actividad integradora 1', `<p>${INTRO}</p><form>Mi borrador</form>`), ofrece: false },
  foro: { ruta: '/mod/forum/view.php?id=12', html: marco('page-mod-forum-view', 'Foro de integración | Aula', 'Foro de integración', `<div class="activity-description" id="intro">${INTRO} Comenta la participación de un compañero.</div><table class="discussion-list"><tr><td>Mi aporte</td><td>${OTRO}</td></tr></table>`), ve: p => assert(p.texto.includes(INTRO)), ofrece: true },
  debate: { ruta: '/mod/forum/discuss.php?d=3', html: marco('page-mod-forum-discuss', 'Foro: Consigna', 'Foro', `<article class="forumpost"><header>Asesor</header><div class="post-content-container">${INTRO} Responde con un ejemplo de tu comunidad.</div><article class="forumpost"><div class="post-content-container">Opino que… ${OTRO}</div></article></article>`), ve: p => assert(p.texto.includes(INTRO) && !p.texto.includes('Opino')), ofrece: true },
  curso: { ruta: '/course/view.php?id=2', html: marco('page-course-view-topics', 'Curso: Módulo 3', 'Módulo 3', `<ul><li class="activity">Actividad integradora 1. Instrucciones, fecha de entrega y rúbrica. Agregar entrega. ${INTRO} ${INTRO}</li><li class="activity resource"><img src="${B}/theme/image.php/moove/core/1/f/pdf-24"><a href="${B}/mod/resource/view.php?id=20">Guía de la semana<span class="accesshide"> Archivo</span></a></li><li class="activity"><img src="${B}/theme/image.php/moove/core/1/f/powerpoint-24"><a href="${B}/mod/resource/view.php?id=21">Diapositivas</a></li></ul>`), ve: p => assert.deepEqual(p.adjuntos.map(a => a.nombre), ['Guía de la semana']), ofrece: false },
  tablero: { ruta: '/my/', html: marco('page-my-index', 'Tablero', 'Tablero', `Actividad integradora 1: fecha de entrega, instrucciones y rúbrica. ${INTRO} ${INTRO}`), ofrece: false },
  imagen: { ruta: '/mod/assign/view.php?id=13', html: marco('page-mod-assign-view', 'Actividad 3', 'Actividad 3', `<div id="intro"><img src="${B}/pluginfile.php/1/a.png"></div>`), ve: p => assert(p.texto.length < 40 && p.medios === 1), ofrece: false },
};
const fondo = fs.readFileSync(__dirname + '/../ext/fondo.js', 'utf8');
const parece = eval('(' + fondo.match(/const parece = ([\s\S]*?\n});?\n/)[1].replace(/;$/, '') + ')');
const esPortal = u => { const h = new URL(u).hostname; return h === 'sep.gob.mx' || h.endsWith('.sep.gob.mx'); };
(async () => {
  const b = await chromium.launch(), p = await b.newPage(); let fallas = 0;
  await p.route('**/*', r => { const c = Object.values(casos).find(c => B + c.ruta === r.request().url()); return c ? r.fulfill({ contentType: 'text/html; charset=utf-8', body: c.html }) : r.abort(); });
  for (const [n, c] of Object.entries(casos)) {
    try {
      await p.goto(B + c.ruta); const antes = await p.content();
      const r = await p.evaluate(fs.readFileSync(__dirname + '/../ext/lector.js', 'utf8').replace(/^(\/\/.*\n)+/, ''));
      assert.equal(await p.content(), antes, 'cambió la página'); assert(esPortal(p.url()));
      const todo = JSON.stringify(r); assert(!todo.includes(ALUMNO) && !todo.includes(OTRO), 'nombres: ' + todo);
      c.ve?.(r); assert.equal(parece({ ...r, url: p.url() }), c.ofrece, 'ofrece'); console.log('ok   ', n);
    } catch (e) { fallas++; console.log('FALLA', n, String(e).slice(0, 700)); }
  }
  console.log('fallas', fallas); await b.close();
})();
