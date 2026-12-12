/* ui/buttons: IconButton · ButtonGroup · Pill · ToggleChip · StatusChip · Chip */
(function (C) {
  const { esc, attrs, cx, Glyph } = C.ui;
  /* IconButton: un icono, con nombre accesible y tooltip (con su atajo). 24 px, o 30 con `large`. */
  C.ui.IconButton = ({ icon, name, act, data, on, dim, large, shortcut, size = 16, cls }) =>
    `<button class="${cx('ibtn', large && 'large', on && 'on', dim && 'dim', cls)}" type="button"${attrs(act, data)} title="${esc(name)}${shortcut ? ' (' + esc(shortcut) + ')' : ''}" aria-label="${esc(name)}"${on === undefined ? '' : ` aria-pressed="${!!on}"`}>${Glyph(icon, size)}</button>`;
  /* ButtonGroup: cápsula de vidrio con botones separados por una línea (SeparatedButtons / HeaderNavigation) */
  C.ui.ButtonGroup = ({ items, cls, label }) =>
    `<span class="${cx('gpair gl', cls)}" role="group" aria-label="${esc(label || '')}">${items.map(i => `<span class="${cx(i.on && 'on', i.off && 'off')}" role="button" tabindex="${i.off ? -1 : 0}"${i.off ? ' aria-disabled="true"' : ''}${attrs(i.off ? '' : i.act, i.data)} title="${esc(i.name)}${i.shortcut ? ' (' + esc(i.shortcut) + ')' : ''}" aria-label="${esc(i.name)}"${i.on === undefined ? '' : ` aria-pressed="${!!i.on}"`}>${Glyph(i.icon, i.size || 16, i.weight)}</span>`).join('')}</span>`;
  /* Pill: botón de texto con icono opcional (SecondaryCapsule / AccentCapsule) */
  C.ui.Pill = ({ label, icon, act, data, primary, small }) => `<button class="${cx('pill', primary && 'acc', small && 'sm')}" type="button"${attrs(act, data)}>${icon ? Glyph(icon, 14) : ''}${esc(label)}</button>`;
  /* ToggleChip: botón que se enciende y lleva un número */
  C.ui.ToggleChip = ({ icon, count, on, act, name }) => `<button class="${cx('tg', on && 'on')}" type="button"${attrs(act)} title="${esc(name)}" aria-label="${esc(name)}" aria-pressed="${!!on}">${Glyph(icon, 13, 2)}<b>${count}</b></button>`;
  /* StatusChip: etiqueta corta de estado */
  C.ui.StatusChip = ({ text, tone, title }) => `<span class="${cx('tag', tone === 'warn' && 'w', tone === 'ok' && 'o')}"${title ? ` title="${esc(title)}"` : ''}>${esc(text)}</span>`;
  /* Chip: etiqueta con contenido propio y una x opcional (adjuntos del campo de texto) */
  C.ui.Chip = ({ html, removeAct, removeData, removeName }) => `<span class="chip">${html}${removeAct ? `<button class="x" type="button"${attrs(removeAct, removeData)} aria-label="${esc(removeName || '')}" style="border:0;background:none;padding:0;font:inherit">${Glyph('x', 12, 2)}</button>` : ''}</span>`;
})(window.Carrier);
