"""Build a compact Amtrak graph from Amtrak's GTFS feed (https://content.amtrak.com/content/gtfs/GTFS.zip, extracted).
Usage: python3 -I amtrak_graph.py <extracted feed dir> <out.json>
Edges: consecutive stops on a trip -> [from, to, shortest ride minutes, trips per week, 'T' train / 'B' Thruway bus,
index into names]. A stretch served by several routes keeps the first two route names seen, joined by '/'."""
import sys, json, pandas as pd
src, out = sys.argv[1], sys.argv[2]
rd = lambda f, **k: pd.read_csv(f"{src}/{f}", dtype=str, **k)
rt = rd('routes.txt'); tr = rd('trips.txt'); st = rd('stops.txt'); cal = rd('calendar.txt')
stt = rd('stop_times.txt', usecols=['trip_id', 'arrival_time', 'departure_time', 'stop_id', 'stop_sequence'])
W = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday']
cal['w'] = cal[W].astype(int).sum(axis=1)
tr = tr.merge(cal[['service_id', 'w']], on='service_id').merge(rt[['route_id', 'route_long_name', 'route_type']], on='route_id')
tr = tr[tr.w > 0]
info = tr.set_index('trip_id')[['w', 'route_long_name', 'route_type']]
def mins(s):
    h, m, x = (int(v) for v in s.split(':')); return h * 60 + m + x / 60
stt = stt[stt.trip_id.isin(info.index)].dropna(subset=['arrival_time', 'departure_time']).copy()
stt['seq'] = stt.stop_sequence.astype(int)
stt['order'] = stt.trip_id.map({t: k for k, t in enumerate(dict.fromkeys(stt.trip_id))})   # trips in file order
stt = stt.sort_values(['order', 'seq'])
E = {}
for tid, g in stt.groupby('order', sort=True):
    t = g.trip_id.iloc[0]; w, name, rtype = info.loc[t]
    s, a, d = g.stop_id.tolist(), g.arrival_time.map(mins).tolist(), g.departure_time.map(mins).tolist()
    for k in range(len(s) - 1):
        dt = a[k + 1] - d[k]
        if not dt > 0 or s[k] == s[k + 1]: continue
        e = E.setdefault((s[k], s[k + 1]), [1e9, 0, 'T' if rtype == '2' else 'B', []])
        e[0] = min(e[0], dt); e[1] += int(w)
        if rtype == '2': e[2] = 'T'                      # a stretch any train uses counts as rail
        if name not in e[3]: e[3].append(name)
used = sorted({x for k in E for x in k})
st = st.set_index('stop_id').loc[used]
stops = [[i, r.stop_name, round(float(r.stop_lat), 5), round(float(r.stop_lon), 5)] for i, r in st.iterrows()]
names, nidx, edges = [], {}, []
for (a, b), (m, w, mode, nm) in E.items():
    key = '/'.join(nm[:2])
    if key not in nidx: nidx[key] = len(names); names.append(key)
    edges.append([a, b, round(m), w, mode, nidx[key]])
json.dump({'stops': stops, 'names': names, 'edges': edges}, open(out, 'w', encoding='utf-8'), separators=(',', ':'), ensure_ascii=False)
print('stops', len(stops), 'edges', len(edges), 'route names', len(names))
