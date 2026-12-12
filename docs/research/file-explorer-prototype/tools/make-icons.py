#!/usr/bin/env python3
"""Genera data/icons.js con los iconos REALES de la app (Core/Resources/{FileIcons,CatppuccinIcons,SymbolsIcons,CharmedIcons}).
Solo se incluyen las tablas y los SVG que usan los archivos de ejemplo; la búsqueda (js/core/fileicons.js) es un port de
bundledIconName() de CarrierCore/Theme/FileIcons.swift. Uso: python3 tools/make-icons.py <ruta al repo>"""
import json, os, re, sys, base64
repo = sys.argv[1]
res = os.path.join(repo, 'macos/Sources/CarrierCore/Resources')
sets = {'material':'FileIcons','catppuccin':'CatppuccinIcons','symbols':'SymbolsIcons','charmed':'CharmedIcons'}
here = os.path.dirname(os.path.abspath(__file__))
fx = open(os.path.join(here,'../data/fixtures.js'),encoding='utf-8').read()
paths = re.findall(r"p:'([^']+)'", fx)
samples = re.search(r"FIXTURE_ICON_SAMPLES = (\[.*?\]);", fx, re.S).group(1)
paths += json.loads(samples.replace("'",'"'))
folders = set(re.search(r"FIXTURE_FOLDER_SAMPLES = (\[.*?\]);", fx, re.S).group(1).replace("'",'"').strip('[]').replace('"','').replace(' ','').split(','))
for p in list(paths):
    parts = p.split('/')
    for i in range(1,len(parts)): folders.add('/'.join(parts[:i])+'/')
paths = sorted(set(paths)); folders = sorted(folders)
def keys_for(path):
    parts = path.lower().split('/'); name = parts[-1]; ks=set(); 
    if len(parts)>1: ks.add('/'.join(parts[-2:]))
    ks.add(name); rest=name
    exts=set()
    while '.' in rest:
        rest = rest[rest.index('.')+1:]; exts.add(rest)
    return ks, exts
out = {}
for key, folder in sets.items():
    d = json.load(open(os.path.join(res,folder,'icons.json')))
    fn, fe, fo = {}, {}, {}
    names = set()
    for p in paths:
        ks, exts = keys_for(p)
        for k in ks:
            if k in d['fileNames']: fn[k]=d['fileNames'][k]
        for e in exts:
            if e in d['fileExtensions']: fe[e]=d['fileExtensions'][e]
    for f in folders:
        n = f.lower().rstrip('/').split('/')[-1]
        if n in d['folderNames']: fo[n]=d['folderNames'][n]
    used = set(fn.values())|set(fe.values())|set(fo.values())|{d['folder']}
    svgs = {}
    for n in used:
        for suffix in ('','_light'):
            fp = os.path.join(res,folder,n+suffix+'.svg')
            if os.path.exists(fp):
                svgs[n+suffix] = base64.b64encode(open(fp,'rb').read()).decode()
    out[key] = {'folder':folder,'fileNames':fn,'fileExtensions':fe,'folderNames':fo,'defaultFolder':d['folder'],'svgs':svgs}
    print(key, len(fn), len(fe), len(fo), len(svgs))
js = '/* GENERADO por tools/make-icons.py: tablas filtradas e iconos SVG reales de la app (4 sets). No editar a mano. */\nwindow.FILE_ICON_DATA = ' + json.dumps(out, separators=(',',':')) + ';\n'
open(os.path.join(here,'../data/icons.js'),'w',encoding='utf-8').write(js)
print(len(js)//1024,'KB')
