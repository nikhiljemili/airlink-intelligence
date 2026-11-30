# Earlier work (src/legacy)

This folder keeps our first version of the analysis and our first demo app, from before the analysis was redone in project.ipynb. The final results are in the notebook. We keep these files because two of the scripts still build data for the website, and because they show how the project developed.

## What is in this folder

**analysis/download_openflights.py and the step1 to step4 scripts**  
Our first version of the network analysis: filtering, centrality and robustness, communities and regional impact, and backup pairs. Their outputs (csv files and the figures in out/) are kept next to them. They are no longer used, since the notebook replaces them.

**analysis/step5_t100_check.py**  
Checks the network against BTS T-100 and writes data/t100_routes_2014.csv. It is still used, since the website's seat data are built from its output.

**analysis/step6_db1b_trips.py**  
Turns the BTS DB1B ticket sample into door-to-door trips (data/db1b_itineraries_2014q2.csv). It is still used, since the website's traveler counts were built from its output.

**airlink_app/**  
Our first demo, a Python Streamlit app. It is no longer used, since the website replaces it.

## Running them

The scripts use the Python environment in pyproject.toml, with the extra legacy group that adds adjustText for the figure labels. download_openflights.py downloads the OpenFlights files, and the step scripts then run in order, from step1 to step6. Step 5 needs the T-100 zip in data/, and step 6 needs the DB1B zip in data/ (see data/README.md). Steps 3 to 5 also read the app's tables in airlink_app/app_data/. The Streamlit app has its own requirements in airlink_app/requirements.txt.
