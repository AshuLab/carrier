// `GET /frame`: the empty document a page an agent wrote is drawn in, apart from Carrier's own (docs/specs/html-pages.md).
// The page gets here by `postMessage`, so it is under this policy and not under the one of Carrier's page, which runs no script of its own.

/** Its scripts run in an origin of their own with no network, no storage, no frames and no forms. The page is sent by `host` alone. */
export const framePolicy = (host: string) =>
  [
    'sandbox allow-scripts', "default-src 'none'", "script-src 'unsafe-inline' 'unsafe-eval' data: blob:", "style-src 'unsafe-inline' data:", 'img-src data: blob:', 'font-src data:', 'media-src data: blob:', 'worker-src blob:',
    "base-uri 'none'", "form-action 'none'", `frame-ancestors http://${host}`, "require-trusted-types-for 'script'", 'trusted-types default',
  ].join('; ');

// The policy does not cover WebRTC, which reaches any server, so it is deleted; a document inside the page (`srcdoc`) would bring it back, so none is made:
// every way to write HTML goes through the `default` policy of trusted types, and XSLT, which does not, is deleted too. A browser with no trusted types draws nothing.
//
// It tells its parent `ready`, `unsafe`, `{ height }` and `{ link }`. The page runs beside this script and can tell the same, so the parent believes none of it.
// The height is of the content, which can be taller than a root of `height: 100%`; one that grows only as much as the view did follows the view, and answering it would grow the row without end.
const script = `(() => {
  const tell = parent.postMessage.bind(parent);
  delete window.RTCPeerConnection;
  delete window.webkitRTCPeerConnection;
  delete window.XSLTProcessor;
  if (!window.trustedTypes) return tell('unsafe', '*');
  trustedTypes.createPolicy('default', {
    createHTML: (html, _, sink) => (/srcdoc/i.test(sink) ? '' : html.replace(/srcdoc/gi, 'srcd0c')),
    createScript: (code) => code,
    createScriptURL: (url) => url,
  });
  delete window.trustedTypes;

  const follow = (event) => {
    const link = event.composedPath().find((node) => /^(a|area)$/i.test(node.tagName) && node.href);
    if (!link) return;
    const to = String(link.href.baseVal ?? link.href);
    if (to.startsWith('javascript:') || to.split('#')[0] === location.href.split('#')[0]) return;
    event.preventDefault();
    if (event.isTrusted) tell({ link: to }, '*');
  };
  const measure = () => {
    const { documentElement: root, body } = document;
    let last;
    const tall = () => {
      const box = body.getBoundingClientRect();
      return Math.max(root.getBoundingClientRect().height, box.top + scrollY + body.scrollHeight, box.height ? 0 : root.scrollHeight);
    };
    const say = () => {
      if (!innerHeight || !body) return;
      const now = { height: tall(), view: innerHeight };
      const follows = last && now.view !== last.view && Math.abs(now.height - last.height - (now.view - last.view)) < 1;
      const isSame = last && now.height === last.height;
      last = now;
      if (!follows && !isSame) tell({ height: now.height }, '*');
    };
    const sizes = new ResizeObserver(say);
    const watch = (nodes) => { for (const node of nodes) if (node instanceof Element) sizes.observe(node); };
    watch([root, body, ...body.children]);
    new MutationObserver((changes) => {
      for (const change of changes) if (change.target === body) watch(change.addedNodes);
      say();
    }).observe(root, { childList: true, subtree: true });
    addEventListener('load', say);
    say();
  };

  addEventListener('message', ({ source, data }) => {
    if (source !== parent || typeof data?.html !== 'string') return;
    document.open();
    for (const kind of ['click', 'auxclick']) document.addEventListener(kind, follow, true);
    if (data.measures) document.addEventListener('DOMContentLoaded', measure);
    document.write(data.html);
    document.close();
  });
  tell('ready', '*');
})();`;

export const frameBody = `<!doctype html><script>${script}</script>`;
