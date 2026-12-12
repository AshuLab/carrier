/* core/filetypes: qué es un archivo y qué se puede hacer con él. Mismo criterio que fileClick() de la app:
   lo que puede ejecutarse nunca se abre, solo se muestra en Finder. */
(function (C) {
  const LABEL = { swift:'Código Swift', ts:'Código TypeScript', tsx:'Código TypeScript', js:'Código JavaScript', json:'JSON', yaml:'YAML', yml:'YAML', md:'Markdown', txt:'Texto', log:'Registro', png:'Imagen PNG', jpg:'Imagen JPEG', sh:'Script de shell', dmg:'Imagen de disco', mov:'Video', env:'Variables de entorno', lock:'Archivo de bloqueo' };
  const IMAGE = new Set(['png','jpg','jpeg','gif','webp','svg']);
  const BINARY = new Set(['dmg','mov','mp4','zip','pdf','sketch','psd']);
  const RUNS = new Set(['sh','command','app','pkg','dmg']);
  const SIZE_LIMIT = 25 * 1024 * 1024;            // el mismo límite que los adjuntos (attachmentSizeLimit)
  const extOf = p => { const n = p.split('/').pop(), i = n.lastIndexOf('.'); return i > 0 ? n.slice(i + 1).toLowerCase() : ''; };
  const isSecret = p => /(^|\/)\.env(\.|$)|\.(pem|key)$|id_rsa/.test(p.toLowerCase());
  /* → { label, view:'text'|'markdown'|'image'|'blocked', why?, canOpen } */
  function fileKind(entry) {
    const p = entry.p, ext = extOf(p), label = isSecret(p) ? LABEL.env : LABEL[ext] || (ext ? ext.toUpperCase() : 'Archivo');
    const runs = entry.exec || RUNS.has(ext);
    let view = 'text', why = '';
    if (IMAGE.has(ext) && entry.image) view = 'image';
    else if (runs && ext !== 'sh') { view = 'blocked'; why = 'runs'; }
    else if (BINARY.has(ext)) { view = 'blocked'; why = 'binary'; }
    else if (entry.size > SIZE_LIMIT) { view = 'blocked'; why = 'large'; }
    else if (ext === 'md') view = 'markdown';
    if (runs && ext === 'sh') why = 'runs-viewable';
    return { label, view, why, secret:isSecret(p), canOpen:!runs };
  }
  C.core.filetypes = { fileKind, extOf, isSecret, SIZE_LIMIT };
})(window.Carrier);
