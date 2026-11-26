"""Usage: python3 tools/ground_graph.py (reads data/amtrak_graph.json and data/bus_graph.json, writes data/ground.json).
Merge the Amtrak (Nov 2026 feed) and intercity bus (UIUC IBG, 2025) graphs into one compact ground network for the planner."""
import json, math, os
D = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'data')
A = json.load(open(os.path.join(D, 'amtrak_graph.json'), encoding='utf-8')); B = json.load(open(os.path.join(D, 'bus_graph.json'), encoding='utf-8'))
def gc(a, b):
    r = math.pi / 180; dp = (b[0] - a[0]) * r; dl = (b[1] - a[1]) * r
    h = math.sin(dp / 2) ** 2 + math.cos(a[0] * r) * math.cos(b[0] * r) * math.sin(dl / 2) ** 2
    return 2 * 3958.8 * math.asin(math.sqrt(h))
stops, idx, names, nidx = [], {}, [], {}
def nm(n):
    if n not in nidx: nidx[n] = len(names); names.append(n)
    return nidx[n]
for pre, G in (('A', A), ('B', B)):
    for sid, name, lat, lon in G['stops']:
        if not (18 <= lat <= 50 and -125 <= lon <= -66): continue        # Lower 48 (drops Canada and odd placeholder stops)
        idx[pre + sid] = len(stops); stops.append([name, lat, lon])
edges, drop = [], 0
for pre, G in (('A', A), ('B', B)):
    for a, b, m, w, mode, ni in G['edges']:
        ka, kb = pre + a, pre + b
        if ka not in idx or kb not in idx or m <= 0: drop += 1; continue
        d = gc(stops[idx[ka]][1:], stops[idx[kb]][1:]); mph = d / (m / 60)
        if mph > 150 or (d > 20 and mph < 8): drop += 1; continue      # impossible speeds: bad coordinates or long layovers
        # some feeds give placeholder or time-zone-shifted times (e.g. every Vonlane hop is 120 min): never faster than
        # 65 mph by road for a bus (road = 1.2 x straight line) or 85 mph straight line for a train
        m = max(m, math.ceil(d * 1.2 / 65 * 60) if mode == 'B' else math.ceil(d / 85 * 60))
        n = G['names'][ni]
        if pre == 'A': n = 'Amtrak ' + '/'.join(x.replace('Amtrak ', '') for x in n.split('/'))   # stretches shared by several Amtrak routes keep all names
        edges += [idx[ka], idx[kb], int(m), int(w), nm(n), 1 if mode == 'T' else 2]
# walking transfers between stops less than 0.4 miles apart (e.g. bus terminal next to the train station)
cell = {}
for i, s in enumerate(stops): cell.setdefault((round(s[1] / 0.01), round(s[2] / 0.01)), []).append(i)
walk = 0
for i, s in enumerate(stops):
    cx, cy = round(s[1] / 0.01), round(s[2] / 0.01)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for j in cell.get((cx + dx, cy + dy), []):
                if j <= i: continue
                d = gc(s[1:], stops[j][1:])
                if d <= 0.4:
                    t = max(5, round(d / 3 * 60) + 5)
                    edges += [i, j, t, 0, 0, 3, j, i, t, 0, 0, 3]; walk += 1
import re
def tidy(n):   # ALL-CAPS stop names to title case, keep short codes such as BWI
    if n.isupper(): n = ' '.join(w if len(w) <= 3 and w.isalpha() and w not in ('THE', 'AND', 'BUS', 'ST', 'DR', 'AVE', 'RD') else w.capitalize() for w in n.split())
    return re.sub(r'\bBwi\b', 'BWI', n)
stops = [[tidy(n), la, lo] for n, la, lo in stops]
J = {'s': [[n, round(la, 4), round(lo, 4)] for n, la, lo in stops], 'n': names, 'e': edges}
json.dump(J, open(os.path.join(D, 'ground.json'), 'w', encoding='utf-8', newline=''), separators=(',', ':'), ensure_ascii=False)
print('stops', len(stops), 'edges', len(edges) // 6, 'dropped', drop, 'walk pairs', walk, 'names', len(names))
