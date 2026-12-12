/* core/tree: el árbol de carpetas como datos. Recibe la lista de archivos; devuelve filas listas para pintar.
   No sabe nada de pantalla: la vista (ui/tree.js) solo recorre las filas. */
(function (C) {
  const { base } = C.core.paths;
  function build(entries) {
    const root = { name:'', path:'', dirs:{}, files:[] }, dirs = { '':root };
    for (const e of entries) {
      const parts = e.p.split('/'); let n = root;
      parts.slice(0, -1).forEach((name, i) => { const path = parts.slice(0, i + 1).join('/'); n = n.dirs[name] || (n.dirs[name] = dirs[path] = { name, path, dirs:{}, files:[] }); });
      n.files.push(e);
    }
    const changedDirs = new Set(); entries.filter(e => e.st).forEach(e => { const parts = e.p.split('/'); for (let i = 1; i < parts.length; i++) changedDirs.add(parts.slice(0, i).join('/')); });
    return { root, dirs, changedDirs, count:n => Object.keys(n.dirs).length + n.files.length };
  }
  const byName = (a, b) => a.name.localeCompare(b.name);
  /* opts: { open:Set, filter:'', changedOnly:false, compact:true }  →  filas { id, kind:'dir'|'file', depth, name, open, changed, entry?, dir? } */
  function rows(tree, entries, o) {
    const out = [], q = (o.filter || '').toLowerCase();
    if (q || o.changedOnly) {   // lista plana de coincidencias
      entries.filter(e => (!o.changedOnly || e.st) && (!q || e.p.toLowerCase().includes(q))).sort((a, b) => base(a.p).localeCompare(base(b.p)))
        .forEach(e => out.push({ id:e.p, kind:'file', depth:0, name:base(e.p), entry:e, flat:true, dir:e.p.slice(0, e.p.length - base(e.p).length - 1) }));
      return out;
    }
    (function walk(n, depth) {
      Object.values(n.dirs).sort(byName).forEach(d => {
        let end = d, title = d.name;
        while (o.compact && !end.files.length && Object.keys(end.dirs).length === 1) { end = Object.values(end.dirs)[0]; title += '/' + end.name; }   // «macos/Sources» en una sola fila
        const open = o.open.has(end.path);
        out.push({ id:end.path, kind:'dir', depth, name:title, open, changed:tree.changedDirs.has(end.path), dir:end });
        if (open) walk(end, depth + 1);
      });
      n.files.slice().sort((a, b) => base(a.p).localeCompare(base(b.p))).forEach(e => out.push({ id:e.p, kind:'file', depth, name:base(e.p), entry:e }));
    })(tree.root, 0);
    return out;
  }
  /* Abre todas las carpetas que contienen `path` (para mostrarlo en el árbol) */
  function ancestors(path) { const parts = path.split('/'), a = []; for (let i = 1; i < parts.length; i++) a.push(parts.slice(0, i).join('/')); return a; }
  C.core.tree = { build, rows, ancestors };
})(window.Carrier);
