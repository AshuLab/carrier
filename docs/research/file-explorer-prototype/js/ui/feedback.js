/* ui/feedback: EmptyState · Banner · FloatingBar · Toast */
(function (C) {
  const { esc, attrs, cx, Glyph } = C.ui;
  /* EmptyState: cuando no hay nada que mostrar, o no se puede. Siempre dice por qué y ofrece una salida. actions = [{ label, icon, act, data, primary }] */
  C.ui.EmptyState = ({ iconHtml, tint, title, line, actions = [] }) =>
    `<div class="nop" role="status"><span class="tile"${tint ? ` style="color:${tint}"` : ''}>${iconHtml}</span><b>${esc(title)}</b><span class="d">${esc(line)}</span>${actions.length ? `<div class="btns">${actions.map(a => C.ui.Pill({ ...a })).join('')}</div>` : ''}</div>`;
  /* Banner: franja informativa sobre el contenido. tone: 'agent' | 'you'. */
  C.ui.Banner = ({ tone, html, actions = [] }) =>
    `<div class="${cx('stale', tone === 'you' && 'you')}" role="status"><span class="dot ${tone === 'you' ? 'd-ok' : 'd-work'}"></span><span>${html}</span><span class="sp"></span>${actions.map(a => `<a role="button" tabindex="0"${attrs(a.act)}>${esc(a.label)}</a>`).join('')}</div>`;
  /* FloatingBar: barra de vidrio que flota al pie de un contenedor (acciones sobre una selección) */
  C.ui.FloatingBar = ({ label, actions, closeAct, closeName }) =>
    `<div class="lbar gl" role="toolbar"><span>${esc(label)}</span>${actions.map(a => C.ui.Pill({ ...a })).join('')}${C.ui.IconButton({ icon:'x', name:closeName, act:closeAct, size:14 })}</div>`;
  C.ui.Toast = ({ text }) => `<div class="toast" role="status" aria-live="polite">${esc(text)}</div>`;
})(window.Carrier);
