// Se ejecuta dentro de una página para leer su texto y sus documentos. No supone cómo está hecha.
(() => {
  const raiz = document.querySelector('main,[role=main],article') || document.body;
  let texto = raiz?.innerText || '';
  if (texto.trim().length < 200 && raiz !== document.body) texto = document.body?.innerText || '';
  const adjuntos = [], vistos = new Set();
  for (const a of document.querySelectorAll('a[href]')) {
    const nombre = (a.innerText || a.title || a.download || '').trim().replace(/\s+/g, ' ').slice(0, 120);
    const pista = decodeURIComponent((() => { try { return a.href } catch { return '' } })().replace(/%(?![0-9a-f]{2})/gi, '%25')) + ' ' + nombre + ' ' + (a.querySelector('img')?.src || '');
    if (!/^https:/.test(a.href) || vistos.has(a.href)) continue;
    if (/\.(pdf|docx|odt)\b/i.test(pista) || /mod\/resource\/view\.php|pluginfile\.php/i.test(a.href)) {
      vistos.add(a.href);
      adjuntos.push({ url: a.href, nombre: nombre || a.href.split('/').pop().split('?')[0] });
    }
  }
  return { titulo: (document.querySelector('h1')?.innerText || document.title || '').trim().slice(0, 160), texto: texto.replace(/\n{3,}/g, '\n\n').trim().slice(0, 60000), adjuntos: adjuntos.slice(0, 12) };
})();
