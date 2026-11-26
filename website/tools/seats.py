"""Seats per route for the traveler model: BTS T-100 June 2014, both directions combined in the analysis CSV.
seats per day per direction = June seats / 60 (30 days x 2 directions); empty = (June seats - June passengers) / 60."""
import sys, json, re
import pandas as pd
src_html, t100_csv, out = sys.argv[1], sys.argv[2], sys.argv[3]
html = open(src_html, encoding='utf-8').read()
D = json.loads(re.search(r'<script type="application/json" id="data">(.*?)</script>', html, re.S).group(1))
codes = [a[0] for a in D['airports']]
t = pd.read_csv(t100_csv)
look = {}
for a, b, s, p in zip(t.a, t.b, t.seats_june, t.passengers_june):
    look[frozenset((a, b))] = (s, p)
S, F = [], []
for r in D['routes']:
    s, p = look.get(frozenset((codes[r[0]], codes[r[1]])), (0, 0))
    S.append(round(s / 60, 1)); F.append(round(max(0, s - p) / 60, 1))
json.dump({'s': S, 'f': F}, open(out, 'w', encoding='utf-8'), separators=(',', ':'))
print('routes', len(S), 'with no June seats', sum(1 for x in S if x == 0))
