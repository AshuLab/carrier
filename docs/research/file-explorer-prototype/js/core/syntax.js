/* core/syntax: pinta código. Devuelve «runs» ([{ k, t }]) y no HTML: la vista decide cómo dibujarlos.
   Los tipos (k) son los de Tokens.Syntax: c comentario · s texto · n número · k palabra clave · f función · y tipo. La app real ya tiene
   codeTokens() en CarrierCore/Chat/CodeHighlight.swift; esto es un reemplazo mínimo para el prototipo. */
(function (C) {
  const KEYWORDS = 'import func let var public guard else if return case enum struct class extension private static in true false nil const export type async await from default switch for while try some set protocol final'.split(' ');
  const RE = new RegExp(String.raw`(\/\/.*$|^\s*#.*$)|("(?:[^"\\]|\\.)*")|\b(\d+)\b|\b(${KEYWORDS.join('|')})\b|\b([A-Z][A-Za-z0-9]+)\b|\b([a-z][A-Za-z0-9]*)(?=\()`, 'g');
  function runs(line) {
    const out = []; let last = 0, m; RE.lastIndex = 0;
    while ((m = RE.exec(line))) {
      if (m.index > last) out.push({ k:'', t:line.slice(last, m.index) });
      out.push({ k:m[1] ? 'c' : m[2] ? 's' : m[3] ? 'n' : m[4] ? 'k' : m[5] ? 'y' : 'f', t:m[0] }); last = m.index + m[0].length;
      if (m[0] === '') RE.lastIndex++;
    }
    if (last < line.length) out.push({ k:'', t:line.slice(last) });
    return out;
  }
  C.core.syntax = { runs };
})(window.Carrier);
