/* ui/code: CodeView · DiffView · MarkdownView · ImageView. Reciben líneas ya preparadas (core/syntax, core/diff, core/markdown). */
(function (C) {
  const { esc, attrs, cx } = C.ui;
  const runsHTML = runs => runs.map(r => r.k ? `<i class="${r.k}">${esc(r.t)}</i>` : esc(r.t)).join('');
  const reEsc = q => q.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  /* CodeView: líneas numeradas. lines = [{ runs }]. Props: hit (línea resaltada), sel [a,b], find { q, cur }, wrap.
     El ancho de la columna de números sale de cuántos dígitos tiene la última línea. */
  C.ui.CodeView = ({ lines, hit = 0, sel = [0, 0], find, wrap, lineAct, label }) => {
    const gw = Math.max(34, String(lines.length).length * 9 + 26), re = find && find.q ? new RegExp('(' + reEsc(find.q) + ')', 'ig') : null; let mi = 0;
    return `<div class="${cx('code', wrap && 'wrap')}" id="code" role="region" aria-label="${esc(label || '')}" style="--gw:${gw}px">${lines.map((l, i) => {
      const n = i + 1, inSel = sel[0] && n >= sel[0] && n <= sel[1];
      const t = re ? l.runs.map(r => r.t.split(re).map((seg, k) => k % 2 ? `<mark class="m${mi++ === find.cur ? ' cur' : ''}">${esc(seg)}</mark>` : (r.k ? `<i class="${r.k}">${esc(seg)}</i>` : esc(seg))).join('')).join('') : runsHTML(l.runs);
      return `<div class="${cx('cl', hit === n && 'hit', inSel && 'ls')}"><span class="n"${attrs(lineAct, { n })} title="Click: elegir línea · ⇧-click: rango" aria-label="${n}">${n}</span><span class="t">${t}</span></div>`;
    }).join('')}</div>`;
  };
  C.ui.findCount = (text, q) => q ? (text.match(new RegExp(reEsc(q), 'ig')) || []).length : 0;
  /* DiffView: unificado o lado a lado, con los números de los dos lados y el signo (el estado no depende solo del color) */
  C.ui.DiffView = ({ rows, style = 'unified', label }) => {
    const cell = r => `<div class="dl2 ${{ add:'p', del:'m', ctx:'', hunk:'h' }[r.kind]}">${r.kind === 'hunk' ? `<span class="n"></span><span class="n"></span><span class="t">${esc(r.text)}</span>` : `<span class="n">${r.oldN ?? ''}</span><span class="n">${r.newN ?? ''}</span><span class="sg">${{ add:'+', del:'−', ctx:'' }[r.kind]}</span><span class="t">${runsHTML(C.core.syntax.runs(r.text))}</span>`}</div>`;
    if (style === 'split') {
      const pairs = C.core.diff.split(rows), one = (r, side) => r ? `<div class="dl2 ${r.kind === 'add' ? 'p' : r.kind === 'del' ? 'm' : ''}"><span class="n">${side === 'l' ? r.oldN ?? '' : r.newN ?? ''}</span><span class="sg">${r.kind === 'add' ? '+' : r.kind === 'del' ? '−' : ''}</span><span class="t">${runsHTML(C.core.syntax.runs(r.text))}</span></div>` : '<div class="dl2 e"><span class="n"></span><span class="sg"></span><span class="t"> </span></div>';
      return `<div class="diff split" role="region" aria-label="${esc(label || '')}"><div class="side">${pairs.map(p => p.hunk ? `<div class="dl2 h"><span class="n"></span><span class="t">${esc(p.hunk.text)}</span></div>` : one(p.left, 'l')).join('')}</div><div class="side">${pairs.map(p => p.hunk ? `<div class="dl2 h"><span class="n"></span><span class="t"> </span></div>` : one(p.right, 'r')).join('')}</div></div>`;
    }
    return `<div class="diff" role="region" aria-label="${esc(label || '')}">${rows.map(cell).join('')}</div>`;
  };
  /* MarkdownView: bloques ya parseados. Ancho de lectura limitado (~72 caracteres). */
  C.ui.MarkdownView = ({ blocks }) => {
    const inl = t => esc(t).replace(/`([^`]+)`/g, '<code>$1</code>').replace(/\*\*([^*]+)\*\*/g, '<b>$1</b>');
    return `<article class="mdv">${blocks.map(b => b.type === 'h1' ? `<h1>${inl(b.text)}</h1>` : b.type === 'h2' ? `<h2>${inl(b.text)}</h2>` : b.type === 'p' ? `<p>${inl(b.text)}</p>` : b.type === 'ul' ? `<ul>${b.items.map(i => `<li>${inl(i)}</li>`).join('')}</ul>` : `<pre>${esc(b.text)}</pre>`).join('')}</article>`;
  };
  /* ImageView: la imagen sobre un fondo de cuadros, con sus medidas */
  C.ui.ImageView = ({ bg, w, h, caption }) => `<div class="imgv"><div class="cv"><i style="aspect-ratio:${w}/${h};background:${bg}"></i></div><div class="cap">${esc(caption)}</div></div>`;
})(window.Carrier);
