# Website

This folder holds everything for the project website: the two pages, the code and data they are built from, and the scripts that build them. GitHub Pages serves this folder at https://nikhiljemili.github.io/airlink-intelligence/website/, and the small index.html at the root of the repository sends visitors here.

## The two pages

**index.html**  
The main site. It has the network map, the airport details, the disruption simulator, the traveler model with a day-by-day map (How travelers react), closing a whole area, and the rankings and regional results.

**planner.html**  
The trip planner. It shows other ways to reach a destination when an airport is closed, by plane, car, Amtrak train or intercity bus.

Both pages can be opened directly in a browser, which needs internet for the map library and the font. When they are served from the same site, such as GitHub Pages, they share the list of closed airports.

## What is in this folder

**src/base_v16.html**  
Version 1.6 of the site. It holds the map, all of the network data and the DB1B traveler counts.

**src/base_v18.html**  
Version 1.8, with the network data updated to the earlier Python version of the analysis notebook.

**src/base_v19.html**  
Version 1.9, with the communities of the final Julia notebook. The pages are built from this file.

**src/abm_engine.js**  
The traveler model. Groups of travelers follow a contingency plan day by day (rebook, drive, use a nearby airport, wait or give up) and compete for empty seats.

**src/abm_ui.js**  
The How travelers react panel, with the settings, the results, the backup airports, the comparison of reopening orders and the link to the planner.

**src/abm_anim.js**  
The day-by-day map, with play, previous and next day, zoom, full screen and clickable airports.

**src/area_ui.js**  
Close a whole area, with the storm and earthquake scenarios and a custom radius.

**src/planner_tpl.html**  
The trip planner page before its data are filled in.

**data/**  
The data the pages use: the network results and communities from the analysis notebook, the seats per route from T-100, and the Amtrak, bus and combined ground networks for the planner.

**tools/**  
The scripts that make the data and build the pages.

## Rebuilding the pages

The build scripts only need Python 3.9 or newer with pandas, or the Python environment in pyproject.toml. build_site.py builds index.html and build_planner.py builds planner.html, and both reproduce the published pages exactly.

The data files only need to be remade if their sources change. seats.py makes the seats per route from data/t100_routes_2014.csv. The seats per day in each direction are the June seats divided by 60, and the empty seats are the June seats minus the June passengers, divided by 60. amtrak_graph.py and bus_graph.py turn the Amtrak and intercity bus schedules into networks, and ground_graph.py merges them. It keeps the stops in the Lower 48, drops hops with impossible speeds, sets a minimum ride time (65 mph by road for buses and 85 mph in a straight line for trains, because some schedules list placeholder times) and adds walking links between stops that are less than 0.4 miles apart.

The Amtrak schedule comes from https://content.amtrak.com/content/gtfs/GTFS.zip. Amtrak updates it often, so a newer file gives slightly different trips per week, although we checked that the stations stay the same and the ride times match on 99% of hops. The bus schedules come from https://github.com/UTEL-UIUC/intercity-bus-gtfs.

## Model notes

The travelers come from DB1B Market for April to June 2014, about 1.31 million trips a day. DB1B lists each airport pair once with both directions combined, so the model splits each pair half each way. The seats are the June 2014 empty seats per route from T-100. Driving is 1.2 times the straight-line distance at 52 mph, and only in the Lower 48.

The trip planner uses estimated times instead of timetables. Flights are about 460 mph plus 35 minutes, with 1 hour 15 minutes for each connection and 2 hours at the airports. Trains and buses use their scheduled ride times, plus 20 minutes at the first station and 45 minutes for each change. The flights are the 2014 network, while the trains and buses are 2025 to 2026 schedules.

The area scenarios are circles around a region, only in the Lower 48. Hurricane Irma (2017), Hurricane Harvey (2017) and the January 2015 Northeast blizzard are the real events behind three of them, and the rest are illustrations.

## Updating the network numbers

The network results on the site come from our analysis notebook. The final notebook is written in Julia, and it is a version of an earlier Python notebook that the site was first built from (version 1.8). For version 1.8, export_notebook_results.py ran the Python notebook and saved its results, and make_base.py put them into the page after checking that the network is the same.

The Julia notebook does not save its communities to a file, so julia_communities.py finds them again and only accepts them if they reproduce everything the notebook prints about them: the time-zone makeup of all 13 communities, the 10 regional cases with both percentages, the modularity and the agreement with time zones. make_base_v19.py then updates each airport's community, the community table, the regional chart and the text about them (version 1.9).

Compared with version 1.8, 85 airports change community. Kodiak joins the Anchorage community (South and Interior Alaska), so closing it now costs 18% of that region's trips instead of 99.8%, and Nome and Kotzebue form a new Northwest Alaska community. Modularity is 0.386 (0.384 to 0.386 over 20 seeds), with NMI 0.592 and ARI 0.365 against time zones.

The network, centrality and single closures are the same in both notebooks, so they stay as they were. The removal curves, including the Lower 48 chart, also come from the Python version. The targeted curves match the Julia notebook, while the random curves use Python's random numbers, so they differ slightly: 96.3%, 91.6% and 84.1% of airports stay connected after 10, 30 and 60 random closures, against 96.2%, 91.7% and 83.4% in the Julia notebook.

## Credits

Routes and airports come from OpenFlights. Passengers, seats and tickets come from the U.S. Bureau of Transportation Statistics (T-100 and DB1B). Trains come from Amtrak GTFS and intercity buses from the UIUC Intercity Bus GTFS (UTEL, University of Illinois). Neither schedule source states a licence. The map outlines come from us-atlas and world-atlas, and the charts and maps are made with D3.
