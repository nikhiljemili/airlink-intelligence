"""Build website/planner.html (trip planner) from src/planner_tpl.html + the airports and routes in src/base_v16.html +
data/seats.json + data/ground.json. Usage: python3 tools/build_planner.py"""
import re, json, os
HERE = os.path.dirname(os.path.abspath(__file__)); W = os.path.dirname(HERE)   # website/
P = lambda *a: os.path.join(W, *a)
s = open(P('src', 'base_v16.html'), encoding='utf-8').read()
bl = {m.group(1): m.group(2) for m in re.finditer(r'<script type="application/json" id="(\w+)">(.*?)</script>', s, re.S)}
D = json.loads(bl['data']); seats = json.load(open(P('data', 'seats.json'), encoding='utf-8'))['s']
reg = {'Lower 48': 0, 'Alaska': 1}
a = [[x[0], x[1], x[2], reg.get(x[3], 2), x[4], x[5], x[6]] for x in D['airports']]
r = [v for x in D['routes'] for v in (x[0], x[1])]
pd = json.dumps({'a': a, 'r': r, 's': seats}, separators=(',', ':'), ensure_ascii=False).replace('</', '<\\/')
t = open(P('src', 'planner_tpl.html'), encoding='utf-8').read().replace('__PDATA__', pd).replace('__STATES__', bl['states']).replace('__GROUND__', open(P('data', 'ground.json'), encoding='utf-8').read().replace('</', '<\\/'))
open(P('planner.html'), 'w', encoding='utf-8', newline='').write(t)
print('built planner.html', len(t.encode('utf-8')), 'bytes')
