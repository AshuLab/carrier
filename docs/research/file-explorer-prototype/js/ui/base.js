/* ui/base: lo mínimo que comparten todas las piezas.
   Convención de toda pieza: ui.Nombre(props) → HTML. Recibe TODO lo que necesita por props (textos, datos, ids de acción);
   nunca lee el estado de la app. Los clicks se declaran con `act` (un id de acción) y `data` (datos que viajan con él):
   quien usa la pieza decide qué hace esa acción. */
(function (C) {
  const esc = s => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
  const attrs = (act, data) => (act ? ` data-act="${esc(act)}"` : '') + Object.entries(data || {}).map(([k, v]) => ` data-${k}="${esc(v)}"`).join('');
  const cx = (...c) => c.filter(Boolean).join(' ');
  /* Glyph: icono de interfaz (AppIcon) */
  const Glyph = (name, size = 16, weight = 1.6) => `<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="${weight}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${window.GLYPHS[name] || ''}</svg>`;
  C.ui.esc = esc; C.ui.attrs = attrs; C.ui.cx = cx; C.ui.Glyph = Glyph;
})(window.Carrier);
