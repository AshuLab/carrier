/* core/diff: filas de un diff. Formato de entrada: líneas con prefijo '@' (hunk), '+', '-' o ' '. */
(function (C) {
  /* → [{ kind:'hunk'|'add'|'del'|'ctx', text, oldN, newN }] con los números de línea de los dos lados */
  function rows(lines) {
    let o = 0, n = 0;
    return lines.map(l => {
      const s = l[0], text = l.slice(1);
      if (s === '@') { const m = /@@ -(\d+)(?:,\d+)? \+(\d+)/.exec(l); if (m) { o = +m[1]; n = +m[2]; } return { kind:'hunk', text:l }; }
      if (s === '+') return { kind:'add', text, newN:n++ };
      if (s === '-') return { kind:'del', text, oldN:o++ };
      return { kind:'ctx', text, oldN:o++, newN:n++ };
    });
  }
  const stat = rs => [rs.filter(r => r.kind === 'add').length, rs.filter(r => r.kind === 'del').length];
  /* Lado a lado: empareja borrados con agregados consecutivos */
  function split(rs) {
    const out = []; let i = 0;
    while (i < rs.length) {
      const r = rs[i];
      if (r.kind === 'hunk') { out.push({ hunk:r }); i++; continue; }
      if (r.kind === 'ctx') { out.push({ left:r, right:r }); i++; continue; }
      const dels = [], adds = []; while (rs[i] && rs[i].kind === 'del') dels.push(rs[i++]); while (rs[i] && rs[i].kind === 'add') adds.push(rs[i++]);
      for (let k = 0; k < Math.max(dels.length, adds.length); k++) out.push({ left:dels[k] || null, right:adds[k] || null });
    }
    return out;
  }
  C.core.diff = { rows, stat, split };
})(window.Carrier);
