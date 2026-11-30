"""Make src/base_v19.html: the v1.8 page (src/base_v18.html) with the communities of the Julia analysis notebook.

Usage (from the repository root):

    uv run python website/tools/julia_communities.py   # writes data/julia_communities.json
    python3 website/tools/make_base_v19.py

Version 1.8 used the communities of the earlier Python notebook. The Julia notebook (project.ipynb) has the same
network, centrality, closures and backup pairs, but its Louvain code finds a slightly better partition (Q = 0.386)
that cuts Alaska differently: Kodiak joins the Anchorage community, and Nome and Kotzebue form their own. This script
takes that partition and updates everything on the page that depends on it: each airport's community, the community
table (size, hubs, main time zone, airlines inside), the regional-impact chart (share of trips starting in a
community that are lost, communities with at least 10 airports), modularity, its range over 20 seeds and agreement
with time zones, and the page text about them. The traveler model, robustness curves and everything else stay as in
v1.8. src/base_v18.html is not changed.
"""
import collections
import csv
import json
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
W = os.path.dirname(HERE)  # website/
ROOT = os.path.dirname(W)
P = lambda *a: os.path.join(W, *a)
SRC, OUT, JUL = P('src', 'base_v18.html'), P('src', 'base_v19.html'), P('data', 'julia_communities.json')
ROUTES = os.path.join(ROOT, 'src', 'legacy', 'airlink_app', 'app_data', 'routes.csv')    # airlines per route
AIRPORTS = os.path.join(ROOT, 'src', 'legacy', 'airlink_app', 'app_data', 'airports.csv')  # IANA time zones
NAMES = {'DL': 'Delta', 'US': 'US Airways', 'AA': 'American', 'UA': 'United', 'WN': 'Southwest',
         'AS': 'Alaska Airlines', 'B6': 'JetBlue', 'F9': 'Frontier', 'NK': 'Spirit', 'G4': 'Allegiant',
         'VX': 'Virgin America', 'HA': 'Hawaiian'}  # the airlines the site names (as in step3_airlines_regional.py)
# Name and colour of each Julia community (numbered as in the notebook's Table B3). Unchanged communities keep their
# v1.8 name and colour; community 3 gains Kodiak and loses Nome/Kotzebue, which form the new community 6.
STYLE = {0: ('West', '#1E6BFF'), 1: ('East Coast', '#FF2E93'), 2: ('Midwest–Southeast', '#7C3AED'),
         3: ('South & Interior Alaska', '#16A765'), 4: ('Yukon-Kuskokwim, AK', '#E0B000'),
         5: ('Texas', '#FF9500'), 6: ('Northwest Alaska', '#B5651D'), 7: ('Southeast Alaska', '#00A6B4'),
         8: ('Cape Cod & islands', '#9AA3AD'), 9: ('San Juan Islands seaplanes', '#9AA3AD'),
         10: ('Puget Sound commuter', '#9AA3AD'), 11: ('Aleutians, AK', '#9AA3AD'),
         12: ('Eastern South Dakota', '#9AA3AD')}


def data_block(html):
    """Return (start, end, parsed JSON) of the <script id="data"> block."""
    m = re.search(r'<script type="application/json" id="data">(.*?)</script>', html, re.S)
    return m.start(1), m.end(1), json.loads(m.group(1))


def rep(s, old, new, count=1):
    """Replace text that must occur exactly `count` times."""
    n = s.count(old)
    assert n == count, f'expected {count} x {old[:60]!r}, found {n}'
    return s.replace(old, new)


def communities(D, comm):
    """Community table rows, computed the same way as the v1.8 table (checked against it in check_method)."""
    deg = {a[0]: a[6] for a in D['airports']}
    btw = {a[0]: a[7] for a in D['airports']}
    tzdb = {r['iata']: r['tzdb'] for r in csv.DictReader(open(AIRPORTS, encoding='utf-8'))}
    tzdb['ATT'] = 'America/Anchorage'  # the ATT fix (Atmautluak, Alaska)
    routes = list(csv.DictReader(open(ROUTES, encoding='utf-8')))
    rows = []
    for c in sorted(set(comm.values())):
        mem = [v for v in comm if comm[v] == c]
        tz = collections.Counter(tzdb.get(v, '').split('/')[-1].replace('_', ' ') for v in mem).most_common(1)[0]
        inside = [r for r in routes if comm[r['src']] == c and comm[r['dst']] == c]
        al = collections.Counter(a for r in inside for a in set(r['airlines'].split()) if a in NAMES)
        top = sorted(al.items(), key=lambda t: (-t[1], t[0]))[:2]
        rows.append({'id': c, 'name': STYLE[c][0], 'color': STYLE[c][1], 'size': len(mem),
                     'hubs': ' '.join(sorted(mem, key=lambda v: (-deg[v], -btw[v], v))[:4]),
                     'tz': tz[0], 'tzShare': round(tz[1] / len(mem), 2), 'routesInside': len(inside),
                     'topAirlines': [[NAMES[a], round(100 * n / len(inside))] for a, n in top]})
    return rows


def check_method(D):
    """The table method must reproduce the v1.8 table for the v1.8 partition (hub order may differ only in ties)."""
    old = {a[0]: a[11] for a in D['airports']}
    for new, was in zip(communities(D, old), D['communities']):
        for k in ('size', 'tz', 'tzShare', 'routesInside', 'topAirlines'):
            assert new[k] == was[k], f'community {was["id"]} {k}: {new[k]} vs {was[k]}'
        if was['size'] >= 10:  # same four hubs (ties in degree and betweenness may be ordered differently)
            assert set(new['hubs'].split()) == set(was['hubs'].split()), f'community {was["id"]} hubs'


def main():
    s = open(SRC, encoding='utf-8').read()
    J = json.load(open(JUL, encoding='utf-8'))
    a, b, D = data_block(s)
    check_method(D)
    print('community table method reproduces v1.8 for the v1.8 partition')
    comm = J['comm']
    assert set(comm) == {x[0] for x in D['airports']}, 'airport sets differ'
    moved = [x[0] for x in D['airports'] if x[11] != comm[x[0]]]
    old_members = collections.defaultdict(set)
    for x in D['airports']:
        old_members[x[11]].add(x[0])
    old_hubs = {frozenset(old_members[c['id']]): c['hubs'] for c in D['communities']}
    for x in D['airports']:
        x[11] = comm[x[0]]
    D['communities'] = communities(D, comm)
    for c in D['communities']:  # same airports as a v1.8 community: keep its hub list (ties ordered as before)
        mem = frozenset(v for v in comm if comm[v] == c['id'])
        c['hubs'] = old_hubs.get(mem, c['hubs'])
    rows = [[c, r[2], round(r[1], 1), round(r[0], 3), D['single'][c][3]] for c, r in J['q2'].items() if r[2] is not None]
    rows.sort(key=lambda r: (-r[2], r[0]))
    D['q2'] = rows[:50]
    codes = [x[0] for x in D['airports']]
    inside = sum(comm[codes[r[0]]] == comm[codes[r[1]]] for r in D['routes'])
    lo, hi = J['Q_seed_range_printed']
    D['q2stats'].update({'Q': round(J['Q'], 3), 'nComm': len(D['communities']), 'qRange': f'{lo:.3f}–{hi:.3f}',
                         'nmiTz': round(J['nmi_zone'], 3), 'ariTz': round(J['ari_zone'], 3),
                         'insidePct': round(100 * inside / len(D['routes'])), 'minSize': J['q2_min_size']})
    print(f'{len(moved)} airports change community; q2 top {D["q2"][:4]}; stats {D["q2stats"]}')
    for c in D['communities']:
        print(' ', c)
    block = json.dumps(D, separators=(',', ':'), ensure_ascii=False).replace('</', '<\\/')
    s = s[:a] + block + s[b:]
    s = rep(s, """Regions are communities with at least 10 airports; an arrow (ANC → Kodiak Island) means the hardest-hit region
          is not the airport’s own.""", """Regions are communities with at least 10 airports.""")
    s = rep(s, '(Bethel, Juneau and Ketchikan, Anchorage and Fairbanks)',
            '(Bethel, Juneau and Ketchikan, Nome and Kotzebue, Anchorage and Fairbanks)')
    s = rep(s, 'const pick = ["ADQ", "ANC", "BET", "KTN", "JNU", "FAI", "DFW", "ANI", "DEN", "AKN", "ATL", "IAH"];',
            'const pick = ["ANC", "BET", "KTN", "JNU", "FAI", "OTZ", "OME", "DFW", "ANI", "DEN", "ADQ", "ATL"];')
    s = rep(s, 'const x = d3.scaleLinear().domain([0, 100]).range([0, w]);',
            'const x = d3.scaleLinear().domain([0, 60]).range([0, w]);')
    open(OUT, 'w', encoding='utf-8', newline='').write(s)
    print('wrote', OUT, len(s.encode('utf-8')), 'bytes')


if __name__ == '__main__':
    main()
