/* app/controls: los controles de arriba (solo del prototipo). Cambian preferencias y atajan estados de «Casos». */
(function (C) {
  const A = () => C.app, $ = s => document.querySelector(s);
  const FL = 'macos/Sources/CarrierCore/Theme/FileLinks.swift';
  function seg(id, fn) { const el = document.getElementById(id); el.addEventListener('click', e => { const b = e.target.closest('button'); if (!b) return; if (id !== 'sC') el.querySelectorAll('button').forEach(x => x.classList.toggle('on', x === b)); fn(b.dataset.v); }); }
  const draw = () => { document.body.classList.toggle('cat', page === 'catalog'); if (page === 'catalog') C.catalog.render(); else A().render(); };
  let page = 'proto';
  seg('sV', v => { page = v; draw(); });
  seg('sS', v => { A().prefs.scheme = v; draw(); });
  seg('sF', v => { A().prefs.nocard = v === 'nocard'; draw(); });
  seg('sN', v => { A().prefs.notes = v === 'on'; C.annotations.st.nid = ''; draw(); });
  seg('sB', v => { A().prefs.sbh = v === 'off'; draw(); });
  seg('sW', v => { A().prefs.fw = v; const s = A().M.s; s.filesOpen = true; s.max = false; s.pane = 'preview'; draw(); });
  seg('sI', v => { A().prefs.iconSet = v; draw(); });
  seg('sL', v => { A().prefs.lineHeight = v; draw(); });
  seg('sD', v => { A().prefs.density = v; draw(); });
  seg('sK', v => { A().prefs.compactFolders = v === 'on'; draw(); });
  $('#rTs').addEventListener('input', e => { A().prefs.textScale = +e.target.value; $('#oTs').textContent = e.target.value + ' %'; draw(); });
  $('#rMono').addEventListener('input', e => { A().prefs.monoSize = +e.target.value; $('#oMono').textContent = e.target.value; draw(); });
  /* Casos: abren un archivo o provocan un estado */
  const CASES = { code:[FL, { find:'public func fileClick' }], diff:[FL, { tab:'diff' }], md:['docs/specs/file-explorer.md', {}], img:['docs/assets/screenshot-chat.png', {}], dmg:['docs/assets/Carrier-0.31.0-arm64.dmg', {}], sh:['scripts/release.sh', {}], secret:['.env.local', {}], dir:['macos/Sources/Carrier/Features', {}],
    large:['logs/build.log', {}], binary:['docs/assets/promo.mov', {}], empty:['docs/assets/notes.md', {}] };
  seg('sC', v => {
    const M = A().M;
    if (v === 'stale' || v === 'manual') { M.reveal(); M.select(FL, { line:M.lineOf(FL, 'case preview') }); A().render(); A().env.fs.touch(FL, v === 'manual' ? 'you' : 'agent'); return; }
    const [p, o] = CASES[v]; M.reveal(); M.select(p, { ...o, line:o.find ? M.lineOf(p, o.find) : 0 }); A().render();
  });
  /* #cards=nocard&scheme=dark&case=diff&fw=70%&view=catalog&iconset=symbols&notes=off&nid=…&show=…  → abre directo en un estado */
  const h = Object.fromEntries(location.hash.slice(1).split('&').filter(Boolean).map(kv => kv.split('=').map(x => { try { return decodeURIComponent(x); } catch (e) { return x; } })));
  const click = (id, v) => { const b = document.querySelector(`#${id} button[data-v="${v}"]`); if (b) b.click(); };
  if (h.scheme) click('sS', h.scheme); if (h.sb) click('sB', h.sb); if (h.cards) click('sF', h.cards); if (h.notes) click('sN', h.notes); if (h.iconset) click('sI', h.iconset); if (h.density) click('sD', h.density); if (h.lh) click('sL', h.lh);
  if (h.ts) { $('#rTs').value = h.ts; $('#rTs').dispatchEvent(new Event('input')); } if (h.mono) { $('#rMono').value = h.mono; $('#rMono').dispatchEvent(new Event('input')); } if (h.compact) click('sK', h.compact);
  if (h.fw) click('sW', h.fw); if (h.case) click('sC', h.case);
  if (h.qo) document.dispatchEvent(new KeyboardEvent('keydown', { key:'p', ctrlKey:true }));
  if (h.hide) { A().M.act('toggletree'); } if (h.more) A().M.act('more'); if (h.max) A().M.act('max'); if (h.changed) A().M.act('changed');
  if (h.ln) { A().M.s.ls = +h.ln; A().M.s.le = +(h.le || h.ln); }
  if (h.find) { A().M.act('ffind'); A().M.s.fq = h.find; }
  if (h.view) click('sV', h.view);
  A().render();
  if (h.show) { const b = document.querySelector(`[data-shownote="${h.show}"]`); if (b) b.click(); }
  if (h.nid) { C.annotations.st.nid = h.nid; A().render(); }
})(window.Carrier);
