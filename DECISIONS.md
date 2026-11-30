# Decision log

Each entry gives the date, the decision and our reasoning. For the main choices, it also lists the alternatives we considered.

## 2026-11-09: One undirected link per airport pair, domestic routes only

Decision: Keep only routes with both ends in the US, and merge all airlines and both directions into one link per airport pair (605 airports, 2,883 routes).

Reasoning: Our questions are about access inside the US. An undirected airport network matches the graph measures from the course and avoids counting codeshares several times.

## 2026-11-13: Add real travelers from DB1B

Decision: Add the BTS DB1B Market ticket sample (April–June 2014) to count the travelers that closures affect.

Reasoning: Counting airport pairs treats a tiny airport like a hub. DB1B gives real origins, destinations and connections, so we can say how many people cannot travel and how many only reroute.

## 2026-11-15: Use BTS T-100 to check OpenFlights instead of replacing it

Decision: Keep OpenFlights as the network and use T-100 2014 only as a check.

Alternatives: Rebuild the network from T-100, which was the fallback named in our proposal.

Reasoning: We were concerned that the OpenFlights routes might not match the real traffic in our traveler data, so we checked them against BTS T-100, which comes from the same source as DB1B. 98.9% of our routes appear in T-100, and 97.5% of T-100 passengers fly routes we have, so the network is good enough. Known gaps, such as Unalaska–Anchorage, are listed as limitations.

## 2026-11-16: Answer the reopening question with an agent-based traveler model

Decision: Answer "which airport should reopen first" with an agent-based model of traveler groups: groups come from DB1B, empty seats per route from T-100 (June 2014), and each group follows a contingency plan (rebook, use a nearby airport, drive, wait, give up).

Alternatives: Only the static comparison of reopening orders by network efficiency that was planned in the proposal; made-up demand and capacity; one rule for every traveler.

Reasoning: Recovery depends on how many people are waiting and on seat limits, which a static graph measure cannot show, and the assignment asks for parameters grounded in data. We chose separate plans for three situations (own airport closed, connection closed, after reopening). The notebook keeps the static test. It ranks reopening by betweenness above reopening by degree, while the traveler model ranks it below; the two measure different things (network efficiency versus trips lost).

## 2026-11-19: Estimate trip-planner travel times from simple rules and schedules

Decision: Driving is 1.2 × the straight-line distance at 52 mph. Trains and buses use Amtrak and intercity bus schedules, with a minimum ride time (65 mph by road for buses, 85 mph straight line for trains).

Alternatives: Road distances from a routing service; driving only; bus and train times exactly as published.

Reasoning: Straight-line estimates are enough to compare options, and road data would add a large data step for little change.

## 2026-11-19: Split each DB1B airport pair half each way (an AI bug caught by the team)

Decision: Treat each DB1B record as two groups of travelers, one per direction. We rejected the AI-written model's original rule.

Reasoning: Our DB1B table stores each pair once with both directions combined. Using the first airport as the origin listed only trips leaving Orlando and used only one direction of seats. We noticed the missing trips to Orlando; after the fix, travelers giving up when Atlanta closes fell from 44,300 to 1,600.

## 2026-11-26: Fill missing airports from airports-extended.dat and test without them

Decision: Fill the 56 US airports that routes use but airports.dat lacks (mostly Alaska villages and seaplane bases) from airports-extended.dat, matching by IATA code; in the end 55 airports in the network come from that file. Rerun the main results without them as a check.

Reasoning: This is the fallback the proposal planned. Dropping the routes would remove much of rural Alaska, where closures matter most. Without the filled airports, the single-closure counts change from 64 / 66 / 475 to 59 / 40 / 449, so we report the main results with them and the check alongside.

## 2026-11-26: Use standard time zones as regions for homophily

Decision: Give each airport a region from its standard time zone (Eastern, Central, Mountain, Pacific, Alaska, Hawaii–Aleutian) and compare routes and communities against it.

Alternatives: States; Census regions; only the communities found from the routes.

Reasoning: The proposal suggests time zones, they follow geography closely, and six groups are enough to test whether routes stay inside regions (42% of routes cross zones against 78% expected at random).

## 2026-11-26: Measure tie strength by the number of operating airlines

Decision: A route's strength is the number of different airlines that fly it, leaving out records flagged as codeshares.

Reasoning: OpenFlights has no seat counts, and a codeshare sells seats on another airline's flight, so counting it would make a route look stronger than it is. Keeping the measure inside OpenFlights keeps the network and its weights from one source.

## 2026-11-29: Submit the Julia version of the analysis notebook

Decision: The analysis notebook in the repository is the Julia version of our earlier Python notebook (project.ipynb, Julia 1.12 with Graphs.jl). Its code is also in src/airlink_analysis.jl, one script that runs the same cells in order. The earlier Python notebook is not included. To fit the repository layout, the notebook and the script read the OpenFlights files from data/ and use the Project.toml at the root, which only changes one to three lines.

Reasoning: Julia is the preferred language of the course. The Julia results are identical wherever there are no random draws (data pipeline, centrality, every closure, reopening orders, backup pairs) and differ only in the second or third decimal where there are. One notebook avoids two versions that disagree in small ways.
