/* app/annotations: la capa de «qué es cada parte». Es herramienta del prototipo (no va en la app): numera las piezas sobre la ventana
   y arma la lista de abajo. Cada punto dice qué es, cómo funciona y, si no está a la vista, cómo verlo (con un botón «Mostrarlo»). */
(function (C) {
const win = document.getElementById('win'), M = () => C.app.M, P = () => C.app.prefs, st = { nid:'' };
/* ============================== anotaciones ============================== */
/* Cada punto: qué es, cómo funciona y (si no está a la vista) cómo verlo. El número es el orden de esta lista. */
const NOTE_ZONES = { chat:'En el chat', ph:'Header del panel Files', tree:'Árbol de archivos', pv:'Barra de la vista previa', body:'Contenido del archivo', cond:'Solo aparece a veces' };
const clk = sel => () => { const el = document.querySelector(sel); if (el) el.click(); };
const showCase = c => () => clk(`#sC button[data-v="${c}"]`)();
const showWide = () => { clk('#sW button[data-v="70%"]')(); M().s.treeHidden = false; M().s.max = false; M().s.filesOpen = true; C.render(); };
const showPanel = () => { M().s.filesOpen = true; M().s.max = false; C.render(); };
const NOTES = [
  /* --- chat --- */
  { id:'term', z:'chat', t:'Botón Terminal', sel:'.pgroup > span:first-child',
    what:'Abre y cierra la terminal de la sesión. Ya existe hoy en la app.',
    how:'Va en el mismo grupo que Files porque los dos son paneles que se abren al lado del chat. En este prototipo solo muestra un aviso.' },
  { id:'filesbtn', z:'chat', t:'Botón Files', sel:'.pgroup > span:last-child',
    what:'Abre y cierra el panel de archivos a la derecha del chat.',
    how:'Azul = panel abierto. Al cerrarlo no se pierde nada: al volver a abrirlo está el mismo archivo, en la misma posición. Si hacés click en un link del chat, el panel se abre solo.' },
  { id:'flink', z:'chat', t:'Link a un archivo en el chat', sel:'.feed .flink',
    what:'Cada archivo que nombra el agente es un link azul (hoy abre Finder).',
    how:'Click: lo abre en el panel y salta a la línea si el link la trae (fileClick:37). ⌥-click: lo muestra en Finder. Click derecho: menú con las demás opciones.' },
  { id:'composer', z:'chat', t:'Adjuntos en el mensaje', sel:'.composer',
    what:'Lo que adjuntás desde Files queda como chip arriba del campo de texto.',
    how:'El chip lleva el archivo, o el rango de líneas (FileLinks.swift:36-38). Esa referencia es lo que recibe el agente. La x del chip lo quita.',
    when:'Adjuntá un archivo con el clip del panel y aparece el chip.', show:() => { clk('.phead [data-act="attach"]')(); } },
  { id:'rz', z:'chat', t:'Borde para cambiar el ancho', sel:'.rz', pos:'mid',
    what:'El borde entre el chat y el panel se puede arrastrar.',
    how:'Arrastrando cambia el ancho del panel (mínimo 340 px). Los botones 40 / 52 / 70 % de arriba son un atajo del prototipo, no van en la app.' },
  /* --- header del panel --- */
  { id:'title', z:'ph', t:'Título del panel', sel:'.fcard > .hdr .ttl',
    pos:'tl',
    what:'Nombre del panel y cuántos archivos cambiaron en esta sesión, sin importar quién los cambió.',
    how:'La raíz es siempre la carpeta de la sesión (su worktree), así que no hay selector. El número sube solo cuando cambia algo, lo haya hecho el agente o lo hayas hecho vos.', show:showPanel },
  { id:'qo', z:'ph', t:'Abrir por nombre (⌘P)', sel:'.fcard > .hdr [data-act="qo"]',
    what:'Buscador rápido de archivos.',
    how:'Escribís parte del nombre (acepta letras salteadas), ↑↓ elige y ↵ abre. Sin texto, muestra primero los archivos que cambiaron en la sesión.', show:showPanel },
  { id:'max', z:'ph', t:'Ampliar el panel', sel:'.fcard > .hdr [data-act="max"]',
    what:'Deja el panel a pantalla completa y oculta el chat.',
    how:'El mismo botón vuelve al chat. Sirve para leer un diff largo con comodidad.', show:showPanel },
  { id:'close', z:'ph', t:'Cerrar el panel', sel:'.fcard > .hdr [data-act="files"]',
    what:'Cierra el panel. Hace lo mismo que el botón Files del chat.',
    how:'Se conserva el archivo abierto, el historial, el filtro y la posición del scroll.', show:showPanel },
  /* --- árbol --- */
  { id:'filter', z:'tree', t:'Filtro por nombre', sel:'.thead .find',
    pos:'tl',
    what:'Campo para filtrar el árbol mientras escribís.',
    how:'El árbol pasa a ser una lista plana de coincidencias, con la carpeta de cada una en gris. Al borrar el texto vuelve el árbol.', show:showWide },
  { id:'changed', z:'tree', t:'Solo lo cambiado', sel:'.thead .tg',
    what:'Botón con el ícono de git y un número: los archivos creados o modificados en esta sesión, por el agente o a mano.',
    how:'Prendido (amarillo) muestra solo esos archivos. Se combina con el filtro por nombre. Otro click vuelve al árbol completo. A futuro podría sumar un filtro por autor (solo Claude / solo yo).', show:showWide },
  { id:'tree', z:'tree', t:'Árbol', sel:'#tree',
    what:'Las carpetas y archivos de la raíz, con un ícono de color según el tipo.',
    how:'Click abre un archivo o despliega una carpeta. ↑↓ mueven la selección, → ← abren y cierran carpetas, ↵ lleva a la vista. Click derecho: ver, abrir con la app, Finder, copiar ruta, adjuntar.', show:showWide },
  { id:'icons', z:'tree', t:'Iconos de archivo', sel:'#tree .fic', clip:'#tree',
    what:'El icono de cada archivo y carpeta es el que ya usa la app en el chat y en Files changed (fileIcon). Se elige por nombre completo, luego por extensión.',
    how:'El set se cambia en Settings › Appearance › File icons (Material, Catppuccin, Symbols, Charmed) y vale para toda la app. Si el set no cubre un archivo, cae a un símbolo por categoría. Probalo con «Iconos» arriba y mirá la galería del catálogo.', show:showWide },
  { id:'compact', z:'tree', t:'Carpetas compactas', sel:() => [...win.querySelectorAll('#tree .tr.dir')].find(r => (r.querySelector('.stem') || {}).textContent.includes('/')) || null, clip:'#tree',
    what:'Una carpeta que solo contiene otra carpeta se muestra en una sola fila («macos/Sources»).',
    how:'Ahorra niveles y clicks en rutas profundas. Se puede apagar en las preferencias del prototipo («Carpetas compactas»).', show:showWide },
  { id:'marks', z:'tree', t:'Marcas de git', sel:'#tree .st', clip:'#tree',
    what:'Letra a la derecha del archivo (M modificado, A nuevo, U sin añadir) y punto naranja en las carpetas que tienen cambios adentro.',
    how:'Sale del estado de git de la sesión. Es la forma de llegar a lo que cambió sin buscarlo. Pasando el mouse por la letra se ve quién lo hizo («Modificado por Claude» / «por vos»).', show:showWide },
  /* --- barra de la vista --- */
  { id:'treetoggle', z:'pv', t:'Ocultar o mostrar el árbol (⌘\\)', sel:'.phead [data-act="toggletree"], .phead [data-act="backtree"]',
    what:'Deja la vista del archivo sin el árbol.',
    how:'Sin árbol, las migas (la ruta) pasan a ser la navegación y las carpetas se listan en el panel. Si el panel es angosto no caben los dos: el botón se vuelve «‹ Árbol» y alterna entre el árbol y el archivo.', show:showPanel },
  { id:'hist', z:'pv', t:'Atrás y adelante', sel:'.phead [data-act="hback"]',
    what:'Historial de lo que abriste en el panel.',
    how:'Vuelve al archivo anterior (y a su línea). Las flechas del teclado en el árbol no cuentan como navegación. Apagados cuando no hay a dónde ir.', show:showPanel },
  { id:'crumbs', z:'pv', t:'Ruta (migas)', sel:'.phead nav.crumbs', pos:'tl',
    what:'La ruta del archivo abierto, como navegación. El primer tramo es la carpeta de la sesión y el último, donde estás.',
    how:'Click en un tramo muestra esa carpeta en el panel. Si no caben todos, quedan el primero, un «…» con un menú de lo escondido y los últimos. Cada tramo se acorta con «…» antes de desaparecer.', show:showPanel },
  { id:'copyc', z:'pv', t:'Copiar contenido', sel:'.phead [data-act="copycontent"]',
    what:'Copia el texto completo del archivo.',
    how:'En la pestaña Cambios copia el diff. Avisa cuántas líneas copió. No aparece en imágenes ni en archivos que no son texto.', show:showCase('code') },
  { id:'ffind', z:'pv', t:'Buscar en el archivo (⌘F)', sel:'.phead [data-act="ffind"]',
    what:'Abre una barra de búsqueda dentro del archivo.',
    how:'Resalta las coincidencias y navega entre ellas (ver «Barra de búsqueda» más abajo).', show:showCase('code') },
  { id:'attach', z:'pv', t:'Adjuntar al mensaje', sel:'.phead [data-act="attach"]',
    what:'Convierte el archivo en un chip del campo de texto del chat.',
    how:'Es la forma más corta de decirle al agente «mirá este archivo». No aplica a carpetas.', show:showPanel },
  { id:'more', z:'pv', t:'Más acciones (⋯)', sel:'.phead [data-act="more"]',
    what:'Menú con lo secundario.',
    how:'Copiar ruta, mostrar en Finder, abrir con la app del sistema (apagado en scripts e instaladores), ajustar líneas y mostrar el árbol. Así el header no se llena cuando el panel es angosto.', show:showPanel },
  { id:'tabs', z:'pv', t:'Pestañas', sel:'.ptabs',
    pos:'tl',
    what:'Archivo y Cambios.',
    how:'Cambios solo aparece en archivos que cambiaron en la sesión (por el agente o a mano), con el conteo +/−. En Markdown las pestañas son Vista y Fuente.', show:showCase('diff') },
  { id:'meta', z:'pv', t:'Estado del archivo', sel:'.ptabs .meta',
    pos:'tl',
    what:'Texto a la derecha de las pestañas.',
    how:'Quién lo cambió y cuándo: «Editado por Claude · hace 20 min» o «Editado por vos · …» si fue edición manual. El punto violeta es Claude, el azul sos vos. Si no cambió, tipo, tamaño y fecha. Probá «Cambios» y «Editaste vos» en Casos.', show:showCase('diff') },
  /* --- contenido --- */
  { id:'body', z:'body', t:'Contenedor del archivo', sel:'#pbody',
    pos:'tr',
    what:'Donde se lee el archivo. Es de vidrio, como las tool cards del chat.',
    how:'Solo lectura por ahora. Código con colores, Markdown renderizado, imágenes, carpetas como lista. Tiene su propio scroll.', show:showPanel },
  { id:'lnum', z:'body', t:'Números de línea', sel:'#pbody .cl .n', clip:'#pbody', pos:'l',
    what:'Cada número es un botón.',
    how:'Click selecciona la línea; ⇧-click extiende a un rango. Al seleccionar aparece la barra flotante para copiar o adjuntar esas líneas.', show:showCase('code') },
  { id:'hit', z:'body', t:'Línea resaltada', sel:'.cl.hit', clip:'#pbody', pos:'r',
    what:'La línea a la que apuntaba el link del chat (fileClick:37).',
    how:'Al abrir un link con línea, el panel baja hasta ahí y la deja centrada.', show:showCase('code') },
  /* --- aparece a veces --- */
  { id:'lbar', z:'cond', t:'Barra de líneas elegidas', sel:'.lbar',
    what:'Barra flotante al pie del archivo, con el rango elegido («3 líneas · 36–38»).',
    how:'Copiar: copia solo esas líneas. Adjuntar al mensaje: las manda al chat como chip con el rango. La x quita la selección.',
    when:'Hacé click en un número de línea (⇧-click para un rango).', show:() => { showCase('code')(); M().s.ls = 36; M().s.le = 38; C.render(); } },
  { id:'fbar', z:'cond', t:'Barra de búsqueda', sel:'.fbar',
    what:'Búsqueda dentro del archivo abierto.',
    how:'Muestra «3 de 16» y resalta todo en amarillo; ↵ siguiente, ⇧↵ anterior, esc cierra. En un Markdown pasa a mostrar la Fuente para poder encontrar el texto.',
    when:'Lupa del header de la vista, o ⌘F.', show:() => { showCase('code')(); clk('.phead [data-act="ffind"]')(); M().s.fq = 'fileClick'; M().s.fi = 0; C.render(); } },
  { id:'stale', z:'cond', t:'Aviso: el archivo cambió mientras lo mirás', sel:'.stale',
    what:'Franja sobre el archivo. Violeta si lo editó Claude; azul si cambió fuera de Carrier (edición manual, por ejemplo en otro editor).',
    how:'«Ver cambios» salta a la pestaña Cambios; «Descartar» la cierra. Para distinguir el autor se asume que lo que hace el agente pasa por sus herramientas de edición (queda en la sesión) y cualquier otro cambio en disco es manual.',
    when:'Pasa solo cuando el archivo abierto cambia en disco.', show:showCase('stale') },
  { id:'morem', z:'cond', t:'Menú ⋯ abierto', sel:'.rmm',
    what:'La lista de acciones secundarias.',
    how:'Se cierra con esc o haciendo click afuera.',
    when:'Click en ⋯ del header de la vista.', show:() => { showPanel(); M().s.moreMenu = true; C.render(); } },
  { id:'qomodal', z:'cond', t:'Buscador ⌘P', sel:'.qo .bx',
    what:'La ventana del buscador por nombre.',
    how:'↑↓ elegir, ↵ abrir, esc cerrar. Los archivos cambiados en la sesión salen primero, con su marca M/A/U.',
    when:'⌘P, o la lupa del header del panel.', show:() => { showPanel(); M().s.qo = true; M().s.qq = ''; M().s.qi = 0; C.render(); } },
  { id:'nop', z:'cond', t:'Estados sin vista previa', sel:'.nop',
    what:'Pantalla para lo que no se puede mostrar. Siempre dice por qué y ofrece una salida.',
    how:'Hay una para cada caso: secreto (.env, pide un click explícito), instalador o script ejecutable (solo Finder), archivo binario (promo.mov), demasiado grande (más de 25 MB), archivo vacío, y archivo que ya no existe.',
    when:'Abrí el .env.local, el instalador, promo.mov o build.log desde «Casos».', show:showCase('secret') },
  { id:'diffstyle', z:'cond', t:'Unificado / Lado a lado', sel:'.ptabs .seg2', pos:'tl',
    what:'Selector del estilo del diff, a la derecha de las pestañas, solo en Cambios.',
    how:'Unificado: una columna con − y +. Lado a lado: antes y después en dos columnas. Los dos llevan los números de línea de cada lado y el signo, para que no dependa solo del color. El diff va en la consola oscura de la app (Tokens.Console).',
    when:'Entrá a la pestaña Cambios de un archivo modificado.', show:showCase('diff') },
  { id:'ctx', z:'cond', t:'Menú de click derecho', sel:'.ctx',
    what:'Menú contextual sobre una fila del árbol, de una carpeta o un link del chat.',
    how:'Ver en el explorador, abrir con la app del sistema, mostrar en Finder, copiar ruta y adjuntar.',
    when:'Click derecho en un archivo del árbol.', show:() => { showWide(); const r = document.querySelector('#tree .tr.sel') || document.querySelector('#tree .tr'); if (r) { const rr = r.getBoundingClientRect(), wr = win.getBoundingClientRect(); M().s.ctx = { p:r.dataset.p, x:rr.left - wr.left + 60, y:rr.top - wr.top + 18 }; C.render(); } } },
];
const WHEN = { chat:'', ph:'Abrí el panel con el botón Files.', tree:'Solo se ve con el panel ancho (70 %) o con el sidebar oculto: con 52 % el árbol y la vista se alternan.', pv:'Abrí el panel con el botón Files.', body:'Abrí el panel con el botón Files.', cond:'' };
function visibleEl(sel, clip) {
  const c = clip && win.querySelector(clip), cr = c && c.getBoundingClientRect();
  if (typeof sel === 'function') { const el = sel(); if (!el) return null; const r = el.getBoundingClientRect(); return r.width > 0 && r.height > 0 ? el : null; }
  for (const el of win.querySelectorAll(sel)) { const r = el.getBoundingClientRect(); if (r.width > 0 && r.height > 0 && (!cr || (r.top >= cr.top + 8 && r.bottom <= cr.bottom - 8))) return el; }
  return null;
}
function placeNotes() {
  win.querySelectorAll('.nb,.npop').forEach(x => x.remove()); win.querySelectorAll('.nh').forEach(x => x.classList.remove('nh'));
  NOTES.forEach(n => n._el = null);
  const wr = win.getBoundingClientRect(); let pop = null;
  NOTES.forEach((n, i) => {
    if (M().s.qo && n.id !== 'qomodal') return;
    const el = visibleEl(n.sel, n.clip); if (!el) return;
    const r = el.getBoundingClientRect(), cr = n.clip && win.querySelector(n.clip) ? win.querySelector(n.clip).getBoundingClientRect() : null;
    n._el = el;
    if (!P().notes) return;
    const big = r.width >= 120 && r.height >= 40;
    let x = (big ? r.left + 6 : r.left + r.width / 2 - 9) - wr.left, y = (big ? r.top + 6 : r.top - 11) - wr.top;
    if (n.pos === 'tl') { x = r.left - 4 - wr.left; y = r.top - 11 - wr.top; }
    if (n.pos === 'tr') { x = r.right - 26 - wr.left; y = r.top + 6 - wr.top; }
    if (n.pos === 'mid') y = r.top + r.height / 2 - 9 - wr.top;
    if (n.pos === 'l') { x = r.left + 2 - wr.left; y = r.top + r.height / 2 - 9 - wr.top; }
    if (n.pos === 'r' && cr) { x = cr.right - 28 - wr.left; y = r.top + r.height / 2 - 9 - wr.top; }
    x = Math.max(2, Math.min(wr.width - 20, x)); y = Math.max(2, Math.min(wr.height - 20, y));
    const b = document.createElement('button'); b.className = 'nb' + (st.nid === n.id ? ' on' : ''); b.dataset.nid = n.id; b.style.left = x + 'px'; b.style.top = y + 'px'; b.textContent = i + 1; b.title = n.t; win.appendChild(b);
    if (st.nid === n.id) { el.classList.add('nh'); pop = { n, i, x, y, below:r.height <= 200 ? r.bottom - wr.top : 0, above:r.top - wr.top }; }
  });
  if (pop) {
    const d = document.createElement('div'); d.className = 'npop';
    d.innerHTML = `<button class="nx" data-nid="" title="Cerrar (esc)">✕</button><b><i>${pop.i + 1}</i>${pop.n.t}</b><p><em>Qué es</em>${pop.n.what}</p><p><em>Cómo funciona</em>${pop.n.how}</p>`;
    win.appendChild(d);
    const w = d.offsetWidth, h = d.offsetHeight; let left = Math.max(8, Math.min(wr.width - w - 8, pop.x - 20)), top = (pop.below ? pop.below + 8 : pop.y + 26); if (top + h > wr.height - 8) top = Math.max(8, (pop.below ? pop.above : pop.y) - h - 8);
    d.style.left = left + 'px'; d.style.top = top + 'px';
  }
}
function legendHTML() {
  const li = (n, i) => { const vis = !!n._el; return `<div class="li${st.nid === n.id ? ' on' : ''}${vis ? '' : ' off'}" ${vis ? `data-nid="${n.id}"` : ''}><span class="no">${i + 1}</span><div><b>${n.t}</b>${vis ? '' : '<span class="tg2">ahora oculto</span>'}<p><em>Qué es</em>${n.what}</p><p><em>Cómo funciona</em>${n.how}</p>${vis ? '' : `<p class="wh"><em>Cómo verlo</em>${n.when || WHEN[n.z]} <button data-shownote="${n.id}">Mostrarlo</button></p>`}</div></div>`; };
  return `<h3>Qué es cada parte (clic en un número de la ventana, o en un punto de esta lista)</h3>` + Object.entries(NOTE_ZONES).map(([z, title]) => `<h4>${title}</h4><div class="lg">${NOTES.map((n, i) => n.z === z ? li(n, i) : '').join('')}</div>`).join('');
}
function renderNotes() {
  placeNotes();
  const lg = document.getElementById('legend'); lg.style.display = P().notes ? '' : 'none'; if (P().notes) lg.innerHTML = legendHTML();
}

let nrq; const nSoon = () => { if (!P().notes) return; cancelAnimationFrame(nrq); nrq = requestAnimationFrame(placeNotes); };
window.addEventListener('resize', nSoon); document.addEventListener('scroll', e => { if (e.target.closest && e.target.closest('#pbody,#tree,.feed')) nSoon(); }, true);
C.annotations = {
  render:renderNotes, st,
  /* devuelve true si el click era de las anotaciones */
  click(ev) {
    const sh = ev.target.closest('[data-shownote]');
    if (sh) { const n = NOTES.find(x => x.id === sh.dataset.shownote); (n.show || showPanel)(); st.nid = n.id; C.render(); win.scrollIntoView({ block:'center', behavior:'smooth' }); return true; }
    const nb = ev.target.closest('[data-nid]');
    if (nb) { const id = nb.dataset.nid; st.nid = id && st.nid !== id ? id : ''; C.render(); if (st.nid && nb.closest('.legend')) win.scrollIntoView({ block:'center', behavior:'smooth' }); return true; }
    if (st.nid && !ev.target.closest('.npop')) { st.nid = ''; C.render(); }
    return false;
  },
  key(ev) { if (ev.key === 'Escape' && st.nid) { st.nid = ''; C.render(); return true; } return false; },
};
})(window.Carrier);
