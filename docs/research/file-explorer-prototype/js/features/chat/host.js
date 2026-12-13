/* features/chat/host: el chat y el sidebar «de mentira» que rodean al panel. Existen para que el prototipo se vea en contexto;
   en la app real ya están hechos. Lo único que importa acá es CÓMO usan las piezas de Files: FileLink en el texto,
   FileChip en el campo de texto y un ButtonGroup con Terminal + Files en el header. */
(function (C) {
  const { Glyph } = C.ui;
  const FL = 'macos/Sources/CarrierCore/Theme/FileLinks.swift', MT = 'macos/Sources/Carrier/Platform/MarkdownTextView.swift', FE = 'macos/Sources/Carrier/Features/Files/FileExplorerView.swift';
  function sidebar() {
    const blk = (id, title, icon, badge, panel, open) => `<div class="blk${open ? ' open' : ''}"><div class="sec" data-act="blk" data-id="${id}"><span class="ic">${Glyph(icon, 18)}</span><span class="grow">${title}</span><span class="badge">${badge}</span></div><div class="panel">${panel}</div></div>`;
    const row = (dot, t, p, sel) => `<div class="row${sel ? ' sel' : ''}"><span class="dot ${dot}"></span><span class="t">${t}</span><span class="p">${p}</span></div>`;
    const sess = `<div class="grp">Hoy</div>${row('d-work', 'Explorador de archivos', 'carrier', 1)}${row('d-need', 'Revisar PR #736', 'carrier')}${row('d-ok', 'Fix flaky selftest', 'engine')}<div class="grp">Ayer</div>${row('d-idle', 'Tokens de espaciado', 'design')}${row('d-idle', 'Migrar copy keys a es', 'carrier')}`;
    return `<div class="side-top"></div><div class="sec"><span class="ic">${Glyph('home', 18)}</span><span class="grow">Home</span></div>
      <div class="stack">${blk('sessions', 'Sessions', 'msgs', 6, sess, true)}${blk('terminal', 'Terminal', 'term', 2, '', false)}${blk('carrier', 'Carrier', 'send', 2, '', false)}</div><div class="foot"><span>${Glyph('gear', 17)}</span></div>`;
  }
  function chat(M, prefs) {
    const s = M.s, link = (p, find, label) => C.ui.FileLink({ path:p, line:find ? M.lineOf(p, find) : 0, label, act:'link', data:find ? { find } : {}, current:s.sel === p, set:prefs.iconSet, scheme:prefs.scheme, title:'Click: ver en el explorador · ⌥-click: Finder' });
    const header = C.ui.PanelHeader({
      leading:C.ui.ButtonGroup({ label:'Navegación', items:[{ icon:'back', name:'Atrás', shortcut:'⌘[', act:'goChat', size:14, weight:1.8 }, { icon:'chev', name:'Adelante', off:true, size:14, weight:1.8 }] }),
      title:s.sessionTitle || 'Explorador de archivos', subtitle:`${M.fs.root().name} · claude · ${M.fs.root().branch}`,
      trailing:C.ui.ButtonGroup({ cls:'pgroup', label:'Paneles', items:[{ icon:'term', name:'Terminal', act:'term' }, { icon:'files', name:'Files', act:'files', on:s.filesOpen, size:18 }] }) });
    const chips = s.compose.map((x, i) => { const [p, r] = x.split('#'); return C.ui.FileChip({ path:p, range:r, removeAct:'unchip', removeData:{ i }, removeName:'Quitar adjunto', set:prefs.iconSet, scheme:prefs.scheme }); }).join('');
    return `<section class="card session">${header}<div class="feed">
      <div class="me">Hoy los links a archivos abren Finder. Quiero un explorador propio para navegarlos sin salir de Carrier.</div>
      <div class="agent">Hoy un click resuelve el path con ${link(FL, 'public func resolvedFile', 'resolvedFile')} y lo manda a Finder; solo <b>⌘-click</b> abre lo que no puede ejecutarse, en ${link(FL, 'public func fileClick', 'fileClick')}.</div>
      <div class="tool"><div class="top"><span class="dot d-ok"></span><b>Edit 2 files</b><span class="sum">FileLinks.swift, MarkdownTextView.swift</span><span class="tm">4.8s</span></div>
        <div class="r">${link(FL, 'case preview')}<span class="sp"></span><span class="pm">+4</span><span class="mm">−2</span></div>
        <div class="r">${link(MT, 'case .preview')}<span class="sp"></span><span class="pm">+2</span><span class="mm">−2</span></div></div>
      <div class="agent">Escribí la propuesta en ${link('docs/specs/file-explorer.md')} y dejé la vista en ${link(FE)} (todavía sin tests).</div>
      <div class="me">¿Y las capturas y el instalador?</div>
      <div class="agent">La captura está en ${link('docs/assets/screenshot-chat.png')} y el logo en ${link('docs/assets/logo.png')}. El instalador ${link('docs/assets/Carrier-0.31.0-arm64.dmg')} y ${link('scripts/release.sh')} no se abren desde acá: se muestran en Finder.</div>
    </div><div class="composer-wrap"><div class="composer gl"><div class="chips">${chips}</div><div class="ph">Escribí un mensaje…  (/ para comandos)</div>
      <div class="bar"><span class="agentbtn"><span class="mk">C</span>Claude · Opus 4.5</span><span class="send${s.compose.length ? ' has' : ''}">${Glyph('up', 16, 2.2)}</span></div></div></div></section>`;
  }
  C.features.chat = { sidebar, chat };
})(window.Carrier);
