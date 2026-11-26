"""Build a compact intercity-bus graph from the UIUC Intercity Bus GTFS (Merged_GTFS_Feed, 2025).
Usage: python3 -I bus_graph.py <extracted feed dir> <out.json>
Edges: consecutive stops on a trip -> min ride minutes, trips per week, operator/route name."""
import sys, json, pandas as pd
src, out = sys.argv[1], sys.argv[2]
rd = lambda f, **k: pd.read_csv(f"{src}/{f}", dtype=str, **k)
ag = rd('agency.txt'); rt = rd('routes.txt'); tr = rd('trips.txt'); st = rd('stops.txt'); cal = rd('calendar.txt')
stt = rd('stop_times.txt', usecols=['trip_id', 'arrival_time', 'departure_time', 'stop_id', 'stop_sequence'])
W = ['monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday']
cal['w'] = cal[W].astype(int).sum(axis=1)
cal = cal[cal.end_date.astype(int) >= 20250101]
tr = tr.merge(cal[['service_id', 'w']], on='service_id').merge(rt[['route_id', 'agency_id']], on='route_id').merge(ag[['agency_id', 'agency_name']], on='agency_id')
tr = tr[tr.w > 0]
def mins(s):
    h, m, x = (int(v) for v in s.split(':')); return h * 60 + m + x / 60
stt = stt[stt.trip_id.isin(tr.trip_id)].copy()
stt['seq'] = stt.stop_sequence.astype(int); stt = stt.sort_values(['trip_id', 'seq'])
stt = stt.dropna(subset=['arrival_time', 'departure_time'])   # untimed stops are skipped
stt['arr'] = stt.arrival_time.map(mins); stt['dep'] = stt.departure_time.map(mins)
tinfo = tr.set_index('trip_id')[['w', 'agency_name']]
E = {}
for tid, g in stt.groupby('trip_id', sort=False):
    w, an = tinfo.loc[tid]
    s, a, d = g.stop_id.tolist(), g.arr.tolist(), g.dep.tolist()
    for k in range(len(s) - 1):
        dt = a[k + 1] - d[k]
        if not dt > 0 or s[k] == s[k + 1]: continue
        e = E.setdefault((s[k], s[k + 1]), [1e9, 0, set()]); e[0] = min(e[0], dt); e[1] += int(w); e[2].add(an)
used = {x for k in E for x in k}
st = st[st.stop_id.isin(used)]
names = sorted({n for e in E.values() for n in e[2]})
ni = {n: i for i, n in enumerate(names)}
J = {'stops': [[r.stop_id, r.stop_name, round(float(r.stop_lat), 5), round(float(r.stop_lon), 5)] for r in st.itertuples()],
     'names': names,
     'edges': [[a, b, round(v[0]), v[1], 'B', ni[sorted(v[2])[0]]] for (a, b), v in E.items()]}
json.dump(J, open(out, 'w', encoding='utf-8'), separators=(',', ':'), ensure_ascii=False)
print('stops', len(J['stops']), 'edges', len(J['edges']), 'operators', len(names))
