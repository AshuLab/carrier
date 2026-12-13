/* ui/overlays: Menu · ContextMenu · Palette */
(function (C) {
  const { esc, attrs, cx, Glyph } = C.ui;
  const item = i => i.sep ? '<hr>' : `<div class="${cx(i.disabled && 'dis')}" role="menuitem"${i.disabled ? ' aria-disabled="true"' : attrs(i.act, i.data)}><span style="width:14px;display:grid">${i.check ? Glyph('check', 14, 2) : ''}</span><span>${esc(i.label)}${i.sub ? `<small>${esc(i.sub)}</small>` : ''}</span>${i.kbd ? `<kbd>${esc(i.kbd)}</kbd>` : ''}</div>`;
  /* Menu: lista de acciones que se abre junto a un botón. item = { label, sub?, check?, kbd?, act, data, disabled?, sep? } */
  C.ui.Menu = ({ items, cls, label, style }) => `<div class="${cx('rmenu', cls)}" role="menu" aria-label="${esc(label || '')}"${style ? ` style="${style}"` : ''}>${items.map(item).join('')}</div>`;
  /* ContextMenu: lo mismo, en la posición del click */
  C.ui.ContextMenu = ({ items, x, y }) => `<div class="ctx" role="menu" style="left:${x}px;top:${y}px">${items.map(i => i.sep ? '<hr>' : `<div class="${cx(i.disabled && 'dis')}" role="menuitem"${attrs(i.act, i.data)}>${esc(i.label)}${i.kbd ? `<kbd>${esc(i.kbd)}</kbd>` : ''}</div>`).join('')}</div>`;
  /* Palette: buscador con lista (⌘P). item = { iconHtml, label, badgeHtml?, detail, act, data } */
  C.ui.paletteItems = (items, selected, empty) => items.map((i, n) => `<div class="${cx('it', n === selected && 'sel')}" role="option" aria-selected="${n === selected}"${attrs(i.act, i.data)}>${i.iconHtml}<span>${esc(i.label)}</span>${i.badgeHtml || ''}<span class="p">${esc(i.detail)}</span></div>`).join('') || `<div class="empty">${esc(empty)}</div>`;
  C.ui.Palette = ({ query, placeholder, items, selected, empty, hints, closeAct }) =>
    `<div class="qo"${attrs(closeAct)} role="dialog" aria-modal="true"><div class="bx"><input id="qoin" placeholder="${esc(placeholder)}" value="${esc(query)}" autocomplete="off" aria-label="${esc(placeholder)}"><div class="lst" id="qolist" role="listbox">${C.ui.paletteItems(items, selected, empty)}</div><div class="ft">${hints.map(h => `<span>${esc(h)}</span>`).join('')}</div></div></div>`;
})(window.Carrier);
