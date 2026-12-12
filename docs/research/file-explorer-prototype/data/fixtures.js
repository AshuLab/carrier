/* Cambios y archivos de ejemplo. Lo que en la app real devuelve el engine (`files`, `fileDiff`) y el sistema de archivos.
   st: M modificado · A nuevo · U sin añadir a git. by: 'agent' | 'you' (quién hizo el cambio). */
window.FIXTURE_ROOT = { name:'carrier', branch:'ensnared-defiler-stargate' };
window.FIXTURE_ENTRIES = [
  { p:'AGENTS.md', size:6200, mod:'hace 3 d' }, { p:'CHANGELOG.md', size:48200, mod:'hace 2 h' }, { p:'README.md', size:9100, mod:'hace 5 d' },
  { p:'LICENSE', size:1070, mod:'hace 3 mes' }, { p:'Makefile', size:640, mod:'hace 2 mes' }, { p:'Dockerfile', size:880, mod:'hace 1 mes' },
  { p:'package.json', size:2400, mod:'ayer' }, { p:'pnpm-lock.yaml', size:312000, mod:'ayer' }, { p:'tsconfig.json', size:520, mod:'hace 1 mes' },
  { p:'.gitignore', size:210, mod:'hace 2 sem' }, { p:'.env.local', size:380, mod:'hace 1 sem', ignored:true },
  { p:'.github/dependabot.yml', size:420, mod:'hace 1 mes' }, { p:'.github/workflows/ci.yml', size:1800, mod:'hace 1 sem' },
  { p:'design/tokens.json', size:8100, mod:'hace 6 d' }, { p:'design/preferences.json', size:1900, mod:'hace 6 d' },
  { p:'docs/ui.md', size:142000, mod:'hace 2 h' }, { p:'docs/releasing.md', size:5200, mod:'hace 9 d' },
  { p:'docs/specs/file-explorer.md', size:1100, mod:'ahora', st:'U', by:'you', content:'c-spec' },
  { p:'docs/specs/file-diff-in-files-changed.md', size:7600, mod:'hace 1 sem' }, { p:'docs/specs/macos-app-redesign.md', size:21000, mod:'hace 2 sem' },
  { p:'docs/adr/app/0017-signing.md', size:2900, mod:'hace 4 d' },
  { p:'docs/assets/logo.png', size:18400, mod:'hace 1 mes', image:{ w:1024, h:512, bg:'linear-gradient(120deg,#3b82f6,#c9a1ff 60%,#ff9f0a)' } },
  { p:'docs/assets/screenshot-chat.png', size:412000, mod:'hace 3 d', image:{ w:2880, h:1800, bg:'linear-gradient(160deg,#e9e7ea 0 30%,#f7f6f8 30% 62%,#c9d8ff 62%)' } },
  { p:'docs/assets/Carrier-0.31.0-arm64.dmg', size:61400000, mod:'hace 1 d' },
  { p:'docs/assets/promo.mov', size:48200000, mod:'hace 1 sem' },
  { p:'docs/assets/notes.md', size:0, mod:'hace 2 sem' },
  { p:'logs/build.log', size:31400000, mod:'hace 1 h' },
  { p:'macos/Sources/CarrierCore/Theme/FileLinks.swift', size:3300, mod:'hace 20 min', st:'M', by:'agent', content:'c-filelinks' },
  { p:'macos/Sources/CarrierCore/Theme/FileIcons.swift', size:5100, mod:'hace 1 sem' },
  { p:'macos/Sources/CarrierCore/Files/FileTree.swift', size:2100, mod:'hace 18 min', st:'A', by:'agent' },
  { p:'macos/Sources/Carrier/Features/Files/FileExplorerView.swift', size:6400, mod:'hace 12 min', st:'A', by:'agent' },
  { p:'macos/Sources/Carrier/Features/Files/FilePreviewView.swift', size:4800, mod:'hace 9 min', st:'A', by:'you' },
  { p:'macos/Sources/Carrier/Features/Chat/AttachmentPreview.swift', size:5200, mod:'hace 2 d' },
  { p:'macos/Sources/Carrier/Features/Chat/AttachmentChip.swift', size:2800, mod:'hace 2 d' },
  { p:'macos/Sources/Carrier/Features/Chat/ToolGroupParts.swift', size:12800, mod:'hace 2 d' },
  { p:'macos/Sources/Carrier/Platform/MarkdownTextView.swift', size:9400, mod:'hace 20 min', st:'M', by:'agent', content:'c-mdtv' },
  { p:'macos/Tests/CarrierCoreTests/Theme/FileIconsTests.swift', size:3900, mod:'hace 1 sem' },
  { p:'src/engine/files.ts', size:6100, mod:'hace 1 sem' }, { p:'src/engine/fileDiff.ts', size:4200, mod:'hace 1 sem' },
  { p:'src/engine/files.test.ts', size:2600, mod:'hace 1 sem' }, { p:'src/cli.ts', size:3900, mod:'hace 3 d' },
  { p:'scripts/release.sh', size:2200, mod:'hace 1 sem', exec:true },
];
/* Mapeo de iconos: archivos «difíciles» para verificar que cada set los resuelve bien (galería del catálogo) */
window.FIXTURE_ICON_SAMPLES = ['README.md','Dockerfile','package.json','pnpm-lock.yaml','yarn.lock','Cargo.lock','.env','.env.local','LICENSE','Makefile','tsconfig.json','.gitignore','.github/dependabot.yml','a.test.ts','FileIcons.swift','main.py','index.html','styles.css','data.csv','notes.pdf','archive.zip','Carrier.dmg','logo.png','promo.mov','script.sh','schema.sql','build.log','unknown.xyz'];
window.FIXTURE_FOLDER_SAMPLES = ['src/','node_modules/','.github/','docs/','macos/','design/','scripts/','tests/','assets/','dist/'];
