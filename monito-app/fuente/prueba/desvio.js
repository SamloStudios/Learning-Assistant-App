// Prueba el recordatorio de la meta con la página de escritorio, un puente simulado y el reloj adelantado
const { chromium } = require('/opt/node22/lib/node_modules/playwright'), assert = require('assert');
(async () => {
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: 1120, height: 740 } }), errs = []; p.on('pageerror', e => errs.push(e.message));
  await p.clock.install();
  await p.addInitScript(() => {
    window.vistas = []; window.flotas = []; window.distrae = true;
    const sample = async () => ({ text: '' });
    sample.json = async t => { if (!t.includes('¿Se nota que lo distrae?')) throw { code: 'x' }; vistas.push(t); return { distrae: window.distrae }; };
    sample.limits = async () => ({ images: { maxCount: 3 } });
    window.MONITO = { rol: 'alumno', ia: true, gasto: 0, tope: 5, ordenes: [], llama: async () => ({}), sample, guarda() {}, flota: e => flotas.push(e) };
  });
  await p.goto('file:///home/user/app/opt/web/index.html');
  await p.getByRole('button', { name: 'Empezar', exact: true }).click();
  assert((await p.textContent('#lado')).includes('ve el nombre del sitio'), 'aviso inicial'); await p.getByRole('button', { name: 'Entendido' }).click();
  const sitio = (s, t) => p.evaluate(x => MONI.sitio(x), { sitio: s, titulo: t }), pasa = s => p.clock.runFor(s * 1000);
  const n = () => p.evaluate(() => vistas.length), desvio = () => p.evaluate(() => flotas.at(-1).desvio), ok = t => console.log('ok   ', t);
  await sitio('juegos.ejemplo', 'Juega gratis'); await pasa(90); assert.equal(await n(), 0); ok('sin meta en curso no mira');
  await p.getByRole('button', { name: 'Practicar con un ejemplo' }).click(); await p.locator('#min25').check(); await p.getByRole('button', { name: 'Trato hecho' }).click(); await pasa(20); assert.equal(await n(), 1); assert(await desvio()); ok('sitio abierto desde antes: avisa');
  assert(!(await p.evaluate(() => JSON.stringify(vistas))).includes('http')); await p.screenshot({ path: '/tmp/dv.png' });
  await p.evaluate(() => MONI.vuelve()); await sitio('', ''); assert(!(await desvio())); ok('volver quita el aviso');
  await sitio('juegos.ejemplo', 'Juega gratis'); await pasa(100); assert(!(await desvio())); await pasa(200); assert(await desvio()); assert.equal(await n(), 1); ok('no insiste antes de 4 minutos y no repite la consulta');
  await p.evaluate(() => MONI.sirve()); await pasa(400); assert(!(await desvio())); ok('«Sí me sirve» lo respeta');
  await p.evaluate(() => { window.distrae = false; }); await sitio('es.wikipedia.org', 'Célula'); await pasa(90); assert.equal(await n(), 2); assert(!(await desvio())); ok('investigar no avisa');
  await p.evaluate(() => { window.distrae = true; }); await sitio('otro.ejemplo', 'X'); await pasa(30); await sitio('', ''); await pasa(90); assert.equal(await n(), 2); ok('pasar rápido no cuenta');
  await p.evaluate(() => MONI.pausar()); await sitio('otro.ejemplo', 'X'); await pasa(90); assert.equal(await n(), 2); ok('en pausa no mira');
  assert.deepEqual(errs, []); await b.close();
})().catch(e => { console.log('FALLA', e); process.exit(1); });
