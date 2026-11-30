# Earlier work (legacy)

This folder keeps our first version of the analysis and the first demo app, from before the analysis was redone in `project.ipynb`. The final results are in the notebook. We keep these files because the website and the data README still use two of the scripts, and because they show how the project developed.

| Path | What it is | Still used? |
|---|---|---|
| `analysis/download_openflights.py`, `analysis/step1_*.py` – `step4_*.py` | First version of the network analysis: filtering, centrality and robustness, communities and regional impact, backup pairs. Outputs (`*.csv`, figures in `out/`) are kept next to them | No, replaced by the notebook |
| `analysis/step5_t100_check.py` | Checks the network against BTS T-100 and writes `data/t100_routes_2014.csv` | Yes: the website's seat data are built from its output |
| `analysis/step6_db1b_trips.py` | Turns the BTS DB1B ticket sample into door-to-door trips (`data/db1b_itineraries_2014q2.csv`) | Yes: the website's traveler counts were built from its output |
| `airlink_app/` | The first demo, a Python/Streamlit app | No, replaced by the website |

## Running them

Use the project environment with the extra `legacy` group (it adds adjustText for figure labels):

```
uv run --group legacy python src/legacy/analysis/download_openflights.py   # OpenFlights files into src/legacy/analysis/data/
uv run --group legacy python src/legacy/analysis/step1_filter.py           # then step1_missing, step1_build, step2_level1, ... in order
uv run --group legacy python src/legacy/analysis/step5_t100_check.py       # needs the T-100 zip in data/
uv run --group legacy python src/legacy/analysis/step6_db1b_trips.py       # needs the DB1B zip in data/ (see data/README.md)
```

Steps 3–5 read the app's tables in `airlink_app/app_data/`. The Streamlit app has its own requirements: `uv run --with-requirements src/legacy/airlink_app/requirements.txt streamlit run src/legacy/airlink_app/app.py`.
