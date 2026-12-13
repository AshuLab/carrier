/* ui/fileicon: todo lo que pinta un archivo. Dominio «referencias a archivos»: FileIcon · FileName · FileLink · FileChip.
   Reciben el set de iconos y el esquema (claro/oscuro) por props: así sirven en el chat, en adjuntos, en tablas, en cualquier lado. */
(function (C) {
  const { esc, attrs, cx, Glyph } = C.ui;
  const uri = b64 => 'data:image/svg+xml;base64,' + b64;
  /* FileIcon: el icono de un path. Una carpeta termina en «/». Si el set no lo cubre, cae al símbolo de su categoría. */
  C.ui.FileIcon = ({ path, set = 'material', scheme = 'light', size = 16 }) => {
    const ic = C.core.fileicons.fileIcon(path, set), px = `width:${size}px;height:${size}px`;
    if (ic.kind === 'bundled') return `<img class="fic" style="${px}" alt="" src="${uri(scheme === 'light' ? ic.light : ic.dark)}" data-icon="${esc(ic.name)}">`;
    return `<span class="fic sym" style="${px};display:grid;place-items:center">${Glyph(ic.glyph, Math.round(size * .85))}</span>`;
  };
  /* FileName: nombre que, si no cabe, se corta en el medio y deja la extensión a la vista */
  C.ui.FileName = ({ name }) => { const { stem, ext } = C.core.paths.splitName(name); return `<span class="nm"><span class="stem">${esc(stem)}</span><span class="ext">${esc(ext)}</span></span>`; };
  /* FileLink: la mención de un archivo dentro de un texto (con :línea) */
  C.ui.FileLink = ({ path, line, label, act, data, current, set, scheme, title }) =>
    `<span class="${cx('flink', current && 'cur')}" role="link" tabindex="0"${attrs(act, { p:path, ...(data || {}) })} title="${esc(title || path)}">${C.ui.FileIcon({ path, set, scheme, size:13 })}${esc(label || C.core.paths.base(path))}${line ? ':' + line : ''}</span>`;
  /* FileChip: adjunto del campo de texto */
  C.ui.FileChip = ({ path, range, removeAct, removeData, removeName, set, scheme }) =>
    C.ui.Chip({ html:`${C.ui.FileIcon({ path, set, scheme, size:13 })}${esc(C.core.paths.base(path))}${range ? ':' + esc(range) : ''}`, removeAct, removeData, removeName });
})(window.Carrier);
