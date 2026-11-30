# AirLink Intelligence

CAP 6318 team project. Team: Trung Hieu Le, Zongyou Xiang and Sri Nikhil Jemili

## Summary

This project studies how airport closures affect the 2014 US domestic airline network of 605 airports and 2,883 routes, and asks which closures only force detours, which ones leave places unreachable, and how a closure can look small for the whole country but be severe for one region. Besides the network analysis, we also built an agent-based model of real travelers, based on BTS DB1B and T-100 databases that provide itinerary and passenger information, to see how people react while airports are closed and which reopening order gets them moving again. All of the results can be explored on our website, which has a closure simulator, the traveler model and a trip planner.

## How to run everything

### What is in the repository

**README.md**  
This file. It gives the summary of the project, the key findings, what is in the repository and how to run everything.

**project.ipynb**  
The analysis notebook, written in Julia 1.12. It contains the introduction, methods, verification, results, discussion and conclusion.

**src/**  
The source code. src/airlink_analysis.jl holds the same code as the notebook in one script, with docstrings and tests. src/legacy keeps our earlier scripts and our first app.

**Project.toml and Manifest.toml**  
The Julia environment for the analysis, which pins the exact package versions.

**pyproject.toml and uv.lock**  
The Python environment, only used to rebuild the website and to run the earlier scripts.

**data/**  
The input data, with data/README.md explaining each source and how to get the large DB1B file.

**DECISIONS.md**  
Our decision log, with the date, the decision, the alternatives and our reasoning for each entry.

**AI_USE.md**  
How we used AI tools, the cases where the AI was wrong, and which parts are our own thinking.

**website/**  
The website and the trip planner, with their source code and data.

**presentation/**  
The slides from our final presentation, as a PDF.

**index.html**  
A small page that sends visitors to the website folder, so the website address stays short.

### Running the analysis and the website

To run the analysis, first install Julia version 1.12. Then open a terminal in the repository root and use Julia's package manager to install the exact package versions listed in Manifest.toml. This only needs to be done once. After that, run the script src/airlink_analysis.jl with the project environment of this repository. It prints every table and saves every figure to the folder figures_julia, which takes about 2 minutes. The notebook project.ipynb can also be run from top to bottom in Jupyter. Both the script and the notebook read the OpenFlights files in the data folder.

Our tests are the assert checks inside the script and the notebook. They check the data, the size of the network, and every function on small graphs where the answer is known by hand, so the run stops if any of them fails.

The website can be opened from website/index.html or online at https://nikhiljemili.github.io/airlink-intelligence/. Rebuilding the website and the traveler data is optional, and the steps are in website/README.md and data/README.md.

## Key findings

Firstly, the airports that hold the network together are not always the biggest ones. Anchorage has the highest betweenness in the country even though it has only 34 destinations, because it connects most of Alaska to the rest of the network. After 10 targeted closures by betweenness, the largest connected part keeps only 51% of the airports, while after 10 random closures it still keeps 96%. This means the network is robust to random failures but fragile when the connector airports are lost.

The second finding is that most single closures only cause detours. When we close the 605 airports one at a time, 64 closures cut at least one destination off, 66 only force travelers to take a longer route, and 475 change nothing for the other airports.

Third, a closure can be small nationally but severe regionally. For example, closing Ketchikan loses 3.7% of all US trips but 42% of the trips that start in Southeast Alaska, and closing Juneau loses 3.3% against 38%. In the Lower 48, closing Dallas-Fort Worth loses 3.7% of trips nationally but 23% of the trips in the Texas community. Ketchikan and Juneau stay on this list in all 20 community runs and Dallas stays in 14, which shows that Ketchikan and Juneau do not depend on where the regions are drawn. However, other cases do. Kodiak's regional loss ranges from about 18% to 99.8% across runs, so we do not present it as a firm finding.

Finally, recovery depends on people and not only on network links. In our traveler model, closing Atlanta for two days affects about 277,500 trips, and travel is back to normal by day 5. When five Southeast hubs close together, reopening all of them at once loses the fewest trips. If they have to reopen one per day, starting with the airport where the most travelers are waiting loses 14% fewer trips than reopening by betweenness.
