/* ui/tree: Tree y TreeRow, genéricos. Una fila es { id, depth, expandable, open, iconHtml, nameHtml, trailingHtml, selected, title }.
   La pieza no sabe qué es un archivo, una carpeta ni un cambio de git: eso lo arma quien la usa. Lleva el rol ARIA de árbol. */
(function (C) {
  const { esc, attrs, cx, Glyph } = C.ui;
  C.ui.TreeRow = (r, { act, level = r.depth + 1 } = {}) => {
    const guides = r.depth ? `<span class="guides" aria-hidden="true">${Array.from({ length:r.depth }, (_, g) => `<i style="--g:${g}"></i>`).join('')}</span>` : '';
    return `<div class="${cx('tr', r.expandable && 'dir', r.selected && 'sel')}" role="treeitem" aria-level="${level}" aria-selected="${!!r.selected}"${r.expandable ? ` aria-expanded="${!!r.open}"` : ''}${attrs(act, { p:r.id, dir:r.expandable ? 1 : '' })} style="--dp:${r.depth}"${r.title ? ` title="${esc(r.title)}"` : ''}>${guides}<span class="${cx('chv', r.expandable && r.open && 'open', !r.expandable && 'none')}">${Glyph('chev', 11, 2)}</span>${r.iconHtml}${r.nameHtml}${r.trailingHtml || ''}</div>`;
  };
  C.ui.Tree = ({ rows, label, act, empty }) =>
    `<div class="tbody tree" id="tree" role="tree" tabindex="0" aria-label="${esc(label)}">${rows.length ? rows.map(r => C.ui.TreeRow(r, { act })).join('') : `<div class="empty">${esc(empty)}</div>`}</div>`;
  /* FileList: una carpeta como tabla (nombre, tamaño, modificado). row = { id, expandable, iconHtml, nameHtml, c1, c2 } */
  C.ui.FileList = ({ rows, headers, act, empty }) =>
    `<div class="flh">${headers.map(h => `<span>${esc(h)}</span>`).join('')}</div><div class="flist" role="list">${rows.map(r => `<div class="fl${r.expandable ? ' dir' : ''}" role="listitem"${attrs(act, { p:r.id, dir:r.expandable ? 1 : '' })}>${r.iconHtml}${r.nameHtml}<span class="c">${r.c1 || ''}</span><span class="c">${r.c2 || ''}</span></div>`).join('') || `<div class="empty">${esc(empty)}</div>`}</div>`;
})(window.Carrier);
