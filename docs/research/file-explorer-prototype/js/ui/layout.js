/* ui/layout: PanelHeader (el WindowHeader de 52 px dentro de una card) */
(function (C) {
  const { esc } = C.ui;
  C.ui.PanelHeader = ({ leading = '', title, subtitle, trailing = '', cls }) =>
    `<div class="hdr ${cls || ''}">${leading}<div class="ttl"><b>${esc(title)}</b>${subtitle ? `<span>${esc(subtitle)}</span>` : ''}</div>${trailing}</div>`;
})(window.Carrier);
