/* core/paths: texto de rutas, tamaños y nombres. Sin vista. */
(function (C) {
  const base = p => p.split('/').filter(Boolean).pop() || '';
  /* «FileLinks.swift» → { stem:'FileLinks', ext:'.swift' }: la vista corta el stem y deja la extensión siempre visible */
  function splitName(name) { const i = name.lastIndexOf('.'); return i > 0 ? { stem:name.slice(0, i), ext:name.slice(i) } : { stem:name, ext:'' }; }
  const fmtSize = b => b < 1024 ? b + ' B' : b < 1048576 ? (b / 1024).toFixed(b < 10240 ? 1 : 0) + ' KB' : (b / 1048576).toFixed(b < 10485760 ? 1 : 0) + ' MB';
  /* Segmentos de una ruta para la miga: [{ id:'a/b', title:'b' }]. `root` es el título del primer segmento (la carpeta de la sesión). */
  function segments(path, rootTitle) {
    const parts = path.split('/').filter(Boolean);
    return [{ id:'', title:rootTitle, root:true }, ...parts.map((t, i) => ({ id:parts.slice(0, i + 1).join('/'), title:t }))];
  }
  /* Qué segmentos se ven cuando no caben todos: el primero, un «…» con lo escondido y los últimos `tail`. */
  function collapse(segs, maxVisible) {
    if (segs.length <= maxVisible) return { head:segs, hidden:[], tail:[] };
    const tail = Math.max(1, maxVisible - 2);
    return { head:[segs[0]], hidden:segs.slice(1, segs.length - tail), tail:segs.slice(segs.length - tail) };
  }
  C.core.paths = { base, splitName, fmtSize, segments, collapse };
})(window.Carrier);
