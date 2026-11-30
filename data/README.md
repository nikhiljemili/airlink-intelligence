# Data

All data in this project are public. This folder holds every input file that is smaller than 10 MB. The one large file, the BTS DB1B ticket sample (about 93 MB zipped), is not in the repository, so the steps to download it and rebuild what we made from it are given below.

## Files in this folder:

**routes.dat (2.4 MB)**  
From OpenFlights (https://github.com/jpatokal/openflights, data/routes.dat). The route database was last updated in June 2014 and has 67,663 rows. The analysis notebook and src/airlink_analysis.jl use it to build the network of 605 airports and 2,883 routes.

**airports.dat (1.1 MB)**  
From OpenFlights (data/airports.dat), with 7,698 rows. It gives the airport names and locations.

**airports-extended.dat (1.7 MB)**  
From OpenFlights (data/airports-extended.dat), with 12,668 rows. It fills in 55 airports that are missing from airports.dat.

**T_T100D_SEGMENT_ALL_CARRIER_20261109_232915.zip (5.2 MB)**  
BTS T-100 Domestic Segment (All Carriers) for all months of 2014, from https://www.transtats.bts.gov/DataIndex.asp. The script src/legacy/analysis/step5_t100_check.py uses it to check our network against official traffic.

**t100_routes_2014.csv (0.4 MB)**  
Made from the T-100 zip by step5_t100_check.py. It has one row per airport pair with the passengers, seats, flights and miles, the June values, and whether the route is in OpenFlights. The website uses it to get the empty seats per route for the traveler model.

## Files that are not in this folder:

**BTS DB1B Market, 2014 Quarter 2 (93 MB zipped, 1.6 GB unzipped)**  
It is over the 10 MB limit. The steps to get it are in the section Rebuilding the DB1B trips.

**db1b_itineraries_2014q2.csv (12.2 MB)**  
This is the file we made from DB1B, and it is also over the 10 MB limit. It can be rebuilt from the DB1B zip in one step (see Rebuilding the DB1B trips).

**Amtrak GTFS (19 MB)**  
It is over the 10 MB limit, and Amtrak updates it often. It can be downloaded from https://content.amtrak.com/content/gtfs/GTFS.zip. The website only keeps what it needs in website/data/amtrak_graph.json (79 KB).

**UIUC Intercity Bus GTFS**  
It is also over the 10 MB limit. It can be downloaded from https://github.com/UTEL-UIUC/intercity-bus-gtfs, and the website keeps website/data/bus_graph.json (408 KB).

The other files that the website reads, such as the seats, the train and bus networks and the network results, are in website/data/ and are explained in website/README.md.

## Getting the files if you want

OpenFlights: the three .dat files can be downloaded from https://github.com/jpatokal/openflights/tree/master/data. The route file has not changed since June 2014, so the counts should match.

BTS T-100: on https://www.transtats.bts.gov/DataIndex.asp, go to Air Carrier Statistics (Form 41 Traffic) – All Carriers, then T-100 Domestic Segment (All Carriers), and click Download. Choose the year 2014 and all months, with these fields: DEPARTURES_SCHEDULED, DEPARTURES_PERFORMED, SEATS, PASSENGERS, DISTANCE, UNIQUE_CARRIER, UNIQUE_CARRIER_NAME, ORIGIN_AIRPORT_ID, ORIGIN, ORIGIN_CITY_NAME, ORIGIN_STATE_ABR, DEST_AIRPORT_ID, DEST, DEST_CITY_NAME, DEST_STATE_ABR, YEAR, MONTH and CLASS. Put the zip in this folder without renaming it, and then run the Python script src/legacy/analysis/step5_t100_check.py, which writes data/t100_routes_2014.csv.

## Rebuilding the DB1B trips

First, go to https://www.transtats.bts.gov/DataIndex.asp, then Airline Origin and Destination Survey (DB1B), then DB1BMarket, and click Download. Choose the year 2014 and Quarter 2. The prezipped file with all fields works, since the script only reads Origin, Dest, AirportGroup and Passengers. Put the zip in this folder without renaming it (Origin_and_Destination_Survey_DB1BMarket_2014_2.zip).

Then run the Python script src/legacy/analysis/step6_db1b_trips.py, which writes data/db1b_itineraries_2014q2.csv. The script reads the zip in chunks without unzipping it to disk, and it takes a few minutes. The output has one row per airport sequence (362,757 rows), and the passengers per day are the sample passengers times 10, divided by 91 days. We checked that this step gives exactly the same file that we used. Both the zip and the csv are listed in data/.gitignore, so they are not uploaded by accident.

The traveler counts on the website were built from this file and are stored inside the website's own data, so the website works without it.

## Licences and credits

The OpenFlights data are under the Open Database License (ODbL), © OpenFlights.org contributors. BTS T-100 and DB1B come from the U.S. Bureau of Transportation Statistics and are in the public domain. The Amtrak GTFS and the UIUC Intercity Bus GTFS (UTEL, University of Illinois) do not state a licence, so we use them for a class project and do not share the feeds again.
