/* core/fileicons: qué icono lleva un archivo o una carpeta. Port de CarrierCore/Theme/FileIcons.swift
   (bundledIconName + fileIcon) y de fileCategory() (FilesChanged.swift). Es lógica pura: recibe un path (texto) y un set. */
(function (C) {
  const SETS = [
    { id:'material',   title:'Material' },
    { id:'catppuccin', title:'Catppuccin' },
    { id:'symbols',    title:'Symbols' },
    { id:'charmed',    title:'Charmed' },
  ];
  /* Misma búsqueda que bundledIconName: dir/nombre → nombre completo → extensión más larga primero. Una carpeta termina en «/». */
  function bundledIconName(path, set) {
    const t = window.FILE_ICON_DATA[set]; if (!t) return null;
    const parts = path.toLowerCase().split('/').filter(Boolean), name = parts[parts.length - 1];
    if (path.endsWith('/')) return t.folderNames[name] || t.defaultFolder;
    if (parts.length > 1 && t.fileNames[parts.slice(-2).join('/')]) return t.fileNames[parts.slice(-2).join('/')];
    if (t.fileNames[name]) return t.fileNames[name];
    let rest = name;
    while (rest.includes('.')) { rest = rest.slice(rest.indexOf('.') + 1); if (t.fileExtensions[rest]) return t.fileExtensions[rest]; }
    return null;
  }
  /* Respaldo cuando el set no cubre el archivo: el símbolo de su categoría (FileCategory.symbol). */
  const CATEGORY_BY_NAME = { dockerfile:'data', makefile:'shell', 'package-lock.json':'lock', 'pnpm-lock.yaml':'lock', '.env':'data', '.zshrc':'shell', '.bashrc':'shell' };
  const EXT = {
    code:'swift ts tsx js jsx mjs py go rs rb java kt c h cpp hpp html vue', data:'json yaml yml toml xml csv plist sql db', text:'md txt log rst',
    image:'png jpg jpeg gif webp heic svg bmp tiff', style:'css scss less', shell:'sh zsh bash', lock:'lock',
  };
  const BY_EXT = {}; for (const [cat, list] of Object.entries(EXT)) list.split(' ').forEach(e => BY_EXT[e] = cat);
  function fileCategory(path) {
    const low = path.toLowerCase(), name = low.split('/').pop();
    if (CATEGORY_BY_NAME[name]) return CATEGORY_BY_NAME[name];
    if (/\.(test|spec)\./.test(name) || /(^|\/)(tests|__tests__)\//.test(low)) return 'test';
    const dot = name.lastIndexOf('.'); return dot > 0 ? (BY_EXT[name.slice(dot + 1)] || 'other') : 'other';
  }
  const SYMBOL = { code:'code', data:'braces', text:'text', image:'photo', style:'brush', shell:'term', lock:'lock', test:'seal', other:'file' };
  /* → { kind:'bundled', name, light, dark } | { kind:'symbol', glyph } */
  function fileIcon(path, set) {
    const name = bundledIconName(path, set), t = window.FILE_ICON_DATA[set];
    if (name && t.svgs[name]) return { kind:'bundled', name, set, dark:t.svgs[name], light:t.svgs[name + '_light'] || t.svgs[name] };
    return { kind:'symbol', glyph:path.endsWith('/') ? 'folder' : SYMBOL[fileCategory(path)] };
  }
  C.core.fileicons = { SETS, bundledIconName, fileCategory, fileIcon };
})(window.Carrier);
