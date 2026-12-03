#!/bin/sh
# usage: agyls.sh <cwd> : names agy lists for /skills, one per line (no model call)
cd "$1" && BROWSER=/usr/bin/false agy -p "/skills" --output-format json | python3 -I -c "
import json,sys
d=json.load(sys.stdin)
print(d['status'], d['conversation_id']=='' , len(d['command']['data']['skills']))
for s in d['command']['data']['skills']:
    n=s['name']
    if n.startswith(('proj','keep','drop','experimental')): print(' ', n, s['path'])
"
