"""Make src/base_v18.html: the v1.6 page (src/base_v16.html) with its network data updated to the analysis notebook.

Usage (from any folder):

    python3 website/tools/make_base.py            # reads data/notebook_results.json (from export_notebook_results.py)

What it does:
1. Checks that the website and the notebook have the same network: airports, routes, degree, betweenness,
   communities and single-closure results. It stops with an error if any of them differ.
2. Takes the notebook's values where the two differ: airport locations (the ATT fix), random-removal curves
   (mean of 50 runs), Lower 48 curves (the notebook's procedure), regional impact (share of trips starting in a
   community that are lost, communities with at least 10 airports), modularity range over seeds, and agreement with
   time zones.
3. Updates the page text that describes these results.

src/base_v16.html is not changed.
"""
import json
import os
import re

HERE = os.path.dirname(os.path.abspath(__file__))
W = os.path.dirname(HERE)  # website/
P = lambda *a: os.path.join(W, *a)

SRC, OUT, RES = P('src', 'base_v16.html'), P('src', 'base_v18.html'), P('data', 'notebook_results.json')


def data_block(html):
    """Return (start, end, parsed JSON) of the <script id="data"> block."""
    m = re.search(r'<script type="application/json" id="data">(.*?)</script>', html, re.S)
    return m.start(1), m.end(1), json.loads(m.group(1))


def check_same_network(D, R):
    """Stop if the website's network results differ from the notebook's. Returns the number of airports checked."""
    codes = [a[0] for a in D['airports']]
    assert set(codes) == set(R['airports']), 'airport sets differ'
    ours = sorted(sorted((codes[r[0]], codes[r[1]])) for r in D['routes'])
    assert ours == R['routes'], 'route sets differ'
    for a in D['airports']:
        t = R['airports'][a[0]]
        assert a[6] == t['degree'], f'degree differs for {a[0]}'
        assert abs(a[7] - t['btw']) < 1e-4, f'betweenness differs for {a[0]}'
        assert a[11] == t['comm'], f'community differs for {a[0]}'
    for c, v in D['single'].items():
        lost, det, effect = R['single'][c]
        assert (v[0], v[1], v[5].lower()) == (lost, det, effect.lower()), f'single closure differs for {c}'
    return len(codes)


def curve(xs):
    """Shares (0-1) to percentages with two decimals, as stored on the site."""
    return [round(100 * x, 2) for x in xs]


def update_data(D, R):
    """Replace the website values that differ from the notebook. Returns a list of what changed."""
    log = []
    zone_region = {'Alaska': 'Alaska'}
    size = {int(c['id']): int(c['size']) for c in D['communities']}
    for a in D['airports']:
        t = R['airports'][a[0]]
        if abs(a[4] - t['lat']) > 0.01 or abs(a[5] - t['lon']) > 0.01:
            old = a[:6]
            a[1], a[2] = t['name'], t['city']
            a[3] = zone_region.get(t['zone'], a[3])
            a[4], a[5] = round(t['lat'], 4), round(t['lon'], 4)
            log.append(f'airport {a[0]}: {old} -> {a[:6]}')
            for c in D['communities']:  # its time zone now matches an Alaska community's main zone
                if int(c['id']) == a[11] and c['tz'] == 'Anchorage' and a[3] == 'Alaska':
                    c['tzShare'] = round(min(1.0, c['tzShare'] + 1 / size[a[11]]), 2)
                    log.append(f"community {c['id']} main time zone share -> {c['tzShare']}")
    runs = R['random_runs']
    for scope, cur in (('All US domestic', R['curves_all']), ('Lower 48 only', R['curves_lower48'])):
        get = lambda word: next(v for k, v in cur.items() if word in k)
        D['robust'][scope] = {'Highest betweenness first': curve(get('betweenness')),
                              'Highest degree first': curve(get('degree')),
                              f'Random (mean of {runs})': curve(get('random'))}
        log.append(f'robustness {scope}: replaced (random = mean of {runs})')
    rows = []
    for c, (nat, worst, comm) in R['q2'].items():
        if comm is not None:
            rows.append([c, comm, round(worst, 1), round(nat, 3), D['single'][c][3]])
    rows.sort(key=lambda r: (-r[2], r[0]))
    D['q2'] = rows[:50]
    log.append(f'regional impact: {len(D["q2"])} rows, top {D["q2"][:3]}')
    lo, hi = R['Q_seed_range']
    D['q2stats'].update({'Q': round(R['Q'], 3), 'qRange': f'{lo:.3f}–{hi:.3f}', 'nmiTz': round(R['nmi_zone'], 3),
                         'ariTz': round(R['ari_zone'], 3), 'minSize': R['q2_min_size']})
    D['q2stats'].pop('stability', None)
    spare = iter(['#B5651D', '#5B8C2A', '#C2410C'])  # colours for communities that become regions (were grey)
    for c in D['communities']:
        if int(c['size']) >= R['q2_min_size'] and c['color'].upper() == '#9AA3AD':
            c['color'] = next(spare)
            log.append(f"community {c['id']} ({c['name']}) is now a region: colour {c['color']}")
    log.append(f"community stats: {D['q2stats']}")
    return log


def rep(s, old, new, count=1):
    """Replace text that must occur exactly `count` times."""
    n = s.count(old)
    assert n == count, f'expected {count} x {old[:60]!r}, found {n}'
    return s.replace(old, new)


def update_text(s, R, runs, l48_note):
    """Update the page text that describes the changed results."""
    s = rep(s, '(58, mostly small Alaska villages)', f"({len(R['fallback'])}, mostly small Alaska villages)")
    s = rep(s, """For single-airport closures: the share of one region’s airports that get cut off
          (colored bar) next to the share of all US trips lost (gray bar). Regions are communities with at least 20 airports.""",
            """For single-airport closures: the share of trips starting in one region that are lost (colored bar)
          next to the share of all US trips lost (gray bar). A trip is a pair of airports, as in the closure results.
          Regions are communities with at least 10 airports; an arrow (ANC → Kodiak Island) means the hardest-hit region
          is not the airport’s own.""")
    s = rep(s, """Tiny communities (3–12 airports) are left out of the regional measure, because losing one of three
            airports would read as 33%.""",
            """Tiny communities (3–7 airports) are left out of the regional measure, because a closure next to one of
            them would read as a huge regional loss.""")
    s = rep(s, """Results were stable across 20 random runs
      (average agreement NMI = ${st.stability}).""",
            """Across 20 random seeds, modularity ranged from
      ${st.qRange}, and the communities shown are from the best run.""")
    s = rep(s, '(NMI = ${st.nmiTz}, where 1 would be a perfect match)',
            '(NMI = ${st.nmiTz} and ARI = ${st.ariTz}, where 1 would be a perfect match)')
    s = rep(s, 'c.size >= 20', 'c.size >= 10', 3)
    s = rep(s, 'Small groups (3–12 airports)', 'Small groups (3–7 airports)')
    s = rep(s, 'const pick = ["BET", "KTN", "JNU", "ANC", "FAI", "DFW", "ANI", "DEN", "AKN", "ATL", "OTZ", "IAH"];',
            'const pick = ["ADQ", "ANC", "BET", "KTN", "JNU", "FAI", "DFW", "ANI", "DEN", "AKN", "ATL", "IAH"];')
    s = rep(s, 'const x = d3.scaleLinear().domain([0, 55]).range([0, w]);',
            'const x = d3.scaleLinear().domain([0, 100]).range([0, w]);')
    s = rep(s, '"% of its region’s airports cut off"', '"% of its region’s trips lost"')
    s = rep(s, '.text(r => r[2].toFixed(0) + "%");', '.text(r => (r[2] > 99.5 && r[2] < 100 ? r[2].toFixed(1) : r[2].toFixed(0)) + "%");')
    s = rep(s, '.text(r => `${r[0]} · ${CBY[r[1]].name}`);',
            '.text(r => `${r[0]} ${BY[r[0]].comm === r[1] ? "·" : "→"} ${CBY[r[1]].name}`);')
    s = rep(s, '"Random (mean of 30)": "#16A765"', f'"Random (mean of {runs})": "#16A765"')
    s = rep(s, """in the Lower 48
          alone, degree and betweenness targeting perform about the same.""", f"""in the Lower 48
          alone, {l48_note}""")
    return s


def lower48_note(D):
    """One sentence comparing degree and betweenness targeting in the Lower 48, from the new curves."""
    c = D['robust']['Lower 48 only']
    d, b = c['Highest degree first'], c['Highest betweenness first']
    gap = max(abs(x - y) for x, y in zip(d[:31], b[:31]))
    if gap <= 10:
        return 'degree and betweenness targeting perform about the same.'
    worse = 'betweenness' if sum(b[:31]) < sum(d[:31]) else 'degree'
    return (f'{worse} targeting does more damage (after 10 closures {round(b[10])}% of airports stay connected by '
            f'betweenness, {round(d[10])}% by degree).')


def main():
    s = open(SRC, encoding='utf-8').read()
    R = json.load(open(RES, encoding='utf-8'))
    a, b, D = data_block(s)
    n = check_same_network(D, R)
    print(f'same network as the notebook: {n} airports, {len(D["routes"])} routes, degree, betweenness, communities, '
          f'single closures')
    for line in update_data(D, R):
        print(' ', line)
    block = json.dumps(D, separators=(',', ':'), ensure_ascii=False).replace('</', '<\\/')
    s = s[:a] + block + s[b:]
    s = update_text(s, R, R['random_runs'], lower48_note(D))
    open(OUT, 'w', encoding='utf-8', newline='').write(s)
    print('wrote', OUT, len(s.encode('utf-8')), 'bytes')


if __name__ == '__main__':
    main()
