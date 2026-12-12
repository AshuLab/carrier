/* platform/fakefs: el sistema de archivos de mentira. En la app real esto son dos cosas separadas:
   un protocolo en CarrierCore/Platform (FileSystem: listar, leer, observar) y su implementación en Carrier/Platform.
   La feature Files solo conoce este contrato; no sabe si detrás hay disco, un worktree o fixtures. */
(function (C) {
  const entries = window.FIXTURE_ENTRIES.map(e => ({ ...e }));
  const byPath = Object.fromEntries(entries.map(e => [e.p, e]));
  const listeners = new Set();
  const SECRET = ['# secretos locales (no se suben)', 'GITHUB_TOKEN=ghp_xxxxxxxxxxxxxxxxxxxx', 'ANTHROPIC_API_KEY=sk-ant-xxxxxxxxxxxx'];
  function sample(e) {
    const n = e.p.split('/').pop(), b = n.replace(/\.[^.]+$/, ''), ext = C.core.filetypes.extOf(e.p);
    if (e.content) return window.FIXTURE_CONTENTS[e.content];
    if (C.core.filetypes.isSecret(e.p)) return SECRET.join('\n');
    if (ext === 'json') return `{\n  "name": "${b}",\n  "version": "0.31.0",\n  "private": true\n}`;
    if (ext === 'swift') return `import SwiftUI\nimport CarrierCore\n\n/// ${b}\nstruct ${b}: View {\n    @Environment(\\.theme) private var theme\n\n    var body: some View {\n        VStack(alignment: .leading, spacing: 8) {\n            Text("${b}")\n                .font(.headline)\n        }\n    }\n}`;
    if (ext === 'ts') return `import { z } from 'zod';\n\nexport const ${b.replace(/\W/g, '_')} = z.strictObject({\n  id: z.string().min(1),\n  path: z.string().min(1).max(500),\n});\n\nexport async function run(input: unknown) {\n  return { ok: true };\n}`;
    if (ext === 'sh') return `#!/usr/bin/env bash\nset -euo pipefail\n\n# Build, sign and publish a release.\nVERSION="$1"\npnpm build\n./sign.sh "$VERSION"\ngh release create "v$VERSION"`;
    if (ext === 'yaml' || ext === 'yml') return `lockfileVersion: '9.0'\n\nimporters:\n  .:\n    dependencies:\n      zod:\n        version: 3.23.8`;
    if (n === '.gitignore') return `node_modules\ndist\n.env*\n.DS_Store`;
    if (n === 'Dockerfile') return `FROM node:22-slim\nWORKDIR /app\nCOPY . .\nRUN pnpm install --frozen-lockfile\nCMD ["pnpm", "start"]`;
    return `# ${n}\n\nContenido de ejemplo de ${n}.\n\n## Sección\n\n- un punto\n- otro punto con \`código\`\n\nOtro párrafo con **énfasis**.`;
  }
  C.platform.fs = {
    root:() => window.FIXTURE_ROOT,
    entries:() => entries,
    entry:p => byPath[p],
    /* el resultado de leer es siempre un estado, nunca una excepción: la vista tiene una pantalla para cada uno */
    read(p) {
      const e = byPath[p]; if (!e) return { state:'missing' };
      if (e.size === 0) return { state:'empty' };
      const k = C.core.filetypes.fileKind(e);
      if (k.view === 'blocked') return { state:k.why === 'large' ? 'large' : k.why === 'runs' ? 'runs' : 'binary' };
      if (k.view === 'image') return { state:'image', image:e.image };
      return { state:'text', text:sample(e) };
    },
    diff(p) { const e = byPath[p]; if (!e || !e.st) return null; return window.FIXTURE_DIFFS[p] || ['@@ archivo nuevo @@', ...sample(e).split('\n').map(l => '+' + l)]; },
    /* el engine avisa cuando un archivo cambia en disco; `by` es quien lo cambió */
    touch(p, by) { const e = byPath[p]; if (!e) return; e.mod = 'hace unos segundos'; e.by = by; listeners.forEach(f => f(p, by)); },
    onChange:f => { listeners.add(f); return () => listeners.delete(f); },
  };
})(window.Carrier);
