/* features/files/views: arma la pantalla Files con piezas de ui/. Son funciones del modelo: leen su estado y devuelven HTML.
   Acá vive lo que es propio de «Files» (qué va en el header, qué muestra cada tipo de archivo, qué dice cada estado).
   Nada de acá debería hacer falta en otra pantalla; todo lo general ya salió a ui/ y core/. */
(function (C) {
  const { esc, Glyph } = C.ui, { base, fmtSize, segments, collapse } = C.core.paths, { fileKind } = C.core.filetypes;
  const who = e => e.by === 'you' ? 'vos' : 'Claude';
  const metaChange = e => e.st === 'M' ? `Editado por ${who(e)} · ${e.mod}` : e.st === 'A' ? `Nuevo · creado por ${who(e)}` : `Sin añadir a git · escrito por ${who(e)}`;
  const STATUS = { M:'Modificado', A:'Nuevo', U:'Sin añadir' };

  function views(M, prefs) {
    const s = M.s, icon = (path, size) => C.ui.FileIcon({ path, set:prefs.iconSet, scheme:prefs.scheme, size });
    const root = M.fs.root();

    /* ---- header del panel ---- */
    const header = () => C.ui.PanelHeader({ cls:'files-hdr', leading:`<span style="color:var(--text2);display:grid">${Glyph('files', 18)}</span>`, title:'Files', subtitle:`${root.name} · ${M.nChanged} cambios en esta sesión`,
      trailing:C.ui.IconButton({ icon:'search', name:'Abrir archivo…', shortcut:'⌘P', act:'qo' }) + C.ui.IconButton({ icon:s.max ? 'min' : 'max', name:s.max ? 'Volver al chat' : 'Ampliar el panel', act:'max' }) + C.ui.IconButton({ icon:'x', name:'Cerrar', act:'files' }) });

    /* ---- árbol ---- */
    const treeRow = r => {
      if (r.kind === 'dir') return { id:r.id, depth:r.depth, expandable:true, open:r.open, selected:s.sel === r.id, iconHtml:icon(r.id + '/', 16),
        nameHtml:`<span class="nm"><span class="stem">${esc(r.name)}</span></span>`, trailingHtml:r.changed ? '<span class="gdot" title="Hay cambios adentro"></span>' : '' };
      const e = r.entry;
      return { id:r.id, depth:r.depth, selected:s.sel === r.id, iconHtml:icon(e.p, 16), title:e.p,
        nameHtml:C.ui.FileName({ name:r.name }) + (r.flat ? `<span class="dp">${esc(r.dir)}</span>` : ''),
        trailingHtml:e.st ? `<span class="st ${e.st}" title="${STATUS[e.st]} por ${who(e)}">${e.st}</span>` : '' };
    };
    const treePane = () => `<div class="thead"><div class="tools">${C.ui.SearchField({ id:'flt', value:s.filter, placeholder:'Filtrar archivos…', shortcut:'⌘P' })}${C.ui.ToggleChip({ icon:'git', count:M.nChanged, on:s.changed, act:'changed', name:'Solo lo que cambió en esta sesión' })}</div></div>`
      + C.ui.Tree({ rows:M.rows().map(treeRow), label:'Archivos de la sesión', act:'pick', empty:s.changed ? 'Nada cambiado todavía' : 'Sin resultados' });

    /* ---- carpeta como lista ---- */
    const dirBody = p => {
      const n = M.tree.dirs[p]; if (!n) return '';
      const rows = [...Object.values(n.dirs).sort((a, b) => a.name.localeCompare(b.name)).map(d => ({ id:d.path, expandable:true, iconHtml:icon(d.path + '/', 18), nameHtml:`<span class="nm"><span class="stem">${esc(d.name)}</span></span>`, c1:`${M.tree.count(d)} elementos`, c2:M.tree.changedDirs.has(d.path) ? C.ui.StatusChip({ text:'cambios', tone:'warn' }) : '' })),
        ...n.files.slice().sort((a, b) => a.p.localeCompare(b.p)).map(e => ({ id:e.p, iconHtml:icon(e.p, 18), nameHtml:C.ui.FileName({ name:base(e.p) }), c1:fmtSize(e.size), c2:e.st ? C.ui.StatusChip({ text:STATUS[e.st].toLowerCase(), tone:e.st === 'M' ? 'warn' : 'ok' }) : e.mod }))];
      return C.ui.FileList({ rows, headers:['Nombre', 'Tamaño', 'Modificado'], act:'pick', empty:'Carpeta vacía' });
    };

    /* ---- qué se muestra por cada estado de lectura ---- */
    const blocked = (e, r) => {
      const k = fileKind(e), finder = { label:'Mostrar en Finder', icon:'folder', act:'finder', primary:true }, open = { label:'Abrir con la app del sistema', icon:'ext', act:'openapp' };
      const big = icon(e.p, 32);
      if (r.state === 'large') return C.ui.EmptyState({ iconHtml:big, title:'Demasiado grande para verlo acá', line:`${base(e.p)} pesa ${fmtSize(e.size)} y el límite es ${fmtSize(C.core.filetypes.SIZE_LIMIT)}. Se puede abrir con la app del sistema.`, actions:[open, { ...finder, primary:false }] });
      if (r.state === 'runs') return C.ui.EmptyState({ iconHtml:big, title:'Sin vista previa', line:'Un instalador puede ejecutar código: se muestra en Finder, nunca se abre desde acá.', actions:[finder] });
      return C.ui.EmptyState({ iconHtml:big, title:'Sin vista previa', line:`${k.label}: no es texto. Se abre con la app que tenga tu Mac.`, actions:[open, { ...finder, primary:false }] });
    };
    const textBody = e => {
      const k = fileKind(e), text = M.text();
      if (k.secret && !s.revealSecret) return C.ui.EmptyState({ iconHtml:Glyph('lock', 30, 1.4), tint:'var(--bad)', title:'Puede contener secretos', line:`${base(e.p)} está en .gitignore y suele guardar llaves o tokens. No lo mostramos salvo que lo pidas.`, actions:[{ label:'Mostrar igual', icon:'eye', act:'reveal-secret' }, { label:'Mostrar en Finder', icon:'folder', act:'finder' }] });
      if (s.tab === 'diff' && e.st) return C.ui.DiffView({ rows:M.diffRows(e.p), style:s.diffStyle, label:'Cambios de ' + base(e.p) });
      if (k.view === 'markdown' && !s.mdSrc && !s.fOpen) return C.ui.MarkdownView({ blocks:C.core.markdown.blocks(text) });
      return C.ui.CodeView({ lines:text.split('\n').map(l => ({ runs:C.core.syntax.runs(l) })), hit:s.line, sel:M.range(), find:s.fOpen && s.fq ? { q:s.fq, cur:s.fi } : null, wrap:prefs.wrap, lineAct:'ln', label:base(e.p) });
    };
    const body = (e, isDir) => {
      if (isDir) return dirBody(s.sel);
      const r = M.read();
      if (r.state === 'missing') return C.ui.EmptyState({ iconHtml:Glyph('fileOff' in window.GLYPHS ? 'fileOff' : 'file', 30, 1.4), title:'Este archivo ya no existe', line:'Se borró o se movió mientras lo mirabas.', actions:[] });
      if (r.state === 'empty') return C.ui.EmptyState({ iconHtml:icon(e.p, 32), title:'Archivo vacío', line:`${base(e.p)} no tiene contenido.`, actions:[] });
      if (r.state === 'image') return C.ui.ImageView({ bg:r.image.bg, w:r.image.w, h:r.image.h, caption:`${r.image.w} × ${r.image.h} px · ${fmtSize(e.size)}` });
      if (r.state === 'text') return textBody(e);
      return blocked(e, r);
    };

    /* ---- barra de la vista previa + contenido ---- */
    const previewPane = ({ withBack, withTree }) => {
      const p = s.sel, e = M.entry(p), isDir = M.isDir(p);
      if (!isDir && !e) return C.ui.EmptyState({ iconHtml:Glyph('files', 30, 1.4), title:'Elegí un archivo', line:'' });
      const k = !isDir && fileKind(e), tx = !isDir && M.textual();
      const nav = (withBack ? C.ui.IconButton({ icon:'side', name:'Árbol', act:'backtree', cls:'only-narrow' }) : '') + (withTree ? C.ui.IconButton({ icon:'side', name:(s.treeHidden ? 'Mostrar' : 'Ocultar') + ' el árbol', shortcut:'⌘\\', act:'toggletree', cls:'only-wide', on:s.treeHidden || undefined }) : '')
        + C.ui.IconButton({ icon:'back', name:'Atrás', act:'hback', dim:!(s.hi > 0), size:15 }) + C.ui.IconButton({ icon:'chev', name:'Adelante', act:'hfwd', dim:!(s.hi < s.hist.length - 1), size:15 });
      const segs = segments(p, root.name).map((sg, i, a) => ({ ...sg, iconHtml:sg.root ? icon(root.name + '/', 14) : (i === a.length - 1 && !isDir ? icon(p, 14) : '') }));
      const maxVisible = prefs.crumbMax || 4;
      const crumbs = C.ui.Breadcrumb({ segments:segs, maxVisible, act:'crumb', moreAct:'crumbmore', label:'Ruta' });
      const acts = (tx ? C.ui.IconButton({ icon:'copy', name:'Copiar el contenido' + (s.tab === 'diff' ? ' (cambios)' : ''), act:'copycontent' }) + C.ui.IconButton({ icon:'search', name:'Buscar en el archivo', shortcut:'⌘F', act:'ffind' }) : '')
        + (isDir ? '' : C.ui.IconButton({ icon:'clip', name:'Adjuntar al mensaje', act:'attach' })) + C.ui.IconButton({ icon:'dots', name:'Más', act:'more' });
      let menu = '';
      if (s.moreMenu) menu = C.ui.Menu({ cls:'rmm', label:'Más acciones', items:[
        { label:'Copiar ruta', act:'copy' }, { label:'Mostrar en Finder', act:'finder' },
        ...(isDir ? [] : [{ label:'Abrir con la app del sistema', act:M.canOpenApp(e) ? 'openapp' : 'noopen', disabled:!M.canOpenApp(e) }]), { sep:true },
        ...(tx ? [{ label:'Ajustar líneas', check:prefs.wrap, act:'wrap' }] : []), ...(withTree ? [{ label:'Mostrar el árbol', check:!s.treeHidden, kbd:'⌘\\', act:'toggletree' }] : []) ] });
      else if (s.crumbMenu) menu = C.ui.Menu({ style:'left:90px;top:44px;width:260px', label:'Carpetas', items:collapse(segs, maxVisible).hidden.map(h => ({ label:h.title, sub:h.id, act:'crumb', data:{ p:h.id } })) });
      /* pestañas */
      let tabs = '';
      if (e && e.st && k.view !== 'image') {
        const rows = M.diffRows(p), [a, d] = C.core.diff.stat(rows);
        const seg = s.tab === 'diff' ? C.ui.Segmented({ options:[{ id:'unified', title:'Unificado' }, { id:'split', title:'Lado a lado' }], selection:s.diffStyle, act:'diffstyle', label:'Estilo del diff' }) + ' ' : '';
        tabs = C.ui.UnderlineTabs({ items:[{ id:'file', html:'Archivo' }, { id:'diff', html:`Cambios <span class="pm">+${a}</span>${d ? `<span class="mm">−${d}</span>` : ''}` }], selection:s.tab, act:'tab', label:'Vista', meta:`${seg}<i class="au ${e.by === 'you' ? 'you' : 'ai'}"></i>${esc(metaChange(e))}` });
      } else if (e && k.view === 'markdown') tabs = C.ui.UnderlineTabs({ items:[{ id:'view', html:'Vista' }, { id:'source', html:'Fuente' }], selection:(s.mdSrc || s.fOpen) ? 'source' : 'view', act:'mdsrc', label:'Vista', meta:esc(`${k.label} · ${fmtSize(e.size)} · ${e.mod}`) });
      else if (e) tabs = C.ui.UnderlineTabs({ items:[], selection:'', act:'tab', meta:esc(`${k.label} · ${fmtSize(e.size)} · ${e.mod}`) });
      const stale = s.stale && e && e.p === p ? C.ui.Banner({ tone:s.stale === 'you' ? 'you' : 'agent', html:s.stale === 'you' ? '<b>Este archivo cambió fuera de Carrier</b> (edición manual) hace unos segundos' : '<b>Claude editó este archivo</b> hace unos segundos', actions:[{ label:'Ver cambios', act:'stale-diff' }, { label:'Descartar', act:'stale-x' }] }) : '';
      const fbar = s.fOpen && tx && s.tab === 'file' ? `<div class="fbar">${Glyph('search', 14)}<input id="ffq" placeholder="Buscar en ${esc(base(p))}" value="${esc(s.fq)}" autocomplete="off" aria-label="Buscar en el archivo"><span class="cnt" id="fcnt">${s.fq ? (M.findTotal() ? `${s.fi + 1} de ${M.findTotal()}` : 'Sin resultados') : ''}</span>${C.ui.IconButton({ icon:'up', name:'Anterior', shortcut:'⇧↵', act:'fprev', size:15 })}${C.ui.IconButton({ icon:'down', name:'Siguiente', shortcut:'↵', act:'fnext', size:15 })}${C.ui.IconButton({ icon:'x', name:'Cerrar', shortcut:'esc', act:'fclose', size:15 })}</div>` : '';
      const [a1, b1] = M.range(), cnt = b1 - a1 + 1;
      const lbar = s.ls && tx && s.tab === 'file' && !(k.view === 'markdown' && !s.mdSrc && !s.fOpen) ? C.ui.FloatingBar({ label:cnt === 1 ? 'Línea ' + a1 : `${cnt} líneas · ${a1}–${b1}`, actions:[{ label:'Copiar', icon:'copy', act:'lcopy', small:true }, { label:'Adjuntar al mensaje', icon:'clip', act:'lask', primary:true, small:true }], closeAct:'lclear', closeName:'Quitar selección' }) : '';
      return `<div class="phead">${nav}${crumbs}<div class="acts">${acts}</div>${menu}</div>${tabs}${stale}${fbar}<div class="pbody" id="pbody">${body(e, isDir)}</div>${lbar}`;
    };

    /* ---- superposiciones ---- */
    const quickOpen = () => {
      const list = C.core.search.rank(M.entries, s.qq).slice(0, 9); M.qlist = list; s.qi = Math.min(s.qi, Math.max(list.length - 1, 0));
      const items = list.map(e => ({ iconHtml:icon(e.p, 16), label:base(e.p), badgeHtml:e.st ? `<span class="st ${e.st}">${e.st}</span>` : '', detail:e.p, act:'qopick', data:{ p:e.p } }));
      return C.ui.Palette({ query:s.qq, placeholder:'Abrir archivo por nombre…', items, selected:s.qi, empty:'Sin resultados', hints:['↑↓ elegir', '↵ abrir', 'esc cerrar'], closeAct:'qoclose' });
    };
    M.paletteHTML = () => { const list = M.qlist; return C.ui.paletteItems(list.map(e => ({ iconHtml:icon(e.p, 16), label:base(e.p), badgeHtml:e.st ? `<span class="st ${e.st}">${e.st}</span>` : '', detail:e.p, act:'qopick', data:{ p:e.p } })), s.qi, 'Sin resultados'); };
    const contextMenu = () => { const e = M.entry(s.ctx.p); return C.ui.ContextMenu({ x:s.ctx.x, y:s.ctx.y, items:[
      { label:'Ver en el explorador', act:'ctx-open' }, { label:'Abrir con la app del sistema', kbd:'⌘↵', act:'ctx-app', disabled:!M.canOpenApp(e) }, { sep:true },
      { label:'Mostrar en Finder', kbd:'⌥↵', act:'ctx-finder' }, { label:'Copiar ruta', act:'ctx-copy' }, { label:'Adjuntar al mensaje', act:'ctx-attach' } ] }); };

    /* ---- la card completa ---- */
    const panel = () => `<section class="card fcard" aria-label="Archivos">${header()}<div class="fx two ${s.pane === 'tree' ? 'show-tree' : 'show-preview'}${s.treeHidden ? ' notree' : ''}"><div class="pane ptree">${treePane()}</div><div class="pane pprev">${previewPane({ withBack:true, withTree:true })}</div></div></section>`;
    return { panel, quickOpen, contextMenu, treePane, previewPane, header, body:() => body(M.entry(s.sel), M.isDir(s.sel)) };
  }
  C.features.files.views = views;
})(window.Carrier);
