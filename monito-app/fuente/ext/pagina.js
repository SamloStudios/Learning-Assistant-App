// En el portal avisa qué enlace se tocó, para distinguirlo de una dirección escrita a mano.
const toca = e => {
  const a = e.composedPath?.().find(n => n.tagName === 'A' && n.href) || e.target.closest?.('a[href]');
  if (a && e.isTrusted) chrome.runtime.sendMessage({ tipo: 'clic', url: a.href }).catch(() => {});
};
addEventListener('click', toca, true);
addEventListener('auxclick', toca, true);
