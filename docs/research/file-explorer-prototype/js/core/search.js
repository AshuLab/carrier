/* core/search: coincidencia por nombre para el buscador ⌘P (acepta letras salteadas) */
(function (C) {
  function score(q, p) { q = q.toLowerCase(); const l = p.toLowerCase(), b = l.slice(l.lastIndexOf('/') + 1); if (b.includes(q)) return 100 - b.indexOf(q); let i = 0; for (const c of l) if (c === q[i]) i++; return i === q.length ? 10 : -1; }
  C.core.search = { score, rank:(entries, q) => q ? entries.map(e => [e, score(q, e.p)]).filter(x => x[1] >= 0).sort((a, b) => b[1] - a[1]).map(x => x[0]) : [...entries.filter(e => e.st), ...entries.filter(e => !e.st)] };
})(window.Carrier);
