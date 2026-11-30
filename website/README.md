# AirLink Intelligence website (Version 1.9)

Everything for the project website: the two pages, the code and data they are built from, and the scripts that build
them. GitHub Pages serves this folder at https://nikhiljemili.github.io/airlink-intelligence/website/; the repository root
has a small `index.html` that redirects there.

| Page | What it does |
|---|---|
| `index.html` | The main site: network map, airport details, disruption simulator, "How travelers react" (traveler model with a day-by-day map), closing a whole area, rankings and regional results |
| `planner.html` | Trip planner: other ways to reach your destination when an airport is closed, by plane, car, or Amtrak trains and intercity buses |

Open either file in a browser (internet needed for the map library and the font). The two pages share the list of
closed airports when they are served from the same site, such as GitHub Pages.

## Folder contents

| Path | What it is |
|---|---|
| `index.html`, `planner.html` | The finished pages |
| `src/base_v16.html` | Version 1.6 of the site. It holds the map and all network data (`<script id="data">`: airports with degree, betweenness, communities, single closures, robustness, regional results) and the DB1B trips (`<script id="pax">`) |
| `src/base_v18.html` | The same page with its network data updated to the earlier Python version of the analysis notebook (made by `tools/make_base.py`) |
| `src/base_v19.html` | Version 1.8 with the communities of the final Julia notebook (made by `tools/make_base_v19.py`); the pages are built from this file |
| `src/abm_engine.js` | Traveler model: groups of travelers follow a contingency plan day by day (rebook, drive, use a nearby airport, wait, give up) and compete for empty seats; reopening orders |
| `src/abm_ui.js` | "How travelers react" panel: settings, results, backup airports, reopening order comparison, link with the planner |
| `src/abm_anim.js` | "Day by day on the map": animated replay with play, previous/next day, zoom, full screen and clickable airports |
| `src/area_ui.js` | "Close a whole area": storm and earthquake scenarios and a custom radius |
| `src/planner_tpl.html` | Trip planner page (data is filled in by the build) |
| `data/notebook_results.json` | Network results exported from the earlier Python version of the analysis notebook (`tools/export_notebook_results.py`) |
| `data/julia_communities.json` | The final notebook's community of each airport and its regional-impact results (`tools/julia_communities.py`) |
| `data/seats.json` | Seats and empty seats per route per day (BTS T-100, June 2014) |
| `data/amtrak_graph.json` | Amtrak stations and hops between them (Amtrak GTFS, feed of 19 Nov 2026) |
| `data/bus_graph.json` | Intercity bus stops and hops (UIUC Intercity Bus GTFS, 2025, about 70 operators) |
| `data/ground.json` | Trains and buses merged into one ground network for the planner |
| `tools/` | Scripts that make the data and build the pages (below) |

## Rebuilding

Use the project environment (`uv sync` in the repository root; the build scripts alone need only Python 3.9+ and
pandas). Run from any folder.

```
python3 website/tools/build_site.py       # website/index.html from src/base_v19.html + src/*.js + data/seats.json
python3 website/tools/build_planner.py    # website/planner.html from src/ + data/seats.json + data/ground.json
```

Both scripts reproduce the published pages byte for byte.

The data files only need remaking if their sources change:

```
python3 website/tools/seats.py website/src/base_v16.html data/t100_routes_2014.csv website/data/seats.json
python3 website/tools/amtrak_graph.py <extracted Amtrak GTFS folder> website/data/amtrak_graph.json
python3 website/tools/bus_graph.py <extracted Merged_GTFS_Feed folder> website/data/bus_graph.json
python3 website/tools/ground_graph.py     # merges the two into data/ground.json
```

- `seats.py` uses `data/t100_routes_2014.csv` (made by `src/legacy/analysis/step5_t100_check.py`): seats per day per direction = June seats / 60, empty
  seats = (June seats − June passengers) / 60.
- Amtrak GTFS: https://content.amtrak.com/content/gtfs/GTFS.zip. Amtrak updates it often, so a newer feed gives
  slightly different trips per week (checked: same 645 stations and train/bus labels; ride times match on 99% of hops).
- Intercity bus GTFS: https://github.com/UTEL-UIUC/intercity-bus-gtfs (`Merged_GTFS_Feed.zip`).
- `ground_graph.py` keeps stops in the Lower 48, drops hops with impossible speeds, sets a minimum ride time
  (65 mph by road for buses, 85 mph straight line for trains, because some feeds list placeholder times) and adds
  walking links between stops under 0.4 miles apart.

## Model notes

- Travelers: DB1B Market, April–June 2014, about 1.31 million trips a day. DB1B lists each airport pair once with both
  directions combined, so the model splits each pair half each way.
- Seats: June 2014 empty seats per route (T-100). Driving: 1.2 × straight-line distance at 52 mph, Lower 48 only.
- The trip planner uses estimated times, not timetables: flights at about 460 mph plus 35 minutes, 1 h 15 per
  connection, 2 hours at the airports; trains and buses use scheduled ride times plus 20 minutes at the first station
  and 45 minutes per change. Flights are the 2014 network; trains and buses are 2025–2026 schedules.
- Area scenarios are circles around a region, Lower 48 only. Hurricane Irma (2017), Hurricane Harvey (2017) and the
  January 2015 Northeast blizzard are the real events behind three of them; the rest are illustrations.

## Updating the network numbers

The network results on the site (degree, betweenness, rankings, communities, single closures, robustness and regional
impact) come from the team's analysis notebook. The final notebook (`project.ipynb`) is written in Julia; it is a port
of an earlier Python notebook, and the site was first built from that one (version 1.8). The steps are:

```
uv run python website/tools/export_notebook_results.py <python notebook>.ipynb website/data/notebook_results.json
python3 website/tools/make_base.py        # src/base_v16.html + data/notebook_results.json -> src/base_v18.html
uv run python website/tools/julia_communities.py   # -> data/julia_communities.json
python3 website/tools/make_base_v19.py    # src/base_v18.html + data/julia_communities.json -> src/base_v19.html
python3 website/tools/build_site.py
python3 website/tools/build_planner.py
```

- `export_notebook_results.py` runs the notebook in a fresh kernel with one extra cell at the end that saves the
  results the site needs; the notebook file is not changed. It also runs the notebook's removal procedure on the
  Lower 48 only, for the "Lower 48 only" chart.
- `make_base.py` first checks that the site and the notebook have the same network (airports, routes, degree,
  betweenness, communities and single-closure results) and stops if they differ. It then takes the notebook's values
  for airport locations, the removal curves (random = mean of 50 runs), regional impact (share of trips starting in a
  community that are lost, communities with at least 10 airports) and the community statistics, and updates the text
  that describes them.
- Version 1.8 is the first version built this way. Compared with 1.7: ATT is placed at Atmautluak, Alaska (it was
  matched to Austin, Texas); 55 airports come from airports-extended.dat (the site said 58); the random-removal curves
  are the mean of 50 runs (was 30); the regional chart uses the notebook's trip-based measure and now includes the
  Kodiak Island community; community stability is given as the modularity range over 20 seeds.
- `julia_communities.py` finds the Julia notebook's communities, which the notebook does not save to a file. It
  searches with NetworkX's Louvain plus the notebook's single-airport refinement pass and accepts a partition only if
  it reproduces everything the notebook prints about it: the time-zone make-up of all 13 communities (Table B3), the
  10 closures that are small nationally but severe regionally with both percentages (Table B5), Q = 0.386, agreement
  with time zones (NMI 0.592, ARI 0.365) and with the Python partition (NMI 0.94).
- `make_base_v19.py` takes that partition and updates each airport's community, the community table, the regional
  chart, the community statistics and the text about them. Version 1.9 compared with 1.8: 85 airports change
  community. Kodiak joins the Anchorage community (South & Interior Alaska), so closing it now costs 18% of that
  region's trips instead of 99.8%; Nome and Kotzebue form a new Northwest Alaska community; modularity is 0.386
  (0.384–0.386 over 20 seeds), NMI 0.592, ARI 0.365.
- What stays from the Python notebook: the network, centrality and single closures, which are identical in both
  notebooks, and the removal curves, including the "Lower 48 only" chart (the notebook's procedure, run by the export
  script). The targeted curves match the Julia notebook. The random curves (mean of 50 random orders) use Python's
  random numbers, so they differ slightly from the Julia notebook's: 96.3% / 91.6% / 84.1% of airports connected after 10 / 30 / 60 closures, against
  96.2% / 91.7% / 83.4% in the Julia notebook.

## Credits

Routes and airports: OpenFlights. Passengers, seats and tickets: U.S. Bureau of Transportation Statistics (T-100,
DB1B). Trains: Amtrak GTFS. Intercity buses: UIUC Intercity Bus GTFS (UTEL, University of Illinois). Neither GTFS
source states a licence. Map outlines: `us-atlas` and `world-atlas`. Charts and maps: D3.
