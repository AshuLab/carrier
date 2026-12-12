/* app/main: el «host» del prototipo. Junta las capas (fs → modelo → vistas), guarda las preferencias del usuario
   (las mismas que tiene Settings › Appearance en la app) y reparte los eventos. Todo lo de Files pasa por M.act(). */
(function (C) {
  const win = document.getElementById('win'), $ = (s, r = document) => r.querySelector(s);
  /* Preferencias: cada una existe (o se propone) en Settings › Appearance */
  const prefs = { scheme:'light', nocard:false, sbh:false, fw:'52%', notes:true,
    iconSet:'material',              // appearance.fileIconSet  (ya existe)
    textScale:100,                   // tamaño de texto 90–130 % (ya existe)
    monoSize:12, lineHeight:'normal', wrap:true,   // MonospaceSettings (ya existen)
    density:'compact',               // Density: compact | comfortable (ya existe)
    compactFolders:true,             // propuesta: unir carpetas de un solo hijo («macos/Sources»)
    crumbMax:4 };
  const toastState = { text:'', t:0 };
  const env = { fs:C.platform.fs, prefs, updateFind:scroll => updateFind(scroll), toast:text => { toastState.text = text; render(); clearTimeout(toastState.t); toastState.t = setTimeout(() => { toastState.text = ''; render(); }, 1700); }, render:o => render(o) };
  const M = C.features.files.create(env), V = C.features.files.views(M, prefs);
  C.app = { M, prefs, win, render:() => render(), env };

  const LH = { tight:1.2, normal:1.45, loose:1.7 };
  function applyPrefs() {
    win.className = `window ${prefs.scheme}${prefs.sbh ? ' sbh' : ''}${prefs.nocard ? ' nocard' : ''}`;
    win.style.setProperty('--ts', prefs.textScale / 100); win.style.setProperty('--mono-size', prefs.monoSize); win.style.setProperty('--mono-lh', LH[prefs.lineHeight]);
    win.style.setProperty('--row-pad', prefs.density === 'compact' ? '4px' : '7px');
    document.body.classList.toggle('dark-page', prefs.scheme === 'dark');
  }
  const scrollers = () => [['tree', $('#tree')], ['pbody', $('#pbody')], ['feed', $('.feed')]];
  function scrollWithin(el, box, how) {
    if (!el || !box) return; const er = el.getBoundingClientRect(), br = box.getBoundingClientRect();
    if (how === 'center') box.scrollTop += (er.top - br.top) - (br.height - er.height) / 2; else if (er.top < br.top) box.scrollTop -= br.top - er.top + 6; else if (er.bottom > br.bottom) box.scrollTop += er.bottom - br.bottom + 6;
  }
  let measuring = false;
  function render(o = {}) {
    const keep = scrollers().map(([id, el]) => [id, el ? el.scrollTop : 0]), s = M.s, treeFocus = document.activeElement && document.activeElement.id === 'tree';
    applyPrefs();
    const panel = s.filesOpen ? V.panel() : '', two = s.filesOpen;
    const main = two && s.max ? `<div class="main" style="grid-template-columns:minmax(0,1fr)">${panel}</div>`
      : `<div class="main" style="grid-template-columns:${two ? `minmax(0,1fr) ${prefs.fw}` : 'minmax(0,1fr)'}">${C.features.chat.chat(M, prefs)}${two ? panel + `<div class="rz" data-rz style="right:calc(${prefs.fw} - 2px)" title="Arrastrar para cambiar el ancho"></div>` : ''}</div>`;
    win.innerHTML = `<div class="lights"><i></i><i></i><i></i></div><aside class="sidebar">${C.features.chat.sidebar()}</aside>${main}${s.qo ? V.quickOpen() : ''}${s.ctx ? V.contextMenu() : ''}${toastState.text ? C.ui.Toast({ text:toastState.text }) : ''}`;
    const now = Object.fromEntries(scrollers()); keep.forEach(([id, top]) => { if (now[id]) now[id].scrollTop = top; });
    if (treeFocus) { const t = $('#tree'); if (t) t.focus({ preventScroll:true }); }
    if (o.keepFocus) { const f = document.getElementById(o.keepFocus); if (f) f.focus(); }
    if (s.qo) { const i = $('#qoin'); i.focus(); i.setSelectionRange(i.value.length, i.value.length); }
    const hit = $('.cl.hit'); if (hit && M.scrollHit) { scrollWithin(hit, $('#pbody'), 'center'); M.scrollHit = false; }
    const sel = $('.tbody .tr.sel'); if (sel && M.scrollSel) { scrollWithin(sel, sel.closest('.tbody'), 'nearest'); M.scrollSel = false; }
    const mk = $('mark.m.cur'); if (mk && M.scrollMark) { scrollWithin(mk, $('#pbody'), 'center'); M.scrollMark = false; }
    /* cuántos tramos de la miga caben: se mide una vez y se vuelve a pintar solo si cambió */
    const cr = $('.phead'); if (cr && !measuring) { const w = cr.getBoundingClientRect().width, want = w >= 620 ? 6 : w >= 520 ? 5 : w >= 420 ? 4 : w >= 340 ? 3 : 2; if (want !== prefs.crumbMax) { prefs.crumbMax = want; measuring = true; render(o); measuring = false; return; } }
    C.annotations && C.annotations.render();
  }

  /* la búsqueda dentro del archivo repinta solo el contenido: el campo conserva el foco y el cursor */
  function updateFind(scroll) {
    const pb = $('#pbody'); if (!pb) return; pb.innerHTML = V.body();
    const t = M.findTotal(), c = $('#fcnt'); if (c) c.textContent = M.s.fq ? (t ? `${M.s.fi + 1} de ${t}` : 'Sin resultados') : '';
    if (scroll) scrollWithin($('mark.m.cur'), pb, 'center');
  }
  /* ---- eventos ---- */
  document.addEventListener('click', ev => {
    if (C.annotations && C.annotations.click(ev)) return;
    const t = ev.target.closest('[data-act]'), act = t && t.dataset.act, s = M.s;
    const was = { more:s.moreMenu, crumbmore:s.crumbMenu }[act];          // el botón de un menú abierto lo cierra
    const had = M.closeMenus(act && act.startsWith('ctx'));
    if (!act) { if (had) render(); return; }
    if (was) return render();
    const data = { ...t.dataset }; delete data.act; data.inTree = !!t.closest('.tbody');
    if (act === 'goChat' || act === 'blk') return;
    if (act === 'term') return env.toast('Terminal: ya existe hoy, no es parte de este prototipo');
    M.act(act, data, ev);
  });
  document.addEventListener('mousedown', ev => {
    const h = ev.target.closest('[data-rz]'); if (!h) return; ev.preventDefault();
    const m = h.parentElement, r = m.getBoundingClientRect(); h.classList.add('drag');
    const mv = e => { const w = Math.max(340, Math.min(r.width - 340, r.right - e.clientX - 4)); prefs.fw = w + 'px'; m.style.gridTemplateColumns = `minmax(0,1fr) ${prefs.fw}`; h.style.right = `calc(${prefs.fw} - 2px)`; };
    const up = () => { document.removeEventListener('mousemove', mv); document.removeEventListener('mouseup', up); render(); };
    document.addEventListener('mousemove', mv); document.addEventListener('mouseup', up);
  });
  document.addEventListener('contextmenu', ev => {
    const t = ev.target.closest('.tr[data-p], .fl[data-p], .flink'); if (!t) return;
    ev.preventDefault(); const r = win.getBoundingClientRect(); M.s.ctx = { p:t.dataset.p, x:Math.min(ev.clientX - r.left, r.width - 250), y:Math.min(ev.clientY - r.top, r.height - 190) }; render();
  });
  document.addEventListener('input', ev => {
    const s = M.s, id = ev.target.id;
    if (id === 'ffq') { s.fq = ev.target.value; s.fi = 0; env.updateFind(true); }
    if (id === 'flt') { s.filter = ev.target.value; const pos = ev.target.selectionStart; render({ keepFocus:'flt' }); const f = document.getElementById('flt'); if (f) f.setSelectionRange(pos, pos); }
    if (id === 'qoin') { s.qq = ev.target.value; s.qi = 0; V.quickOpen(); document.getElementById('qolist').innerHTML = M.paletteHTML(); }
  });
  document.addEventListener('keydown', ev => {
    const s = M.s, meta = ev.metaKey || ev.ctrlKey, id = ev.target.id;
    if (C.annotations && C.annotations.key(ev)) return;
    if (meta && ev.key.toLowerCase() === 'p') { ev.preventDefault(); s.qo = true; s.qq = ''; s.qi = 0; return render(); }
    if (id === 'ffq') { if (ev.key === 'Enter') { ev.preventDefault(); M.findStep(ev.shiftKey ? -1 : 1); } if (ev.key === 'Escape') { s.fOpen = false; s.fq = ''; render(); } return; }
    if (meta && ev.key.toLowerCase() === 'f' && M.textual() && s.filesOpen) { ev.preventDefault(); return M.act('ffind'); }
    if (meta && ev.key === '\\') { ev.preventDefault(); s.treeHidden = !s.treeHidden; return render(); }
    if (s.qo) {
      if (ev.key === 'Escape') { s.qo = false; return render(); }
      if (ev.key === 'ArrowDown' || ev.key === 'ArrowUp') { ev.preventDefault(); s.qi = Math.max(0, Math.min(M.qlist.length - 1, s.qi + (ev.key === 'ArrowDown' ? 1 : -1))); document.getElementById('qolist').innerHTML = M.paletteHTML(); }
      if (ev.key === 'Enter' && M.qlist[s.qi]) { const p = M.qlist[s.qi].p; s.qo = false; M.reveal(); M.select(p); render(); }
      return;
    }
    if (ev.key === 'Escape' && M.closeMenus()) return render();
    if (id === 'tree') {
      const rows = M.rows(), idx = rows.findIndex(r => r.id === s.sel), cur = rows[idx], go = r => { M.select(r.id, { pane:false, nohist:true }); render(); };
      if (ev.key === 'ArrowDown') { ev.preventDefault(); if (rows[idx + 1]) go(rows[idx + 1]); else if (idx < 0 && rows[0]) go(rows[0]); }
      else if (ev.key === 'ArrowUp') { ev.preventDefault(); if (rows[idx - 1]) go(rows[idx - 1]); }
      else if (ev.key === 'ArrowRight' && cur && cur.kind === 'dir') { ev.preventDefault(); if (!cur.open) { s.open.add(cur.id); render(); } else if (rows[idx + 1]) go(rows[idx + 1]); }
      else if (ev.key === 'ArrowLeft' && cur) { ev.preventDefault(); if (cur.kind === 'dir' && cur.open) { s.open.delete(cur.id); render(); } else { const parent = cur.id.split('/').slice(0, -1).join('/'); if (parent) { M.select(parent, { pane:false, nohist:true }); render(); } } }
      else if (ev.key === 'Enter') { s.pane = 'preview'; render(); }
    }
  });
  C.render = render;
})(window.Carrier);
