/* ui/fields: SearchField */
(function (C) {
  const { esc, Glyph } = C.ui;
  /* SearchField: campo de búsqueda con lupa y atajo. El valor lo manda quien lo usa (la pieza no guarda nada). */
  C.ui.SearchField = ({ id, value, placeholder, shortcut, name }) =>
    `<label class="find" role="search">${Glyph('search', 13)}<input id="${esc(id)}" placeholder="${esc(placeholder)}" value="${esc(value || '')}" autocomplete="off" aria-label="${esc(name || placeholder)}">${shortcut ? `<kbd>${esc(shortcut)}</kbd>` : ''}</label>`;
})(window.Carrier);
