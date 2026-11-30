# AI use

## Tools and what we used them for

We used Claude (Anthropic) as a coding and writing assistant. For the analysis, it helped to write and debug much of the code, translate the notebook from Python to Julia, and add charts and code comments. For the website, it helped to establish art design, visualize the closure simulator and the animated map. It also helped to build the website’s data files for the trip planner. We also used it to check the network against BTS T-100, to compare the website with the analysis notebook, to set up the environment files, to draft the check-in memo, the README, DECISIONS.md, data/README.md, this file and the slides, and to prepare the GitHub uploads.

No language model is part of the model or the analysis, so there are no prompts or saved model responses to submit.

## Cases where the AI was wrong, misleading or unhelpful

1. Traveler direction bug. The AI-written traveler model treated the first airport in each DB1B record as the trip's origin, but our table stores both directions together. We noticed that the "where travelers are waiting" table for an Orlando closure listed only trips starting in Orlando and none going there. Fixing it changed the results (travelers giving up when Atlanta closes fell from 44,300 to 1,600), so we reran every number on the site. See DECISIONS.md, 2026-11-19.

2. A test with the wrong expected answer. One of the AI's hand-computed test answers was wrong. It expected a neighbourhood overlap of 0.5 on a small test graph, while the function returned 1, which is correct. We caught it by working out the answer again by hand.

3. Unclear early charts and outputs. Some of the AI's early charts and outputs were unclear. We caught these by comparing results and checking the outputs ourselves, rather than assuming the code was correct.

## What is most fully our own thinking

1. The research questions and the idea of the project. We started from the 2023 FAA outage that stopped every US departure and asked our own questions: which closures cut people off, how a closure can look small for the whole country but be severe for one region, and how travelers react and which reopening order helps them most.

2. The design of the network analysis and the agent-based model. For the network analysis, we chose the four course topics and set the requirements for the work, including a chart for every result and a comment on every line of code, and we decided to add a Julia version. For the agent-based model, we decided to use real travelers from DB1B and empty seats from T-100, and to give travelers separate contingency plans for each situation. We also questioned outputs we did not understand, caught the direction bug ourselves and judged which results made sense.

3. The proposal and the final deliverables. The proposal and all of the final deliverables were created by us. We decided what each deliverable should contain and created the contents.
