"""Run the analysis notebook and save the results the website needs as one JSON file.

Usage (from the repository root, inside the project environment):

    uv run python website/tools/export_notebook_results.py project.ipynb website/data/notebook_results.json

The notebook is executed in a fresh kernel with one extra cell appended at the end; the notebook file itself is not
changed. The extra cell reads the notebook's own variables (network ``G``, communities ``comm``, single closures
``q1``, regional impact ``q2``, removal curves ``curves`` ...) and also runs the notebook's removal procedure on the
Lower 48 only, which the notebook does not do itself. The output is read by ``make_base.py``.
"""
import sys
from pathlib import Path

import nbformat
from nbclient import NotebookClient

EXPORT_CELL = r'''
import json as _json
def _lower48_curves(runs=50):
    """Removal curves on the contiguous US, using the notebook's rules (largest connected part as a share of the
    Lower 48 network; targets recomputed after each closure; ties broken by airport code; random = mean of runs)."""
    H0 = G.copy()
    H0.remove_nodes_from([v for v in G if G.nodes[v]["lon"] < -130 or G.nodes[v]["lat"] < 24])  # Alaska, Hawaii, Pacific
    H0.remove_nodes_from([v for v in list(H0) if H0.degree(v) == 0])
    H0 = H0.subgraph(max(nx.connected_components(H0), key=len)).copy()
    n0 = H0.number_of_nodes()
    def run(kind, seed=0):
        H_ = H0.copy(); order = sorted(H0); random.Random(seed).shuffle(order); L = [1.0]
        for s_ in range(STEPS):
            if kind == "random":
                v_ = order[s_]
            elif kind == "degree":
                v_ = max(H_.degree, key=lambda x: (x[1], x[0]))[0]
            else:
                b_ = nx.betweenness_centrality(H_); v_ = max(b_, key=lambda x: (b_[x], x))
            H_.remove_node(v_)
            L.append(max(len(c) for c in nx.connected_components(H_)) / n0)
        return np.array(L)
    return n0, {"random": np.mean([run("random", s_) for s_ in range(runs)], 0),
                "degree": run("degree"), "betweenness": run("betweenness")}
_n48, _c48 = _lower48_curves()
_out = {
    "airports": {v: {"name": G.nodes[v]["name"], "city": G.nodes[v]["city"], "lat": float(G.nodes[v]["lat"]),
                     "lon": float(G.nodes[v]["lon"]), "zone": G.nodes[v]["zone"], "degree": int(deg[v]),
                     "btw": float(btw[v]), "comm": int(comm[v])} for v in NODES},
    "routes": sorted(sorted(e) for e in G.edges()),
    "fallback": list(fallback),
    "single": {v: [int(q1.at[v, "lost"]), int(q1.at[v, "detoured"]), q1.at[v, "effect"]] for v in NODES},
    "curves_all": {k: [float(x) for x in L] for k, (L, Ef) in curves.items()},
    "curves_lower48": {k: [float(x) for x in L] for k, L in _c48.items()}, "n_lower48": _n48,
    "q2": {v: [float(q2.at[v, "national % lost"]), float(q2.at[v, "worst community % lost"]),
               None if pd.isna(q2.at[v, "community"]) else int(q2.at[v, "community"])] for v in NODES},
    "q2_min_size": 10,
    "Q": float(Q), "Q_seed_range": [float(min(qs)), float(max(qs))], "nmi_zone": float(nmi_z), "ari_zone": float(ari_z),
    "random_runs": len(rand_runs),
}
_json.dump(_out, open(EXPORT_PATH, "w"), indent=0)
print("exported", len(_out["airports"]), "airports")
'''


def main(nb_path, out_path):
    nb_path, out_path = Path(nb_path).resolve(), Path(out_path).resolve()
    nb = nbformat.read(nb_path, as_version=4)
    nb.cells.append(nbformat.v4.new_code_cell(f"EXPORT_PATH = {str(out_path)!r}\n" + EXPORT_CELL))
    NotebookClient(nb, timeout=3600, kernel_name="python3",
                   resources={"metadata": {"path": str(nb_path.parent)}}).execute()
    print("wrote", out_path)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
