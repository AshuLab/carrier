/* features/files/model: el estado de la pantalla Files y lo que se puede hacer (acciones). Sin HTML.
   En la app real es un modelo de Features/Files que pide al engine los cambios y a Platform el sistema de archivos.
   Habla con el mundo solo por `env`: { fs, prefs, toast(text), render() }. */
(function (C) {
  const { base } = C.core.paths, { fileKind } = C.core.filetypes;
  function create(env) {
    const fs = env.fs, entries = fs.entries(), tree = C.core.tree.build(entries);
    const s = {
      filesOpen:true, max:false, pane:'preview', treeHidden:false,
      sel:'macos/Sources/CarrierCore/Theme/FileLinks.swift', line:0, tab:'file', mdSrc:false, diffStyle:'unified', revealSecret:false,
      filter:'', changed:false, open:new Set(['macos', 'macos/Sources', 'macos/Sources/CarrierCore', 'macos/Sources/CarrierCore/Theme', 'docs']),
      hist:[], hi:0, ls:0, le:0, fOpen:false, fq:'', fi:0, stale:'', moreMenu:false, crumbMenu:false, ctx:null, qo:false, qq:'', qi:0, compose:[],
    };
    const M = { s, tree, entries, fs };
    M.entry = p => fs.entry(p);
    M.isDir = p => p === '' || !!tree.dirs[p];
    M.rows = () => C.core.tree.rows(tree, entries, { open:s.open, filter:s.filter, changedOnly:s.changed, compact:env.prefs.compactFolders });
    M.nChanged = entries.filter(e => e.st).length;
    M.read = () => M.isDir(s.sel) ? null : fs.read(s.sel);
    M.canOpenApp = e => !!e && fileKind(e).canOpen;
    M.textual = () => { const e = M.entry(s.sel), r = M.read(); return !!e && !!r && r.state === 'text' && !(fileKind(e).secret && !s.revealSecret); };
    M.text = () => { const r = M.read(); return r && r.text || ''; };
    M.lineOf = (p, find) => find ? (fs.read(p).text || '').split('\n').findIndex(l => l.includes(find)) + 1 : 0;

    function select(p, o = {}) {
      Object.assign(s, { sel:p, line:o.line || 0, tab:o.tab || 'file', mdSrc:false, revealSecret:false, ls:0, le:0, fOpen:false, fq:'', fi:0, stale:'', moreMenu:false, crumbMenu:false, ctx:null });
      if (!o.nohist) { s.hist = s.hist.slice(0, s.hi + 1); const l = s.hist[s.hist.length - 1]; if (!l || l.p !== p || l.line !== s.line || l.tab !== s.tab) { s.hist.push({ p, line:s.line, tab:s.tab }); s.hi = s.hist.length - 1; } }
      C.core.tree.ancestors(p).forEach(a => s.open.add(a));
      if (o.toggle && M.isDir(p) && p !== '') s.open.has(p) ? s.open.delete(p) : s.open.add(p);
      if (o.pane !== false) s.pane = 'preview';
      M.scrollHit = !!s.line; M.scrollSel = true;
    }
    M.select = select;
    M.reveal = () => { s.filesOpen = true; };
    M.openLink = (p, find, alt) => {
      if (alt) return env.toast('⌥-click → Mostrar en Finder (simulado)');
      M.reveal(); select(p, { line:M.lineOf(p, find) }); env.render();
    };
    const range = () => [Math.min(s.ls, s.le), Math.max(s.ls, s.le)];
    M.range = range;
    M.clip = text => { try { navigator.clipboard && navigator.clipboard.writeText(text).catch(() => {}); } catch (_) {} };
    M.findTotal = () => C.ui.findCount(M.text(), s.fq);
    M.diffRows = p => { const d = fs.diff(p); return d ? C.core.diff.rows(d) : null; };

    /* quien cambió el archivo mientras lo mirás */
    fs.onChange((p, by) => { if (p === s.sel && s.filesOpen) { s.stale = by === 'you' ? 'you' : 'agent'; } env.render(); });

    const A = {   // acciones: id → función(data, ev)
      link:(d, ev) => M.openLink(d.p, d.find, ev.altKey),
      pick:d => { select(d.p, { toggle:d.dir === '1' && d.inTree }); env.render(); const t = document.getElementById('tree'); if (t && d.inTree) t.focus({ preventScroll:true }); },
      crumb:d => { select(d.p); env.render(); },
      crumbmore:() => { s.crumbMenu = !s.crumbMenu; env.render(); },
      files:() => { s.max = false; s.filesOpen = !s.filesOpen; env.render(); },
      max:() => { s.max = !s.max; env.render(); },
      toggletree:() => { s.treeHidden = !s.treeHidden; env.render(); },
      backtree:() => { s.pane = 'tree'; env.render(); },
      more:() => { s.moreMenu = !s.moreMenu; env.render(); },
      wrap:() => { env.prefs.wrap = !env.prefs.wrap; env.render(); },
      hback:() => { if (s.hi > 0) { s.hi--; const h = s.hist[s.hi]; select(h.p, { line:h.line, tab:h.tab, nohist:true }); } env.render(); },
      hfwd:() => { if (s.hi < s.hist.length - 1) { s.hi++; const h = s.hist[s.hi]; select(h.p, { line:h.line, tab:h.tab, nohist:true }); } env.render(); },
      copycontent:() => { const diff = s.tab === 'diff' && M.entry(s.sel).st; const text = diff ? fs.diff(s.sel).join('\n') : M.text(); M.clip(text); env.toast(`${diff ? 'Cambios copiados' : 'Contenido copiado'} · ${text.split('\n').length} líneas`); },
      ln:(d, ev) => { const n = +d.n; if (ev.shiftKey && s.ls) s.le = n; else if (s.ls === n && s.le === n) s.ls = s.le = 0; else s.ls = s.le = n; env.render(); },
      lclear:() => { s.ls = s.le = 0; env.render(); },
      lcopy:() => { const [a, b] = range(); M.clip(M.text().split('\n').slice(a - 1, b).join('\n')); env.toast(`${b - a + 1} ${b === a ? 'línea copiada' : 'líneas copiadas'}`); },
      lask:() => { const [a, b] = range(), x = `${s.sel}#${a === b ? a : a + '-' + b}`; if (!s.compose.includes(x)) s.compose.push(x); s.ls = s.le = 0; env.toast('Líneas adjuntadas al mensaje'); },
      ffind:() => { s.fOpen = true; s.tab = 'file'; const k = fileKind(M.entry(s.sel)); if (k.view === 'markdown') s.mdSrc = true; env.render(); const i = document.getElementById('ffq'); if (i) i.focus(); },
      fclose:() => { s.fOpen = false; s.fq = ''; env.render(); },
      fnext:() => M.findStep(1), fprev:() => M.findStep(-1),
      'stale-diff':() => { s.tab = 'diff'; s.stale = ''; env.render(); }, 'stale-x':() => { s.stale = ''; env.render(); },
      tab:d => { s.tab = d.v; env.render(); },
      mdsrc:d => { s.mdSrc = d.v === 'source'; env.render(); },
      diffstyle:d => { s.diffStyle = d.v; env.render(); },
      changed:() => { s.changed = !s.changed; env.render(); },
      copy:() => env.toast('Ruta copiada · ' + s.sel),
      'ctx-copy':() => { const q = s.ctx.p; s.ctx = null; env.toast('Ruta copiada · ' + q); },
      finder:() => { s.ctx = null; env.toast('Mostrar en Finder (simulado)'); }, 'ctx-finder':() => A.finder(),
      openapp:() => { s.ctx = null; env.toast('Abrir con la app del sistema (simulado)'); }, 'ctx-app':() => A.openapp(),
      noopen:() => env.toast('Solo se muestra en Finder: puede ejecutar código'),
      'reveal-secret':() => { s.revealSecret = true; env.render(); },
      attach:() => { const q = s.sel; if (M.entry(q) && !s.compose.includes(q)) s.compose.push(q); env.toast(M.entry(q) ? 'Adjuntado al mensaje' : 'Las carpetas no se adjuntan'); },
      'ctx-attach':() => { const q = s.ctx.p; s.ctx = null; if (M.entry(q) && !s.compose.includes(q)) s.compose.push(q); env.toast(M.entry(q) ? 'Adjuntado al mensaje' : 'Las carpetas no se adjuntan'); },
      'ctx-open':() => { const q = s.ctx.p; s.ctx = null; select(q); env.render(); },
      unchip:d => { s.compose.splice(+d.i, 1); env.render(); },
      qo:() => { s.qo = true; s.qq = ''; s.qi = 0; env.render(); },
      qoclose:(d, ev) => { if (ev.target === ev.currentTarget || ev.target.classList.contains('qo')) { s.qo = false; env.render(); } },
      qopick:d => { s.qo = false; M.reveal(); select(d.p); env.render(); },
    };
    M.findStep = dir => { const t = M.findTotal(); if (!t) return; s.fi = (s.fi + dir + t) % t; env.updateFind(true); };
    M.act = (name, data, ev) => { const f = A[name]; if (!f) return false; f(data || {}, ev || {}); return true; };
    M.closeMenus = keepCtx => { const had = s.ctx || s.moreMenu || s.crumbMenu; if (!keepCtx) s.ctx = null; s.moreMenu = false; s.crumbMenu = false; return !!had; };
    M.history = () => s.hist.slice();
    select(s.sel, { line:M.lineOf(s.sel, 'public func fileClick') }); s.hist = [{ p:s.sel, line:s.line, tab:'file' }]; s.hi = 0; M.scrollHit = true; M.scrollSel = true;
    return M;
  }
  C.features.files = { create };
})(window.Carrier);
