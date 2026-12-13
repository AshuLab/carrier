/* core/markdown: Markdown mínimo a bloques de datos ([{ type:'h1'|'h2'|'p'|'ul'|'code', ... }]). En la app real, el render ya existe (MarkdownStyle). */
(function (C) {
  function blocks(src) {
    const out = []; let list = null, code = null;
    const flush = () => { if (list) { out.push({ type:'ul', items:list }); list = null; } };
    for (const l of src.split('\n')) {
      if (l.startsWith('```')) { if (code) { out.push({ type:'code', text:code.join('\n') }); code = null; } else { flush(); code = []; } continue; }
      if (code) { code.push(l); continue; }
      if (/^# /.test(l)) { flush(); out.push({ type:'h1', text:l.slice(2) }); }
      else if (/^## /.test(l)) { flush(); out.push({ type:'h2', text:l.slice(3) }); }
      else if (/^- /.test(l)) (list = list || []).push(l.slice(2));
      else if (l.trim()) { flush(); out.push({ type:'p', text:l }); } else flush();
    }
    flush(); return out;
  }
  C.core.markdown = { blocks };
})(window.Carrier);
