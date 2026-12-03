#!/bin/sh
# usage: agy-list-skills.sh <cwd> [name-prefixes] : the skills agy lists for /skills (no model call).
# Prints the status, whether conversation_id is empty, and the count; then one "name path" line per skill.
# name-prefixes is an optional comma-separated list (e.g. proj,keep,drop,experimental, the names of the
# scratch repo's test skills); only skills starting with one of them are printed. Omitted: all of them.
cd "$1" && BROWSER=/usr/bin/false agy -p "/skills" --output-format json | python3 -I -c "
import json,sys
d=json.load(sys.stdin)
prefixes=tuple(p for p in sys.argv[1].split(',') if p)
print(d['status'], d['conversation_id']=='' , len(d['command']['data']['skills']))
for s in d['command']['data']['skills']:
    n=s['name']
    if n.startswith(prefixes): print(' ', n, s['path'])
" "$2"
