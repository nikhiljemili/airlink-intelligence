"""Find the Julia notebook's community partition and save it for the website (data/julia_communities.json).

Usage (from the repository root):

    uv run python website/tools/julia_communities.py

Why this script exists: the analysis notebook (project.ipynb, Julia) finds communities with its own Louvain code and
Julia's random numbers, and it does not save the partition to a file. This script searches for the same partition
with NetworkX's Louvain plus the notebook's single-airport refinement pass (seeds 0-299), keeps the partitions with
the notebook's 13 community sizes, and accepts one only if it reproduces everything the notebook prints about it:

* Table B3: the number of airports from each time zone in each of the 13 communities;
* Table B5: the 10 closures that are minor nationally but severe regionally, with both percentages (2 decimals);
* modularity Q = 0.386, NMI = 0.592 and ARI = 0.365 with time zones, NMI = 0.94 with the Python partition.

It stops with an error if no partition passes. The network (airports, routes, Python partition) is read from
data/notebook_results.json, which matches the Julia notebook exactly (605 airports, 2,883 routes, same degree,
betweenness and single closures).
"""
import collections
import json
import os
import random

import networkx as nx
from sklearn.metrics import adjusted_rand_score, normalized_mutual_info_score

HERE = os.path.dirname(os.path.abspath(__file__))
W = os.path.dirname(HERE)  # website/
RES, OUT = os.path.join(W, 'data', 'notebook_results.json'), os.path.join(W, 'data', 'julia_communities.json')
ZONES = ['Eastern', 'Central', 'Mountain', 'Pacific', 'Alaska', 'Hawaii–Aleutian']

# Printed by the Julia notebook (section B3, Table B3): airports per time zone in communities 0-12.
TABLE_B3 = [[0, 7, 61, 48, 0, 10], [93, 21, 0, 0, 0, 0], [54, 53, 4, 0, 0, 0], [0, 0, 0, 0, 68, 1],
            [0, 0, 0, 0, 52, 0], [0, 48, 3, 0, 0, 0], [0, 0, 0, 0, 30, 0], [0, 0, 0, 0, 28, 0],
            [7, 0, 0, 0, 0, 0], [0, 0, 0, 6, 0, 0], [0, 0, 0, 4, 0, 0], [0, 0, 0, 0, 3, 1], [0, 3, 0, 0, 0, 0]]
HUBS_B3 = ['DEN', 'CLT', 'ATL', 'ANC', 'BET', 'DFW', 'OME', 'JNU', 'HPN', 'DHB', 'BFI', 'DUT', 'PIR']  # first hub
# Printed by the Julia notebook (section B4, Table B5): closure -> (national % lost, worst community % lost).
TABLE_B5 = {'KTN': (3.66, 41.74), 'JNU': (3.33, 38.05), 'OTZ': (2.67, 28.5), 'OME': (2.33, 24.9),
            'DFW': (3.66, 23.44), 'ANI': (2.99, 18.79), 'MCG': (1.0, 6.35), 'IAH': (0.67, 4.32),
            'KCC': (0.34, 3.87), 'KWN': (0.34, 2.13)}


def refine(G, part, rng):
    """The notebook's final pass: move single airports to the neighbouring community with the largest gain."""
    com, k, m2 = dict(part), dict(G.degree()), 2 * G.number_of_edges()
    tot = collections.Counter()
    for v in G:
        tot[com[v]] += k[v]
    moved = True
    while moved:
        moved = False
        nodes = list(G)
        rng.shuffle(nodes)
        for i in nodes:
            ci, wc = com[i], collections.Counter(com[j] for j in G[i])
            tot[ci] -= k[i]
            best, gain = ci, wc.get(ci, 0) - tot[ci] * k[i] / m2
            for c, w in wc.items():
                g = w - tot[c] * k[i] / m2
                if g > gain + 1e-12:
                    best, gain = c, g
            tot[best] += k[i]
            com[i] = best
            moved |= best != ci
    return com


def components(H):
    """Airport -> component number."""
    return {v: n for n, c in enumerate(nx.connected_components(H)) for v in c}


def closure_counts(G):
    """For each closed airport v: origin u -> (destinations reachable before, reachable after)."""
    lab0 = components(G)
    size0 = collections.Counter(lab0.values())
    out = {}
    for v in G:
        H = G.copy()
        H.remove_node(v)
        lab = components(H)
        size = collections.Counter(lab.values())
        out[v] = {u: (size0[lab0[u]] - 1 - (lab0[u] == lab0[v]), size[lab[u]] - 1) for u in H}
    return out


def regional(G, comm, counts, min_size=10):
    """The notebook's Q2 measure. Airport -> [national % lost, worst community % lost, that community]."""
    size = collections.Counter(comm.values())
    regions = sorted(c for c in size if size[c] >= min_size)
    out = {}
    for v in sorted(G):
        P = counts[v]
        trips = sum(a for a, b in P.values())
        nat = 100 * sum(a - b for a, b in P.values()) / trips if trips else 0.0
        worst, wc = 0.0, None
        for c in regions:
            t = sum(P[u][0] for u in P if comm[u] == c)
            if t:
                share = 100 * sum(P[u][0] - P[u][1] for u in P if comm[u] == c) / t
                if share > worst:
                    worst, wc = share, c
        out[v] = [nat, worst, wc]
    return out


def main():
    R = json.load(open(RES, encoding='utf-8'))
    G = nx.Graph()
    G.add_nodes_from(R['airports'])
    G.add_edges_from(R['routes'])
    zone = {v: R['airports'][v]['zone'] for v in G}
    sizes = sorted((sum(r) for r in TABLE_B3), reverse=True)
    found = {}
    for seed in range(300):
        part = {v: i for i, c in enumerate(nx.community.louvain_communities(G, seed=seed)) for v in c}
        part = refine(G, part, random.Random(seed))
        groups = collections.defaultdict(set)
        for v, c in part.items():
            groups[c].add(v)
        if sorted(map(len, groups.values()), reverse=True) == sizes:
            found.setdefault(frozenset(frozenset(g) for g in groups.values()), seed)
    print(f'{len(found)} candidate partition(s) with the notebook\'s community sizes')
    counts = closure_counts(G)
    vs = sorted(G)
    for groups, seed in found.items():
        # number the communities as the notebook does: by size, ties by first hub (highest degree, then code)
        hub = lambda g: sorted(g, key=lambda v: (-G.degree(v), v))[0]
        order = sorted(groups, key=lambda g: (-len(g), HUBS_B3.index(hub(g)) if hub(g) in HUBS_B3 else 99))
        comm = {v: n for n, g in enumerate(order) for v in g}
        b3 = [[sum(zone[v] == z for v in g) for z in ZONES] for g in order]
        q2 = regional(G, comm, counts)
        b5 = {v: (round(r[0], 2), round(r[1], 2)) for v, r in q2.items()
              if 0 < r[0] < 5 and r[1] >= 2 and r[1] >= 5 * r[0]}
        Q = nx.community.modularity(G, order)
        nmi = normalized_mutual_info_score([zone[v] for v in vs], [comm[v] for v in vs])
        ari = adjusted_rand_score([zone[v] for v in vs], [comm[v] for v in vs])
        nmi_py = normalized_mutual_info_score([R['airports'][v]['comm'] for v in vs], [comm[v] for v in vs])
        checks = {'Table B3': b3 == TABLE_B3 and [hub(g) for g in order] == HUBS_B3, 'Table B5': b5 == TABLE_B5,
                  'Q = 0.386': round(Q, 3) == 0.386, 'NMI 0.592': round(nmi, 3) == 0.592,
                  'ARI 0.365': round(ari, 3) == 0.365, 'NMI with Python 0.94': round(nmi_py, 2) == 0.94}
        print(f'seed {seed}: ' + ', '.join(f'{k} {"ok" if ok else "NO"}' for k, ok in checks.items()))
        if all(checks.values()):
            json.dump({'source': 'Julia notebook project.ipynb, best of 20 Louvain seeds (reproduced and checked by '
                                 'website/tools/julia_communities.py)',
                       'Q': Q, 'Q_seed_range_printed': [0.384, 0.386], 'nmi_zone': nmi, 'ari_zone': ari,
                       'comm': {v: comm[v] for v in vs}, 'q2': q2, 'q2_min_size': 10},
                      open(OUT, 'w', encoding='utf-8'), indent=0, ensure_ascii=False)
            print('wrote', OUT)
            return
    raise SystemExit('no partition reproduces the notebook')


if __name__ == '__main__':
    main()
