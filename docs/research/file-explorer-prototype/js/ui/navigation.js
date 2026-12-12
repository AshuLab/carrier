/* ui/navigation: UnderlineTabs · Segmented · Breadcrumb */
(function (C) {
  const { esc, attrs, cx, Glyph } = C.ui;
  /* UnderlineTabs: pestañas con subrayado. item = { id, html, tone? }. `meta` va a la derecha. */
  C.ui.UnderlineTabs = ({ items, selection, act, meta, label }) =>
    `<div class="ptabs" role="tablist" aria-label="${esc(label || '')}">${items.map(i => `<span class="${i.id === selection ? 'on' : ''}" role="tab" tabindex="0" aria-selected="${i.id === selection}"${attrs(act, { v:i.id })}>${i.html}</span>`).join('')}<span class="sp"></span>${meta ? `<span class="meta">${meta}</span>` : ''}</div>`;
  /* Segmented: elegir una de pocas opciones */
  C.ui.Segmented = ({ options, selection, act, label }) =>
    `<span class="seg2" role="radiogroup" aria-label="${esc(label || '')}">${options.map(o => `<button type="button" role="radio" aria-checked="${o.id === selection}" class="${o.id === selection ? 'on' : ''}"${attrs(act, { v:o.id })}>${esc(o.title)}</button>`).join('')}</span>`;
  /* Breadcrumb: la ruta como navegación. Si no caben todos los tramos, queda el primero, un «…» con un menú y los últimos.
     segmento = { id, title, iconHtml? }. El último es la página actual. Los tramos se achican con «…» antes de desaparecer. */
  C.ui.Breadcrumb = ({ segments, maxVisible = 4, act, moreAct, label }) => {
    const { head, hidden, tail } = C.core.paths.collapse(segments, maxVisible), last = segments[segments.length - 1];
    const seg = s => `<button class="seg" type="button"${s === last ? ' aria-current="page"' : ''}${attrs(act, { p:s.id })} title="${esc(s.id || s.title)}">${s.iconHtml || ''}<span class="tx">${esc(s.title)}</span></button>`;
    const sep = `<span class="sepc" aria-hidden="true">${Glyph('chev', 11, 2)}</span>`;
    const more = hidden.length ? `<button class="seg more" type="button"${attrs(moreAct)} aria-haspopup="menu" aria-label="${hidden.length}" title="${esc(hidden.map(h => h.title).join(' / '))}">…</button>` : '';
    return `<nav class="crumbs" aria-label="${esc(label || '')}">${[head.map(seg).join(sep), more, tail.map(seg).join(sep)].filter(Boolean).join(sep)}</nav>`;
  };
})(window.Carrier);
