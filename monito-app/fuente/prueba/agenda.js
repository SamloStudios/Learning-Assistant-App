// Prueba la agenda, la revisión final y el tiempo libre con un puente simulado
const { chromium } = require('/opt/node22/lib/node_modules/playwright'), assert = require('assert');
(async () => {
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: 1120, height: 800 } }), errs = []; p.on('pageerror', e => errs.push(e.message));
  await p.clock.install({ time: new Date('2026-12-30T10:00:00') });
  await p.addInitScript(() => {
    window.llamadas = []; window.flotas = []; window.completa = 'no';
    const pr = { cuenta: 0, saldo: 0, hasta: 0, cada: 1, minutos: 60 }, hechas = new Set();
    const sample = async () => ({ text: '' });
    sample.json = async (t, o) => {
      window.ultimo = t; window.imagenes = o?.images?.length || 0;
      if (t.includes('terminó TODA')) return { completa: window.completa, mensaje: 'Tu cuadro compara bien las dos posturas.', falta: window.completa === 'no' ? ['Escribir la conclusión'] : [] };
      if (t.includes('avance')) return { avance: 'si', mensaje: 'Bien.', pregunta: '' };
      if (t.includes('Este es el texto de una p')) return { titulo: 'T', contexto: 'Un caso', instrucciones: '1. Lee el artículo.\n2. Haz un cuadro.', rubrica: '', es_tarea: true };
      return { resumen: 'Compararás dos posturas.', obligatorio: ['Cuadro'], metas: [{ t: 'Leer el artículo', min: 10 }, { t: 'Hacer el cuadro', min: 20 }], pistas: ['Ve por partes'], tips: ['Subraya'] };
    };
    sample.limits = async () => ({ images: { maxCount: 3 } });
    const llama = async (op, d = {}) => {
      llamadas.push({ op, ...d });
      if (op === 'terminada') { if (!hechas.has(d.act)) { hechas.add(d.act); pr.saldo += 60; } }
      if (op === 'libre') { if (!pr.saldo) throw { error: 'Todavía no' }; pr.hasta = Date.now() / 1000 + pr.saldo * 60; pr.saldo = 0; return { hasta: pr.hasta, premio: { ...pr } }; }
      if (op === 'fin_libre') { pr.saldo += Math.max(0, Math.round((pr.hasta - Date.now() / 1000) / 60)); pr.hasta = 0; }
      if (op === 'ext') return { conectada: true };
      if (op === 'extraer') return { texto: 'Mi cuadro comparativo completo con dos posturas.' };
      return { premio: { ...pr } };
    };
    window.MONITO = { rol: 'alumno', ia: true, gasto: 0, tope: 5, ordenes: [], premio: { ...pr }, llama, sample, guarda(k, v) { if (k === 'monito.v1') window.estado = JSON.parse(JSON.stringify(v)); }, flota: e => flotas.push(e) };
  });
  await p.goto('file:///home/user/app/opt/web/index.html');
  const ok = t => console.log('ok   ', t), B = t => p.getByRole('button', { name: t, exact: true }), S = () => p.evaluate(() => estado), foto = n => p.screenshot({ path: `/tmp/ag_${n}.png` });
  const act = (id, tipo, titulo, cierra) => ({ url: `https://g01.prepaenlinea.sep.gob.mx/c1/mod/${tipo}/view.php?id=${id}&forceview=1`, moodle: true, titulo, texto: `Cierre: ${cierra}\nPropósito formativo: comparar dos posturas sobre la ciencia.\n1. Lee el artículo.\n2. Haz un cuadro comparativo.`, rubrica: tipo === 'assign' ? '- Cuadro\n  Consolida 3 puntos' : '', adjuntos: [] });
  await B('Empezar').click(); await B('Entendido').click();
  const A = act(2656, 'assign', 'Actividad 9. Ciencia y sociedad', 'domingo, 3 de enero de 2027, 23:59'), Q = act(2704, 'quiz', 'Cuestionario. Semana 3', 'martes, 12 de enero de 2027, 23:59');
  await p.evaluate(x => MONI.ofrece(x), Q); await p.evaluate(x => MONI.ofrece(x), A);
  let s = await S(); assert.equal(s.agenda.filter(a => a.estado === 'nueva').length, 2); assert.equal(new Date(s.agenda[0].cierra).getDate(), 3); ok('abrir una actividad la anota con su cierre');
  await p.evaluate(() => MONI.acepta()); await p.waitForTimeout(200); await foto('elige');
  const guardar = async () => { const g = p.locator('#dm button.p').last(); for (let i = 0; i < 3 && await p.locator('#dm').evaluate(d => d.open); i++) { await g.click(); await p.waitForTimeout(250); } };
  await guardar(); s = await S();
  assert.equal(s.act, 'g01.prepaenlinea.sep.gob.mx/c1/mod/assign/view.php?id=2656'); assert.equal(s.agenda.find(a => a.id === s.act).estado, 'curso'); ok('empezarla la deja en curso con su dirección');
  const meta = async () => { await p.locator('.metas label').first().click(); await B('Trato hecho').click(); await p.clock.fastForward(12 * 6e4); await B('Ya terminé, te enseño').click().catch(() => {}); await p.check('#est-si'); await p.fill('#avance', 'Anoté dos ideas del artículo'); await B('Mostrar avance').click(); await p.waitForTimeout(150); };
  const seguir = async () => { for (const t of ['Siguiente meta', 'Volver al plan']) if (await B(t).count()) return B(t).click(); console.log(await p.locator('button').allTextContents()); };
  await meta(); await foto('meta'); await seguir(); s = await S(); assert.equal(s.hechas.length, 1); 
  await p.evaluate(x => MONI.ofrece(x), Q); await p.evaluate(() => MONI.acepta()); await p.waitForTimeout(200); await guardar(); s = await S(); assert(s.act.includes('quiz')); assert.equal(s.hechas.length, 0); ok('cambiar de actividad empieza la otra');
  await p.locator('#bAgenda').click(); await p.waitForTimeout(150); await foto('agenda'); assert((await p.textContent('#dm')).includes('1 de 2 metas'));
  await B('Retomar').click(); s = await S(); assert(s.act.includes('assign')); assert.equal(s.hechas.length, 1); ok('retomar devuelve las metas cumplidas');
  // A media meta: se anota otra actividad, se cambia y al volver sigue lo escrito
  const Z = act(2700, 'assign', 'Actividad 10. Mi comunidad', 'domingo, 10 de enero de 2027, 23:59'), viva = 'Hacer el cuadro';
  await p.locator('.metas label').first().click(); await B('Trato hecho').click(); await p.clock.runFor(3 * 6e4); assert.equal((await S()).fase, 'trabajo'); const en = (await S()).meta;
  await p.evaluate(x => MONI.ofrece(x), Z); s = await S(); assert.equal(s.fase, 'trabajo'); assert(s.agenda.some(a => a.id.endsWith('id=2700'))); ok('anota otra actividad con una meta en curso, sin interrumpirla');
  await B('Ya terminé, te enseño').click(); await p.fill('#avance', 'Texto a medias que no debe perderse');
  await p.locator('#bAgenda').click(); await p.waitForTimeout(150); await foto('cambia'); await B('Empezar').click(); await p.waitForTimeout(200); await guardar(); s = await S(); assert(s.act.endsWith('id=2700')); assert.equal(s.fase, 'acuerdo'); assert(!s.bor.avance);
  await p.locator('#bAgenda').click(); await p.waitForTimeout(150); await p.locator('.reg', { hasText: 'Actividad 9' }).getByRole('button', { name: 'Retomar' }).click(); s = await S();
  assert(s.act.endsWith('id=2656')); assert.equal(s.fase, 'entrega'); assert.equal(s.meta, en); assert.equal(s.bor.avance, 'Texto a medias que no debe perderse'); assert.equal(s.hechas.length, 1); await foto('vuelve'); ok('cambiar a media meta y volver conserva la meta y lo escrito');
  await B('Necesito 5 minutos más').click(); await p.clock.runFor(6e4); const q0 = await p.evaluate(() => estado.fin - Date.now()), racha = (await S()).racha;
  await p.locator('#bAgenda').click(); await p.locator('.reg', { hasText: 'Actividad 10' }).getByRole('button', { name: 'Retomar' }).click(); assert((await S()).frase.includes('Dejé en pausa')); await p.clock.fastForward(20 * 6e4);
  await p.locator('#bAgenda').click(); await p.waitForTimeout(150); await foto('cambia'); assert((await p.textContent('#dm')).includes('en pausa: «')); await p.locator('.reg', { hasText: 'Actividad 9' }).getByRole('button', { name: 'Retomar' }).click();
  s = await S(); const q1 = await p.evaluate(() => estado.fin - Date.now()); assert.equal(s.fase, 'trabajo'); assert(Math.abs(q1 - q0) < 5000, q0 + ' ' + q1); assert.equal(s.racha, racha); assert.equal(s.log.length, 1); ok('el tiempo queda en pausa y no rompe la racha');
  await B('Ya terminé, te enseño').click(); await p.check('#est-si'); await p.fill('#avance', 'Anoté dos ideas del artículo'); await B('Mostrar avance').click(); await p.waitForTimeout(150); await seguir();
  await foto('todas'); await B('Revisar y terminar').click();
  await p.setInputFiles('#rdoc', { name: 'cuadro.docx', mimeType: 'application/octet-stream', buffer: Buffer.from('x') }); await p.waitForTimeout(150); await foto('revision');
  await B('Pedir la revisión').click(); await p.waitForTimeout(200); await foto('falta'); assert((await p.evaluate(() => ultimo)).includes('Consolida 3 puntos'));
  s = await S(); assert(s.tarea.metas.includes('Escribir la conclusión')); assert.equal(s.agenda.find(a => a.id === s.act).estado, 'curso'); ok('si falta algo, se vuelve meta y no se cierra');
  await B('Seguir con lo que falta').click(); await meta(); await seguir(); await B('Revisar y terminar').click(); await p.evaluate(() => { completa = 'si'; });
  await p.setInputFiles('#rdoc', { name: 'cuadro.docx', mimeType: 'application/octet-stream', buffer: Buffer.from('x') }); await p.waitForTimeout(150); await B('Pedir la revisión').click(); await p.waitForTimeout(300); await foto('lista');
  s = await S(); assert.equal(s.agenda.find(a => a.id === s.act).estado, 'lista'); assert((await p.textContent('body')).includes('1 hora de tiempo libre')); ok('completa: se cierra y gana 1 hora');
  await p.evaluate(x => MONI.ofrece(x), Q); await p.evaluate(() => MONI.acepta()); await p.waitForTimeout(150); s = await S(); assert(s.act.includes('quiz'));
  await meta(); await seguir(); await p.evaluate(u => MONI.enAula(u), Q.url); await p.waitForTimeout(150); s = await S(); assert.equal(s.agenda.find(a => a.id === s.act).estado, 'lista'); assert((await p.textContent('body')).includes('2 horas')); ok('cuestionario: lo cierra el aula y acumula 2 horas');
  await p.evaluate(u => MONI.enAula(u), Q.url); assert.equal(await p.evaluate(() => llamadas.filter(x => x.op === 'terminada').length), 2); ok('no cuenta dos veces');
  await foto('dos'); await B('Usar mi tiempo libre').click(); await p.waitForTimeout(100); await p.clock.fastForward(30 * 6e4); await foto('libre'); s = await S(); assert.equal(s.fase, 'libre');
  await B('Terminar antes y guardar lo que sobra').click(); await p.waitForTimeout(100); assert.equal(await p.evaluate(() => llamadas.at(-1).op), 'fin_libre'); assert((await p.textContent('body')).includes('1 h 30 min')); ok('terminar antes guarda lo que sobra');
  await B('Usar mi tiempo libre').click(); await p.waitForTimeout(100); await p.clock.fastForward(91 * 6e4); s = await S(); assert.equal(s.fase, 'acuerdo'); ok('al acabarse vuelve al estudio');
  await p.locator('#bAgenda').click(); await p.waitForTimeout(150); await foto('fin');
  assert.deepEqual(errs, []); await b.close();
})().catch(e => { console.log('FALLA', e); process.exit(1); });
