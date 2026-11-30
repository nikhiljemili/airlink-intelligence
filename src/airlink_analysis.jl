# =============================================================================================================
# AirLink Intelligence — complete Julia analysis in one file (CAP 6318)
# Trung Hieu Le, Zongyou Xiang, Sri Nikhil Jemili
#
# The same code as the notebook project.ipynb, cell by cell and in the same order, as one runnable script.
# Run it from the repository root (Project.toml there; routes.dat, airports.dat, airports-extended.dat in data/):
#     julia --project=. src/airlink_analysis.jl
# Tables and results print to the terminal; every figure is saved to figures_julia/. Runs in about 2 minutes.
# Reusable functions have docstrings; the checks (V1–V7) are @assert statements, so the script stops if one fails.
# =============================================================================================================


# =============================================================================================================
# AirLink Intelligence: Robustness, Accessibility, and Recovery in the US Airport Network (Julia version)
# =============================================================================================================
# --- Libraries ----------------------------------------------------------------------------------------------
using Pkg; Pkg.activate(dirname(@__DIR__); io=devnull)            # use the repository's Project.toml (exact package versions)
using CSV, DataFrames                                             # reading the .dat files and result tables
using Graphs                                                      # graph type, BFS, betweenness, bridges, clustering
using LinearAlgebra, SparseArrays, Statistics, Random, Printf      # matrices, means, seeded random numbers, formatting
using StatsBase                                                   # Spearman correlation, ranks, counts
using Distributions: TDist, ccdf                                  # p-values of Spearman correlations
isdefined(Main, :IJulia) || (ENV["GKSwstype"] = "nul")          # outside a notebook, draw figures without opening windows
using Plots; gr()                                                 # all figures (GR backend)

const DATA = joinpath(dirname(@__DIR__), "data")                  # the three .dat files are in the repository's data/ folder
const FIG = joinpath(dirname(@__DIR__), "figures_julia")          # folder where every figure is also saved
mkpath(FIG)                                                       # create the folder if it does not exist yet
const SEED = 6318                                                 # one seed for every random step
ENV["COLUMNS"] = 200; ENV["LINES"] = 60                           # wide tables print on one line
default(dpi=110, grid=true, gridalpha=0.25, framestyle=:axes,     # figure style: light grid, open frame ...
        titlefontsize=10, guidefontsize=9, tickfontsize=8, legendfontsize=7,  # ... readable font sizes ...
        fontfamily="Helvetica")                                   # ... and one font
const ZONE_COL = Dict("Eastern" => "#1f77b4", "Central" => "#ff7f0e",      # one colour per time zone ...
                      "Mountain" => "#2ca02c", "Pacific" => "#d62728",     # ... used in every zone figure ...
                      "Alaska" => "#9467bd", "Hawaii–Aleutian" => "#8c564b")  # ... so colours mean the same thing
const ZONES = ["Eastern", "Central", "Mountain", "Pacific", "Alaska", "Hawaii–Aleutian"]  # fixed zone order
const ALLI_COL = Dict("Star Alliance" => "#d4a017", "oneworld" => "#c0392b",   # one colour per airline alliance ...
                      "SkyTeam" => "#2471a3", "unaligned" => "#999999")        # ... for the structural-balance charts

"""Save a figure to figures_julia/<name>.png and display it inline."""
function show_fig(p, name)                                        # define show_fig() — purpose in the docstring above
    savefig(p, joinpath(FIG, name * ".png"))                      # write the PNG copy
    isdefined(Main, :IJulia) && display(p)                        # show it in a notebook (a script only saves the PNG)
    nothing                                                       # return nothing so the figure is not printed twice
end

"""Horizontal bars from `left` to `right` at heights `ys`, drawn as rectangles so labels use ordinary x/y coordinates."""
function hbar!(p, ys, right; left=0, h=0.8, color="#1f77b4", label="")
    n = length(ys)                                                # number of bars
    L = left isa Number ? fill(left, n) : left                    # left end of each bar
    C = color isa AbstractVector ? color : fill(color, n)         # colour of each bar
    for k in 1:n                                                  # one rectangle per bar
        plot!(p, Shape([L[k], right[k], right[k], L[k]], [ys[k] - h/2, ys[k] - h/2, ys[k] + h/2, ys[k] + h/2]);  # panel with its labels, limits and title
              color=C[k], linecolor=:black, lw=0.4, label=k == 1 ? label : "")  # legend entry once
    end
    p                                                             # return the finished panel
end

"""Round every Float64 column of a data frame to `d` digits (for display)."""
rnd(df, d=3) = transform(df, [c => (x -> eltype(x) <: Union{Missing, AbstractFloat} ? round.(x; digits=d) : x) => c  # round float columns only
                              for c in names(df)])                # keep every column name

println("Julia ", VERSION, " | Graphs ", pkgversion(Graphs), " | DataFrames ", pkgversion(DataFrames))  # record versions


# =============================================================================================================
# 1. Introduction
# =============================================================================================================

# --- The question --------------------------------------------------------------------------------------------

# --- Why it matters ------------------------------------------------------------------------------------------

# --- What is already known -----------------------------------------------------------------------------------

# =============================================================================================================
# 2. Methods
# =============================================================================================================

# --- 2.1 Data and network construction -----------------------------------------------------------------------

# --- 2.2 Analyses, assumptions, and why we chose them --------------------------------------------------------

# --- 2.3 Building the networks -------------------------------------------------------------------------------
# --- Read the three OpenFlights files -----------------------------------------------------------------------
const AP_COLS = [:id, :name, :city, :country, :iata, :icao, :lat, :lon,   # column names of the airport files ...
                 :alt, :tz, :dst, :tzdb, :type, :source]                  # ... (the files have no header row)
const RT_COLS = [:airline, :airline_id, :src, :src_id, :dst, :dst_id,     # column names of routes.dat ...
                 :codeshare, :stops, :equip]                              # ... (codeshare = "Y" if marketed only)
readdat(f, cols) = CSV.read(joinpath(DATA, f), DataFrame; header=cols,    # helper: read one file ...
                            missingstring=["\\N"])  # ... where "\N" marks a missing value
air = readdat("airports.dat", AP_COLS)                            # main airport file
airx = readdat("airports-extended.dat", AP_COLS)                  # extended airport file (proposal fallback)
routes = readdat("routes.dat", RT_COLS)                           # one row per airline × route × direction
for df in (air, airx)                                             # IATA codes and countries as plain strings
    df.iata = [ismissing(x) ? "" : string(x) for x in df.iata]    # missing code → empty string
    df.country = [ismissing(x) ? "" : string(x) for x in df.country]  # missing country → empty string
end
for c in (:airline, :src, :dst, :codeshare)                       # route text columns as plain strings
    routes[!, c] = [ismissing(x) ? "" : string(x) for x in routes[!, c]]  # missing → empty string
end
@printf("airports.dat %d rows | airports-extended.dat %d rows | routes.dat %d rows\n", nrow(air), nrow(airx), nrow(routes))  # sizes

# Airport lookup by IATA code: the main file first; the extended file fills airports the main file lacks.
ap = Dict{String, NamedTuple}()                                   # IATA code → airport record
for df in (air, airx), r in eachrow(df)                           # main file rows come first ...
    r.iata == "" && continue                                      # ... keep airports that have an IATA code ...
    haskey(ap, r.iata) && continue                                # ... so the main file wins any duplicate code
    ap[r.iata] = (name=string(r.name), city=string(coalesce(r.city, "")), country=r.country,  # name, city, country
                  lat=Float64(r.lat), lon=Float64(r.lon), tz=r.tz)  # coordinates and UTC offset
end
# Data fix: the extended file gives ATT to "Camp Mabry, Austin TX", but every ATT route links Alaskan villages.
ap["ATT"] = (name="Atmautluak Airport", city="Atmautluak", country=ap["ATT"].country, lat=60.8667, lon=-162.2731, tz=-9)  # correct ATT

const US = "United States"                                        # country label used in the airport files
country(code) = haskey(ap, code) ? ap[code].country : missing     # country of an airport code (missing if unknown)
ns = routes[coalesce.(routes.stops, -1) .== 0, :]                 # keep nonstop records only
ns.src_c = country.(ns.src)                                       # country of the origin airport
ns.dst_c = country.(ns.dst)                                       # country of the destination airport
ns.cs = ns.codeshare .== "Y"                                      # true = sold by this airline, flown by another
us_any = ns[(.!ismissing.(ns.src_c)) .& (.!ismissing.(ns.dst_c)) .&      # both endpoints are known airports ...
            ((coalesce.(ns.src_c, "") .== US) .| (coalesce.(ns.dst_c, "") .== US)) .&  # ... at least one in the US ...
            (ns.src .!= ns.dst), :]                               # ... and the route is not a self-loop
dom = us_any[(us_any.src_c .== US) .& (us_any.dst_c .== US), :]   # domestic records: both endpoints in the US

# Team cleaning rules (same as the AirLink app): drop scenic tours and one cargo-only leg.
upair(a, b) = a < b ? (a, b) : (b, a)                             # undirected airport pair, alphabetical order
const SIGHTSEEING = Set([("BLD", "GCW"), ("GCN", "PGA")])         # helicopter / scenic tour routes
const CARGO_ONLY = Set([(("ATL", "DFW"), "CI")])                  # China Airlines freighter leg
keep = [!(upair(s, d) in SIGHTSEEING) && !((upair(s, d), a) in CARGO_ONLY)  # true for records that pass both rules
        for (s, d, a) in zip(dom.src, dom.dst, dom.airline)]      # (checked record by record)
dom = dom[keep, :]                                                # apply the cleaning rules
@printf("nonstop records with a US endpoint: %d | domestic: %d\n", nrow(us_any), nrow(dom))  # record counts

# --- Undirected domestic network G: one edge per airport pair -----------------------------------------------
dom.a1 = min.(dom.src, dom.dst)                                   # alphabetically first airport of the pair
dom.a2 = max.(dom.src, dom.dst)                                   # alphabetically second airport of the pair
E = combine(groupby(dom, [:a1, :a2]),                             # one row per undirected airport pair
            :airline => (s -> Set(s)) => :airlines,               # every airline listed on the route
            [:airline, :cs] => ((a, c) -> Set(a[.!c])) => :operators,  # airlines that fly it themselves
            nrow => :records)                                     # number of route records
E.strength = max.(length.(E.operators), 1)                        # tie strength = number of operating airlines (≥ 1)
const NODES = sort(unique(vcat(E.a1, E.a2)))                      # fixed airport order for every matrix
const IDX = Dict(v => i for (i, v) in enumerate(NODES))           # airport code → row/column number
const N = length(NODES)                                           # number of airports
G = SimpleGraph(N)                                                # empty undirected graph on N airports
STRENGTH = Dict{Tuple{Int,Int}, Int}()                            # tie strength of each edge (i < j)
AIRLINES = Dict{Tuple{Int,Int}, Set{String}}()                    # airlines listed on each edge (i < j)
for r in eachrow(E)                                               # add every airport pair as an edge ...
    i, j = IDX[r.a1], IDX[r.a2]                                   # ... by index ...
    add_edge!(G, i, j)                                            # ... to the graph ...
    STRENGTH[(i, j)] = r.strength                                 # ... with its strength ...
    AIRLINES[(i, j)] = r.airlines                                 # ... and its airlines
end
ekey(i, j) = i < j ? (i, j) : (j, i)                              # dictionary key of an undirected edge

"""Standard-time zone of an airport (UTC offset → US zone name)."""
function zone(code)                                               # define zone() — purpose in the docstring above
    a = ap[code]                                                  # airport record
    tz = ismissing(a.tz) ? (a.lat > 51 ? -9 : -5) : a.tz          # a few airports lack an offset: Alaska by latitude, else Eastern
    Dict(-5 => "Eastern", -6 => "Central", -7 => "Mountain", -8 => "Pacific",   # map the offset ...
         -9 => "Alaska", -10 => "Hawaii–Aleutian")[Int(tz)]       # ... to a US time-zone name
end
const ZONE = zone.(NODES)                                         # time zone of every airport
const LAT = [ap[v].lat for v in NODES]                            # latitude of every airport
const LON = [ap[v].lon for v in NODES]                            # longitude of every airport
const CITY = [ap[v].city for v in NODES]                          # city of every airport

# --- Directed weighted domestic network DG (for the production-network section) -----------------------------
D = combine(groupby(dom, [:src, :dst]),                           # one row per directed link i → j
            [:airline, :cs] => ((a, c) -> length(Set(a[.!c]))) => :ops)  # airlines operating i → j
D.w = max.(D.ops, 1)                                              # weight ≥ 1 (codeshare-only links count once)
Wfull = zeros(N, N)                                               # weighted adjacency matrix of DG
for r in eachrow(D)                                               # fill in every directed link
    Wfull[IDX[r.src], IDX[r.dst]] = r.w                           # weight = operating airlines
end
DG = SimpleDiGraph(Wfull .> 0)                                    # directed graph with the same links

comps = connected_components(G)                                   # connected components of G
LCC0 = comps[argmax(length.(comps))]                              # largest connected component (indices)
@printf("G: %d airports, %d routes, %d components, largest component %d airports | DG: %d directed links\n",  # summary line
        N, ne(G), length(comps), length(LCC0), ne(DG))            # network size
println(sort(collect(countmap(ZONE)), by=x -> -x[2]))             # airports per time zone


# --- 2.4 Functions used throughout ---------------------------------------------------------------------------
# --- Shortest paths and closure impact (Q1, Q2, Q3) ---------------------------------------------------------
const ADJL = [collect(neighbors(G, i)) for i in 1:N]              # adjacency list of G (index → neighbour indices)
const INF = typemax(Int32)                                        # marks "unreachable" in distance matrices

"""All-pairs hop distances (breadth-first search from every open airport). Closed airports stay at INF."""
function apsp(adjl, open::AbstractVector{Bool})                   # define apsp() — purpose in the docstring above
    n = length(adjl)                                              # number of airports
    Dm = fill(INF, n, n)                                          # everything unreachable by default
    q = Vector{Int}(undef, n)                                     # reusable BFS queue
    for s in 1:n                                                  # one search per origin
        open[s] || continue                                       # closed airports have no trips
        col = view(Dm, :, s)                                      # distances from s (column s; symmetric)
        col[s] = 0                                                # zero hops to itself
        head, tail = 1, 1                                         # queue pointers
        q[1] = s                                                  # start at s
        while head <= tail                                        # until the queue is empty
            u = q[head]; head += 1                                # next airport to expand
            du = col[u] + Int32(1)                                # distance to its neighbours
            for w in adjl[u]                                      # every route out of u
                if open[w] && col[w] == INF                       # open and not yet reached
                    col[w] = du                                   # record its distance
                    tail += 1; q[tail] = w                        # and queue it
                end
            end
        end
    end
    Dm                                                            # distance matrix (INF = unreachable)
end
const D0 = apsp(ADJL, trues(N))                                   # flights between every pair before any closure

"""Hop distances after closing the airports in `closed` (indices)."""
function dist_without(closed; adjl=ADJL)                          # define dist_without() — purpose in the docstring above
    open = trues(length(adjl))                                    # start with every airport open
    open[collect(closed)] .= false                                # mark the closed airports
    apsp(adjl, open), open                                        # distance matrix and the open-airport mask
end

"""Trips (airport pairs connected before) that are lost or need more connections after `closed` shut."""
function closure_impact(closed; adjl=ADJL, d0=D0, per_node=false)  # define closure_impact() — purpose in the docstring above
    D1, open = dist_without(closed; adjl=adjl)                    # distances after the closure
    n = length(adjl)                                              # number of airports
    trips = lost = det = 0; extra = 0                             # counters for unordered pairs
    valid_n = zeros(Int, n); lost_n = zeros(Int, n); det_n = zeros(Int, n)  # per-origin counts (Q2)
    for j in 1:n, i in 1:n                                        # every ordered pair (column-major order)
        (i != j && open[i] && open[j] && d0[i, j] != INF) || continue  # a trip: both ends open, connected before
        l = D1[i, j] == INF                                       # no itinerary left
        dt = !l && D1[i, j] > d0[i, j]                            # now needs more flights
        valid_n[i] += 1; lost_n[i] += l; det_n[i] += dt           # per-origin tallies
        if i < j                                                  # each unordered pair once
            trips += 1; lost += l; det += dt                      # national totals
            dt && (extra += D1[i, j] - d0[i, j])                  # extra flights of this detour
        end
    end
    out = (trips=trips, lost=lost, detoured=det, extra=det > 0 ? extra / det : 0.0)  # results
    per_node ? merge(out, (valid_n=valid_n, lost_n=lost_n, det_n=det_n)) : out  # optionally the per-origin counts
end

"""Size of the largest connected component among the open airports."""
function lcc_size(open::AbstractVector{Bool}; adjl=ADJL)          # define lcc_size() — purpose in the docstring above
    seen = .!open                                                 # closed airports count as already visited
    best = 0; q = Int[]                                           # largest size so far, BFS queue
    for s in eachindex(adjl)                                      # start a search from each unvisited airport
        seen[s] && continue                                       # already in a component
        seen[s] = true; empty!(q); push!(q, s); k = 0             # new component
        while !isempty(q)                                         # breadth-first search
            u = pop!(q); k += 1                                   # count the airport
            for w in adjl[u]                                      # visit its open neighbours
                seen[w] || (seen[w] = true; push!(q, w))          # queue the unvisited ones
            end
        end
        best = max(best, k)                                       # keep the largest component
    end
    best                                                          # its size
end

"""Global efficiency: mean of 1/hops over ordered pairs, normalised by n_ref (the ORIGINAL n, so closures lower it)."""
function efficiency(open::AbstractVector{Bool}, n_ref; adjl=ADJL)  # define efficiency() — purpose in the docstring above
    sum(open) < 2 && return 0.0                                   # fewer than two airports: no trips at all
    Dm = apsp(adjl, open)                                         # hops between every pair
    s = 0.0                                                       # running sum of 1/hops
    for x in Dm                                                   # every ordered pair
        (x != INF && x > 0) && (s += 1 / x)                       # reachable pairs add 1/hops
    end
    s / (n_ref * (n_ref - 1))                                     # average over all ordered pairs of the full network
end

"""Easley–Kleinberg neighbourhood overlap of edge (u, v): shared neighbours / (union − 2)."""
function overlap(adjl, u, v)                                      # define overlap() — purpose in the docstring above
    nu, nv = Set(adjl[u]), Set(adjl[v])                           # neighbours of each endpoint
    den = length(union(nu, nv)) - 2                               # neighbours of either, not counting u and v
    den > 0 ? length(intersect(nu, nv)) / den : NaN               # undefined when both endpoints have degree 1
end

"""Great-circle distance in km."""
function haversine(lat1, lon1, lat2, lon2)                        # define haversine() — purpose in the docstring above
    p1, p2, dl = deg2rad(lat1), deg2rad(lat2), deg2rad(lon2 - lon1)  # degrees → radians
    a = sin((p2 - p1) / 2)^2 + cos(p1) * cos(p2) * sin(dl / 2)^2  # haversine formula
    6371 * 2 * asin(sqrt(a))                                      # Earth radius 6,371 km
end

# Signed graphs are stored as Dict(node => Dict(neighbour => sign)).
const SignedG = Dict{String, Dict{String, Int}}                   # type of a signed graph
"""Add a signed tie u–v to S."""
function add_signed!(S, u, v, s)                                  # define add_signed!() — purpose in the docstring above
    get!(S, u, Dict{String,Int}())[v] = s                         # u → v
    get!(S, v, Dict{String,Int}())[u] = s                         # v → u
end
"""Every tie of S once, as (u, v, sign) with u < v."""
signed_edges(S) = [(u, v, s) for u in sort(collect(keys(S))) for (v, s) in sort(collect(S[u])) if u < v]  # one-line function — purpose in the docstring above

"""Count triangles in a signed graph by number of negative edges (0, 1, 2, 3)."""
function triad_counts(S)                                          # define triad_counts() — purpose in the docstring above
    c = zeros(Int, 4)                                             # counters for 0, 1, 2, 3 negative ties
    for u in keys(S), (v, suv) in S[u]                            # first and second corner, u < v
        v <= u && continue                                        # visit each pair once
        for (w, suw) in S[u]                                      # third corner, a neighbour of u ...
            (w <= v || !haskey(S[v], w)) && continue              # ... that is also a neighbour of v, with v < w
            c[1 + (suv < 0) + (suw < 0) + (S[v][w] < 0)] += 1     # add the triangle to its type
        end
    end
    c                                                             # [+++, ++−, +−−, −−−] counts
end

"""Edges that break weak balance under a partition: negative inside a group + positive between groups."""
frustration(S, part) = sum(((part[u] == part[v]) == (s < 0)) for (u, v, s) in signed_edges(S))  # one-line function — purpose in the docstring above

"""Production-network multiplier m = (I − δA)^{-1} 1 with A = column-normalised weights (Leontief inverse)."""
function leontief_multiplier(Wm, delta)                           # define leontief_multiplier() — purpose in the docstring above
    colsum = vec(sum(Wm; dims=1))                                 # total inbound service of each airport
    A = Wm ./ ifelse.(colsum .> 0, colsum, 1)'                    # a_ij = share of j's inbound service from i
    (I - delta * A) \ ones(size(Wm, 1)), A                        # solve (I − δA) m = 1
end

"""Spearman rank correlation and its two-sided p-value (t approximation, as in scipy)."""
function spearman(x, y)                                           # define spearman() — purpose in the docstring above
    ok = .!(ismissing.(x) .| ismissing.(y) .| isnan.(coalesce.(float.(x), NaN)) .| isnan.(coalesce.(float.(y), NaN)))  # drop missing/NaN pairs
    r = corspearman(float.(x[ok]), float.(y[ok]))                 # correlation of the ranks
    n = sum(ok); t = r * sqrt((n - 2) / (1 - r^2))                # t statistic with n − 2 degrees of freedom
    r, 2 * ccdf(TDist(n - 2), abs(t))                             # correlation and p-value
end

"""Ranks with ties given the minimum rank, largest value = 1 (like pandas rank(ascending=False, method='min'))."""
rank_desc(x) = competerank(-x)                                    # one-line function — purpose in the docstring above

"""Indices of the k largest values (ties broken by position)."""
topk(x, k) = sortperm(x; rev=true, alg=MergeSort)[1:k]            # one-line function — purpose in the docstring above


# =============================================================================================================
# 3. Verification
# =============================================================================================================

# --- V1–V2. Data pipeline and network size -------------------------------------------------------------------
# V1. Reproduce the proposal's counts (both endpoints matched by OpenFlights ID in airports.dat).
cmap = Dict(r.id => r.country for r in eachrow(air))              # airport ID → country (main file only)
v1 = routes[coalesce.(routes.stops, -1) .== 0, :]                 # nonstop records
sc = [ismissing(i) ? missing : get(cmap, i, missing) for i in v1.src_id]  # origin country
dc = [ismissing(i) ? missing : get(cmap, i, missing) for i in v1.dst_id]  # destination country
ok = .!ismissing.(sc) .& .!ismissing.(dc)                         # both endpoints found in airports.dat
us1 = ok .& ((coalesce.(sc, "") .== US) .| (coalesce.(dc, "") .== US))  # at least one US endpoint
dom1 = us1 .& (coalesce.(sc, "") .== US) .& (coalesce.(dc, "") .== US)  # both endpoints in the US
check1 = DataFrame(count=["US-endpoint nonstop records", "domestic", "international"],  # row labels
                   proposal=[15513, 10512, 5001],                 # numbers written in the proposal
                   this_notebook=[sum(us1), sum(dom1), sum(us1) - sum(dom1)])  # numbers found here
check1.match = check1.proposal .== check1.this_notebook           # true where they agree
println(check1)                                                   # show the comparison
@assert all(check1.match)                                         # stop the notebook if any count differs

# Airports used by nonstop routes that are missing from airports.dat but present in the extended file.
ids = Set(skipmissing(vcat(v1.src_id, v1.dst_id)))                # airport IDs used by nonstop records
miss = airx[[(i in ids) && !(i in Set(air.id)) for i in airx.id], :]  # used IDs found only in the extended file
miss_us = miss[miss.country .== US, :]                            # of those, the US airports
@printf("\nUS airports on nonstop routes missing from airports.dat: %d (%d typed 'airport'); %d of them are in G after the fallback\n",  # print a summary line
        nrow(miss_us), sum(coalesce.(miss_us.type, "") .== "airport"),  # count and type
        length(intersect(Set(miss_us.iata), Set(NODES))))         # how many the fallback recovers

# V1b. Location sanity check for the fallback airports: each should sit near at least one of its partners.
main_codes = Set(air.iata[air.iata .!= ""])                       # airport codes in the main file
fallback = [v for v in NODES if !(v in main_codes)]               # airports in G that came from the extended file
near = Dict(v => minimum(haversine(LAT[IDX[v]], LON[IDX[v]], LAT[u], LON[u]) for u in ADJL[IDX[v]]) for v in fallback)  # nearest partner
worst_fb = argmax(near)                                           # the fallback airport farthest from its partners
@printf("fallback airports in G: %d; farthest nearest-partner distance %.0f km (%s) — ATT was 5,708 km before the Atmautluak fix\n",  # print a summary line
        length(fallback), near[worst_fb], worst_fb)               # report the worst case
@assert near[worst_fb] < 1000                                     # stop if any airport is misplaced

# V2. Reproduce the team's earlier network (AirLink app): 605 airports, 2,883 routes.
@printf("\nG: %d airports and %d routes (team app: 605 and 2,883)\n", N, ne(G))  # compare with the team build
@assert (N, ne(G)) == (605, 2883)                                 # stop if the network differs

# Figure V1: the proposal's counts next to the counts reproduced here.
xs = 1:3                                                          # one group of bars per count
p = bar(xs .- 0.2, check1.proposal; bar_width=0.4, label="proposal", color="#bbbbbb", size=(700, 320))  # proposal bars
bar!(p, xs .+ 0.2, check1.this_notebook; bar_width=0.4, label="this notebook", color="#1f77b4")         # this notebook
for (x, v) in zip(xs, check1.this_notebook)                       # write each value above its bar
    annotate!(p, x + 0.2, v, text(string(v), 7, :bottom))         # value label
end
plot!(p; xticks=(xs, check1.count), ylabel="route records", title="V1: the data reproduce the proposal exactly",  # labels
      ylims=(0, 17500), legend=:topright, yformatter=y -> string(round(Int, y)))  # room above the bars; plain numbers
show_fig(p, "V1_counts")                                          # save and display


# --- V3. Functions on small graphs with known answers --------------------------------------------------------
# V3. Each hand-written function on small graphs whose answers are known by hand.
adjlist(g) = [collect(neighbors(g, i)) for i in 1:nv(g)]          # adjacency list of a small Graphs.jl graph
# (a) closure_impact on a path a–b–c–d: closing b loses a–c and a–d (2 trips).
Pl = adjlist(path_graph(4))                                       # path 1–2–3–4
r_b = closure_impact([2]; adjl=Pl, d0=apsp(Pl, trues(4)))         # close the second node
@assert (r_b.lost, r_b.detoured, r_b.trips) == (2, 0, 3)          # 2 lost, 0 detoured, 3 trips remain counted
# (b) a 5-cycle: closing one node keeps everyone connected but lengthens the route between its two neighbours.
C5 = adjlist(cycle_graph(5))                                      # ring of 5 nodes
r_c = closure_impact([1]; adjl=C5, d0=apsp(C5, trues(5)))         # close node 1
@assert r_c.lost == 0 && r_c.detoured == 1 && r_c.extra == 1.0    # its two neighbours go from 2 hops to 3
# (c) neighbourhood overlap: 1 for every edge of K4; 0 on the bridge between two triangles.
K4 = adjlist(complete_graph(4))                                   # complete graph on 4 nodes
@assert all(overlap(K4, src(e), dst(e)) == 1 for e in edges(complete_graph(4)))  # every edge has overlap 1
B2 = adjlist(SimpleGraph(Edge.([(1, 2), (2, 3), (1, 3), (3, 4), (4, 5), (5, 6), (4, 6)])))  # two triangles joined by 3–4
@assert overlap(B2, 3, 4) == 0 && overlap(B2, 1, 2) == 1          # bridge = 0; 1 and 2 share their only other neighbour
# (d) signed triangles: +++, ++−, +−−, −−− are each counted in the right slot.
for k in 0:3                                                      # k = number of negative edges
    T = SignedG()                                                 # one triangle ...
    for (j, (u, v)) in enumerate([("a", "b"), ("b", "c"), ("a", "c")])  # ... with its three edges ...
        add_signed!(T, u, v, j <= k ? -1 : 1)                     # ... the first k of them negative
    end
    @assert triad_counts(T) == [Int(i == k) for i in 0:3]         # exactly one triangle, of type k
end
# (e) frustration: a two-camp graph split correctly has 0 frustration; one camp counts the 2 negatives.
T2 = SignedG()                                                    # four airlines, two camps
add_signed!(T2, "a", "b", 1); add_signed!(T2, "c", "d", 1)        # friends inside each camp
add_signed!(T2, "a", "c", -1); add_signed!(T2, "b", "d", -1)      # rivals across camps
@assert frustration(T2, Dict("a" => 0, "b" => 0, "c" => 1, "d" => 1)) == 0  # correct split: nothing frustrated
@assert frustration(T2, Dict(x => 0 for x in ["a", "b", "c", "d"])) == 2    # one camp: both negative ties frustrated
# (f) the Leontief inverse equals the power series Σ (δA)^k 1 on the real network.
m_solve, A_coef = leontief_multiplier(Wfull, 0.5)                 # multiplier by solving the linear system
series, term = zeros(N), ones(N)                                  # running sum and current term (δA)^0 1
for _ in 1:400                                                    # add 400 terms of the series
    global term                                                   # update the global running term
    series .+= term                                               # add the current term
    term = 0.5 * A_coef * term                                    # next term: multiply by δA
end
@assert isapprox(m_solve, series; atol=1e-8)                      # both methods must agree
colsums = vec(sum(A_coef; dims=1))                                # each column of A is a share vector ...
@assert all(isapprox.(colsums[colsums .> 0], 1))                  # ... that sums to 1 (unless the column is empty)
println("airports with no inbound domestic route (empty column): ", NODES[colsums .== 0])  # the exception
# (g) efficiency is 1 on a triangle and 5/6 on a 3-node path.
@assert efficiency(trues(3), 3; adjl=adjlist(complete_graph(3))) ≈ 1       # every pair one hop apart
@assert efficiency(trues(3), 3; adjl=adjlist(path_graph(3))) ≈ 5 / 6       # (1 + 1 + 1/2) × 2 / 6
println("All toy-graph checks passed: closure impact, overlap, signed triads, frustration, Leontief series, efficiency.")  # success


# --- V4–V7. Checks that need results from later sections -----------------------------------------------------

# =============================================================================================================
# 4. Results
# =============================================================================================================

# --- A. Graph metrics ----------------------------------------------------------------------------------------

# --- A1. The network compared with random graphs -------------------------------------------------------------
# --- A1. Whole-network metrics against two random baselines --------------------------------------------------
"""Degree-preserving rewiring: swap the ends of two random edges nswap times (no self-loops or duplicates)."""
function double_edge_swap(g, nswap, rng; max_tries=10^6)          # define double_edge_swap() — purpose in the docstring above
    h = copy(g); el = [(src(e), dst(e)) for e in edges(h)]        # working copy and its edge list
    done = tries = 0                                              # successful swaps and attempts
    while done < nswap && tries < max_tries                       # until enough swaps are made
        tries += 1                                                # one more attempt
        i, j = rand(rng, 1:length(el), 2)                         # two random edges
        i == j && continue                                        # need two different edges
        (a, b), (c, d) = el[i], el[j]                             # their endpoints
        rand(rng, Bool) && ((c, d) = (d, c))                      # pick one of the two ways to swap
        (a == d || c == b || has_edge(h, a, d) || has_edge(h, c, b)) && continue  # would create a loop or duplicate
        rem_edge!(h, a, b); rem_edge!(h, c, d)                    # remove a–b and c–d ...
        add_edge!(h, a, d); add_edge!(h, c, b)                    # ... and add a–d and c–b instead
        el[i], el[j] = (a, d), (c, b)                             # update the edge list
        done += 1                                                 # count the swap
    end
    h                                                             # the rewired graph
end

"""Assortativity of a categorical node attribute (Newman's r from the mixing matrix)."""
function attr_assortativity(g, lab)                               # define attr_assortativity() — purpose in the docstring above
    cats = sort(unique(lab)); ix = Dict(c => i for (i, c) in enumerate(cats))  # category → index
    e = zeros(length(cats), length(cats))                         # mixing matrix
    for ed in edges(g)                                            # each edge counted in both directions
        a, b = ix[lab[src(ed)]], ix[lab[dst(ed)]]                 # categories of its two ends
        e[a, b] += 1; e[b, a] += 1                                # symmetric count
    end
    e ./= sum(e); ab = sum(sum(e; dims=1) .* sum(e; dims=2)')     # normalise; Σ a_i b_i
    (tr(e) - ab) / (1 - ab)                                       # Newman's assortativity coefficient
end

"""Ten whole-network metrics of a graph (path metrics on its largest component)."""
function summary_metrics(g)                                       # define summary_metrics() — purpose in the docstring above
    cc = connected_components(g); big = cc[argmax(length.(cc))]  # largest connected component
    h, _ = induced_subgraph(g, big)                               # its subgraph
    dm = [gdistances(h, s) for s in vertices(h)]                  # hop distances inside it
    pl = [d for row in dm for d in row if d > 0]                  # all pairwise distances (ordered pairs)
    n, m = nv(g), ne(g)                                           # nodes and edges
    Dict("airports" => n, "routes" => m,                          # size
         "density" => 2m / (n * (n - 1)),                         # share of possible routes that exist
         "mean degree" => 2m / n,                                 # average destinations per airport
         "largest component share" => length(big) / n,            # share in the giant component
         "avg clustering" => mean(local_clustering_coefficient(g)),  # mean local clustering coefficient
         "transitivity" => global_clustering_coefficient(g),      # global clustering (closed triangles)
         "avg path length (LCC)" => mean(pl),                     # mean flights between two airports
         "diameter (LCC)" => maximum(pl),                         # longest shortest path
         "degree assortativity" => assortativity(g))              # do hubs link to hubs?
end

const MNAMES = ["airports", "routes", "density", "mean degree", "largest component share", "avg clustering",  # row order
                "transitivity", "avg path length (LCC)", "diameter (LCC)", "degree assortativity"]  # of the table
obs = summary_metrics(G)                                          # metrics of the real network
rng = MersenneTwister(SEED)                                       # seeded random generator
er = [summary_metrics(SimpleGraph(N, ne(G); rng=MersenneTwister(rand(rng, 1:10^9)))) for _ in 1:10]  # 10 random graphs
cfg = [summary_metrics(double_edge_swap(G, 10 * ne(G), MersenneTwister(rand(rng, 1:10^9)))) for _ in 1:10]  # 10 rewirings
tab_metrics = DataFrame(metric=MNAMES,                            # one row per metric
                        US_network=[obs[m] for m in MNAMES],      # the real network
                        random_same_n_m=[mean(d[m] for d in er) for m in MNAMES],    # average over random graphs
                        rewired_same_degrees=[mean(d[m] for d in cfg) for m in MNAMES])  # average over rewired copies
display(rnd(tab_metrics, 4))                                      # show the table

# Figure A0: the metrics that differ between the real network and its two baselines.
show_m = ["avg clustering", "transitivity", "avg path length (LCC)", "diameter (LCC)", "degree assortativity"]  # metrics to plot
panels = map(show_m) do m_                                        # one small panel per metric
    vals = Vector(tab_metrics[tab_metrics.metric .== m_, 2:4][1, :])  # the three values of this metric
    q = bar(1:3, vals; color=["#1f77b4", "#bbbbbb", "#ff7f0e"], legend=false, title=m_,  # three bars
            xticks=(1:3, ["US", "random", "rewired"]), titlefontsize=8)  # bar labels
    hline!(q, [0]; color=:black, lw=0.6)                          # zero line (assortativity is negative)
    for (x, v) in enumerate(vals)                                 # write the value on each bar
        annotate!(q, x, v, text(@sprintf("%.2f", v), 7, v >= 0 ? :bottom : :top))  # value label
    end
    q                                                             # return the finished panel
end
p = plot(panels...; layout=(1, 5), size=(1400, 330),              # five panels side by side
         plot_title="Real network vs random graphs (same size) and rewired copies (same degrees)", plot_titlefontsize=10)  # axis labels, limits and title
show_fig(p, "A0_metrics")                                         # save and display

deg = degree(G)                                                   # degree (nonstop destinations) of every airport
k = sort(deg; rev=true)                                           # degrees from largest to smallest
kr = sort(degree(SimpleGraph(N, ne(G); rng=MersenneTwister(SEED))); rev=true)  # random-graph degrees
p1 = scatter(k, (1:N) ./ N; xscale=:log10, yscale=:log10, ms=2.5, color="#1f77b4", msw=0,  # empirical CCDF
             label="US airports", xlabel="degree k (nonstop destinations)", ylabel="share of airports with degree ≥ k",  # axis labels, limits and title
             title="Degree distribution (CCDF)")                  # labels of the left panel
plot!(p1, max.(kr, 1), (1:N) ./ N; color=:grey, label="random graph, same n and m")  # random CCDF
for i in topk(deg, 6)                                             # label the six largest hubs
    annotate!(p1, deg[i] * 1.05, mean(deg .>= deg[i]), text(NODES[i], 7, :left, :bottom))  # airport code
end
knn = [mean(deg[ADJL[i]]) for i in 1:N]                           # mean degree of each airport's neighbours
p2 = scatter(deg, knn; xscale=:log10, yscale=:log10, ms=2.5, alpha=0.5, msw=0, legend=false,  # one dot per airport
             xlabel="degree k", ylabel="mean degree of neighbours", title="Hubs link to small airports")  # axis labels, limits and title
show_fig(plot(p1, p2; layout=(1, 2), size=(1100, 400), margin=4Plots.mm), "A1_degree")  # save and display

btw = betweenness_centrality(G)                                   # betweenness: share of shortest paths through each airport
clo = closeness_centrality(G)                                     # closeness: (reachable / total distance), Wasserman–Faust
eig = zeros(N)                                                    # eigenvector centrality (giant component, 0 elsewhere)
let A = Matrix(adjacency_matrix(G))[LCC0, LCC0]                   # adjacency of the giant component
    F = eigen(Symmetric(float(A)))                                # eigen-decomposition
    v = abs.(F.vectors[:, end])                                   # leading eigenvector (Perron vector)
    eig[LCC0] = v ./ norm(v)                                      # unit length, like networkx
end
cent = DataFrame(iata=NODES, city=CITY, zone=ZONE, degree=deg,    # one row per airport ...
                 betweenness=btw, closeness=clo, eigenvector=eig) # ... with its four centralities
cent.deg_rank = rank_desc(cent.degree)                            # 1 = most destinations
cent.btw_rank = rank_desc(cent.betweenness)                       # 1 = highest betweenness
CM = ["degree", "betweenness", "closeness", "eigenvector"]        # the four centralities
rho = [corspearman(float.(cent[!, a]), float.(cent[!, b])) for a in CM, b in CM]  # rank correlations
println("Spearman rank correlation between centralities (all 605 airports):")  # header
println(DataFrame(hcat(CM, round.(rho; digits=3)), vcat(["measure"], CM)))       # correlation matrix
top15 = first(sort(cent, :betweenness; rev=true), 15)[:, [:iata, :city, :zone, :degree, :deg_rank, :betweenness, :btw_rank, :eigenvector]]  # top 15
display(rnd(top15, 4))                                            # show the table

# Figure A1b: how the four centralities agree, and where the top-betweenness airports rank by degree.
p1 = heatmap(CM, CM, rho; c=:blues, clims=(0, 1), yflip=true, colorbar_title="Spearman ρ",  # correlation heatmap
             title="Centralities measure different things", xrotation=30)  # axis labels, limits and title
for i in 1:4, j in 1:4                                            # write each correlation in its cell
    annotate!(p1, j - 0.5, i - 0.5, text(@sprintf("%.2f", rho[i, j]), 8, rho[i, j] > 0.7 ? :white : :black))  # write the value as text on the chart
end
t15 = reverse(top15)                                              # top airport drawn at the top
p2 = plot(; yticks=(1:15, t15.iata), xlims=(0, maximum(t15.betweenness) * 1.4), legend=:bottomright,  # panel with its labels, limits and title
          xlabel="betweenness centrality", title="Top 15 by betweenness (colour = time zone)")  # axis labels, limits and title
hbar!(p2, 1:15, t15.betweenness; color=[ZONE_COL[z] for z in t15.zone])  # bars coloured by zone
for (y, r) in enumerate(eachrow(t15))                             # annotate each bar with the degree rank
    annotate!(p2, r.betweenness, y, text("  degree rank #$(r.deg_rank)", 7, :left))
end
for z in ZONES                                                    # zone colour key
    scatter!(p2, [NaN], [NaN]; marker=:rect, msw=0, color=ZONE_COL[z], label=z)  # legend entry (no data)
end
show_fig(plot(p1, p2; layout=Plots.grid(1, 2; widths=[0.42, 0.58]), size=(1200, 460), margin=5Plots.mm), "A1b_centrality")  # save and display

# Anomalous centrality (Guimerà et al. 2005): betweenness far above what an airport's degree predicts.
mask = (cent.degree .> 1) .& (cent.betweenness .> 0)              # airports that can be shown on log axes
X_ = log10.(cent.degree[mask]); Y_ = log10.(cent.betweenness[mask])  # log degree, log betweenness
slope = cov(X_, Y_) / var(X_); icpt = mean(Y_) - slope * mean(X_)  # straight-line fit on log–log axes
r_val = cor(X_, Y_)                                               # correlation of the fit
cent.btw_residual = fill(NaN, N)                                  # residual column (empty by default)
cent.btw_residual[mask] = Y_ .- (icpt .+ slope .* X_)             # how far each airport sits above the fit
# rank airports with at least 5 routes (2-route seaplane bases on a bridge trivially have high residuals)
anom = first(sort(cent[mask .& (cent.degree .>= 5), :], :btw_residual; rev=true), 10)[:,  # 10 largest residuals
             [:iata, :city, :zone, :degree, :betweenness, :btw_rank, :btw_residual]]  # columns to show
p = plot(; xscale=:log10, yscale=:log10, xlabel="degree", ylabel="betweenness", size=(750, 500),  # one panel
         title="Degree vs betweenness, coloured by time zone", legend=:topleft)  # axis labels, limits and title
for z in ZONES                                                    # one colour per time zone
    s = mask .& (cent.zone .== z)                                 # airports in this zone
    scatter!(p, cent.degree[s], cent.betweenness[s]; ms=3, msw=0, alpha=0.7, color=ZONE_COL[z], label=z)  # draw the data
end
xs = range(minimum(X_), maximum(X_); length=50)                   # x values for the fitted line
plot!(p, 10 .^ xs, 10 .^ (icpt .+ slope .* xs); ls=:dash, color=:black, lw=1, label=@sprintf("log-log fit (r = %.2f)", r_val))  # panel with its labels, limits and title
for code in vcat(anom.iata[1:6], NODES[topk(deg, 4)])             # anomalous airports + 4 hubs
    i = IDX[code]; annotate!(p, deg[i] * 1.06, btw[i], text(code, 7, :left))  # airport code next to its dot
end
show_fig(p, "A2_anomalous")                                       # save and display
display(rnd(anom, 4))                                             # show the table


# --- A2. Level 1: random failures vs targeted closures -------------------------------------------------------
# --- A2. Level 1: random vs targeted removal ----------------------------------------------------------------
const STEPS = 60                                                  # number of airports removed in each run
const E0 = efficiency(trues(N), N)                                # efficiency of the intact network

"""LCC share and efficiency as airports are removed one by one (targeted orders recompute after each removal)."""
function removal_curve(kind; seed=0)                              # define removal_curve() — purpose in the docstring above
    open = trues(N)                                               # every airport open
    order = shuffle(MersenneTwister(seed), collect(1:N))          # shuffled order for the random strategy
    L, Ef = [length(LCC0) / N], [1.0]                             # values before any removal
    for s in 1:STEPS                                              # remove one airport per step
        if kind == :random                                        # random failure ...
            v = order[s]                                          # ... next airport in the shuffled order
        else                                                      # targeted attack on the open network
            idx = findall(open)                                   # airports still open
            h, _ = induced_subgraph(G, idx)                       # the network that remains
            sc = kind == :degree ? float.(degree(h)) : betweenness_centrality(h)  # recompute the centrality
            v = idx[argmax([(sc[k], NODES[idx[k]]) for k in eachindex(idx)])]  # highest score (ties: later code)
        end
        open[v] = false                                           # close the airport
        push!(L, lcc_size(open) / N)                              # share of all airports in the giant component
        push!(Ef, efficiency(open, N) / E0)                       # efficiency as a share of normal
    end
    L, Ef                                                         # two curves of length STEPS + 1
end

rand_runs = [removal_curve(:random; seed=s) for s in 0:49]        # 50 random-failure runs
RL = reduce(hcat, first.(rand_runs)); RE = reduce(hcat, last.(rand_runs))  # (STEPS+1) × 50 matrices
curves = ["random (mean of 50)" => (vec(mean(RL; dims=2)), vec(mean(RE; dims=2))),  # average random curve
          "highest degree first" => removal_curve(:degree),       # degree attack
          "highest betweenness first" => removal_curve(:betweenness)]  # betweenness attack
rand_lo = [quantile(RL[i, :], 0.05) for i in 1:STEPS+1]           # 5th percentile of random runs
rand_hi = [quantile(RL[i, :], 0.95) for i in 1:STEPS+1]           # 95th percentile of random runs
p1 = plot(0:STEPS, rand_lo; fillrange=rand_hi, fillalpha=0.2, color=:grey, lw=0, label="random, 5–95%",  # random band
          xlabel="airports removed", ylabel="share of airports in largest component", title="Fragmentation")  # axis labels, limits and title
p2 = plot(; xlabel="airports removed", ylabel="global efficiency (share of original)", title="Efficiency", legend=false)  # panel with its labels, limits and title
for ((lab, (L, Ef)), c) in zip(curves, ["grey", "#d62728", "#1f77b4"])  # one colour per strategy
    plot!(p1, 0:STEPS, L; color=c, label=lab)                     # giant-component curve
    plot!(p2, 0:STEPS, Ef; color=c, label=lab)                    # efficiency curve
end
show_fig(plot(p1, p2; layout=(1, 2), size=(1100, 400), margin=4Plots.mm), "A3_removal")  # save and display
rem_tab = DataFrame(strategy=first.(curves),                      # one row per strategy
                    LCC_after_10=[c[2][1][11] for c in curves], LCC_after_30=[c[2][1][31] for c in curves],  # (table columns continued)
                    LCC_after_60=[c[2][1][61] for c in curves],   # giant component after 10, 30, 60 removals
                    efficiency_after_10=[c[2][2][11] for c in curves], efficiency_after_30=[c[2][2][31] for c in curves])  # (table columns continued)
display(rnd(rem_tab, 3))                                          # show the table


# --- A3. Q1: detours or loss of access? ----------------------------------------------------------------------
# --- A3. Q1: close each airport alone — loss of access vs detours ------------------------------------------
q1r = [closure_impact([i]; per_node=true) for i in 1:N]           # close each airport in turn
q1 = DataFrame(iata=NODES, city=CITY, degree=deg, btw_rank=cent.btw_rank,  # one row per closure ...
               trips=[r.trips for r in q1r], lost=[r.lost for r in q1r],   # ... trips and trips lost ...
               detoured=[r.detoured for r in q1r], extra_hops=[r.extra for r in q1r])  # ... detours and extra flights
q1.effect = [l > 0 ? "loss of access" : d > 0 ? "detours only" : "no change" for (l, d) in zip(q1.lost, q1.detoured)]  # worst effect
q1.pct_lost = 100 .* q1.lost ./ q1.trips                          # share of trips lost
q1.pct_detoured = 100 .* q1.detoured ./ q1.trips                  # share of trips detoured
println(sort(collect(countmap(q1.effect)); by=last), "\n(team app: 64 loss of access / 66 detours only / 475 no change)")  # V4
q1_tab = sort(q1, :lost; rev=true)                                # most trips lost first
p = plot(; xscale=:log10, yscale=:log10, xlabel="% of trips needing extra connections", ylabel="% of trips lost",  # panel with its labels, limits and title
         title="Single-airport closures (dot size = degree)", size=(750, 500), legend=:bottomright)  # axis labels, limits and title
for (eff, c) in [("loss of access", "#d62728"), ("detours only", "#ff7f0e"), ("no change", "#bbbbbb")]  # one colour per class
    s = q1_tab[q1_tab.effect .== eff, :]                          # closures in this class
    scatter!(p, s.pct_detoured .+ 1e-3, s.pct_lost .+ 1e-3; ms=2 .+ sqrt.(s.degree) ./ 1.5, msw=0, alpha=0.7,  # +0.001 keeps zeros visible
             color=c, label="$eff ($(nrow(s)))")                  # bar colours
end
for code in unique(vcat(q1_tab.iata[1:6], sort(q1, :detoured; rev=true).iata[1:4]))  # label the worst closures
    r = q1[IDX[code], :]; annotate!(p, (r.pct_detoured + 1e-3) * 1.15, r.pct_lost + 1e-3, text(code, 7, :left))  # label each point or bar
end
show_fig(p, "A4_q1")                                              # save and display
display(rnd(first(q1_tab, 12)[:, [:iata, :city, :degree, :btw_rank, :lost, :pct_lost, :detoured, :pct_detoured, :extra_hops]], 3))# table

# Figure A4b: the 12 most damaging closures, trips lost vs trips detoured.
t12 = reverse(first(q1_tab, 12))                                  # top 12 by trips lost, top at the top
tot = t12.pct_lost .+ t12.pct_detoured                            # total bar length
p = plot(; yticks=(1:12, t12.iata))                               # one row per airport
hbar!(p, 1:12, t12.pct_lost; color="#d62728", label="% of trips lost")                    # lost share
hbar!(p, 1:12, tot; left=t12.pct_lost, color="#ff7f0e", label="% of trips detoured")      # detoured share after it
for (y, r) in enumerate(eachrow(t12))                             # write the city and degree next to each bar
    annotate!(p, tot[y], y, text("  $(r.city) (degree $(r.degree))", 7, :left))  # write the value as text on the chart
end
plot!(p; xlabel="% of all US trips", title="Most damaging single closures: loss of access vs detours",  # panel with its labels, limits and title
      xlims=(0, maximum(tot) * 1.4), size=(900, 460), legend=:bottomright)  # axis labels, limits and title
show_fig(p, "A4b_q1_top")                                         # save and display

# Do the centrality rankings predict which closures hurt? (Spearman, all 605 closures)
q1_pred = DataFrame(measure=["ρ with trips lost", "ρ with trips detoured"])  # one row per kind of damage
for m in CM                                                       # one column per centrality
    q1_pred[!, m] = [spearman(cent[!, m], q1[!, t])[1] for t in (:lost, :detoured)]  # rank correlation
end
display(rnd(q1_pred, 3))                                          # show the table

# Figure A4c: which centrality best predicts closure damage.
a_ = Vector(q1_pred[1, CM]); b_ = Vector(q1_pred[2, CM])          # ρ with lost, ρ with detoured
p = bar((1:4) .- 0.2, a_; bar_width=0.4, color="#d62728", label="trips lost")      # left bars
bar!(p, (1:4) .+ 0.2, b_; bar_width=0.4, color="#ff7f0e", label="trips detoured")  # right bars
for x in 1:4                                                      # write the values
    annotate!(p, x - 0.2, a_[x], text(@sprintf("%.2f", a_[x]), 7, :bottom))  # write the value as text on the chart
    annotate!(p, x + 0.2, b_[x], text(@sprintf("%.2f", b_[x]), 7, :bottom))  # write the value as text on the chart
end
plot!(p; xticks=(1:4, CM), ylabel="Spearman ρ with closure damage", ylims=(0, 0.75), size=(750, 360),  # panel with its labels, limits and title
      title="Betweenness predicts closure damage best")           # axis labels, limits and title
show_fig(p, "A4c_predictors")                                     # save and display


# --- A4. Q4: reopening order after a multi-airport disruption ------------------------------------------------
# --- A4. Q4: reopening order after a multi-airport disruption ----------------------------------------------
const K_CLOSE = 20                                                # number of airports closed by the disruption
closed0 = topk(btw, K_CLOSE)                                      # the disruption is held fixed for every order
const ZIDX = Dict(z => findall(ZONE .== z) for z in ZONES)        # airports of each zone

"""LCC share, efficiency, and per-zone share of airports in the largest component for a set of closed airports."""
function state(closed)                                            # define state() — purpose in the docstring above
    open = trues(N); open[collect(closed)] .= false               # airports that are open
    lab = zeros(Int, N); sizes = Int[]                            # component label of every open airport
    for s in 1:N                                                  # label components by BFS
        (open[s] && lab[s] == 0) || continue                      # unlabelled open airport starts a component
        push!(sizes, 0); c = length(sizes); lab[s] = c; q = [s]   # new component
        while !isempty(q)                                         # breadth-first search
            u = pop!(q); sizes[c] += 1                            # count the airport
            for w in ADJL[u]                                      # open, unlabelled neighbours join it
                (open[w] && lab[w] == 0) && (lab[w] = c; push!(q, w))  # open, unlabelled neighbours join the component
            end
        end
    end
    big = argmax(sizes)                                           # label of the largest component
    zshare = Dict(z => mean(lab[ZIDX[z]] .== big) for z in ZONES) # share of each zone inside it
    sizes[big] / N, efficiency(open, N), zshare                   # three measures of the network state
end

"""Reopen the closed airports one at a time in the order chosen by order_fn; return the order and the states."""
function reopen(order_fn; seed=0)                                 # define reopen() — purpose in the docstring above
    closed = copy(closed0)                                        # start from the full disruption
    traj = [state(closed)]                                        # state before any reopening
    seq = Int[]; rng_ = MersenneTwister(seed)                     # reopening order, random generator
    while !isempty(closed)                                        # until everything is open
        v = order_fn(closed, rng_)                                # choose the next airport
        filter!(!=(v), closed); push!(seq, v)                     # reopen it and record the choice
        push!(traj, state(closed))                                # record the new state
    end
    seq, traj                                                     # order and trajectory
end

"""Reopen the airport that gives the biggest immediate gain in the largest component (ties: efficiency)."""
greedy(closed, rng_) = closed[argmax([state(filter(!=(v), closed))[1:2] for v in closed])]  # one-line function — purpose in the docstring above

orders = ["degree (high first)" => (c, r) -> c[argmax(deg[c])],   # biggest airport first
          "betweenness (high first)" => (c, r) -> c[argmax(btw[c])],  # most central connector first
          "greedy (largest LCC gain)" => greedy]                  # best immediate gain first
rec = Dict(lab => reopen(fn) for (lab, fn) in orders)             # run the three deterministic orders
rand_rec = [reopen((c, r) -> rand(r, c); seed=s)[2] for s in 0:99]  # 100 random orders
rL = reduce(vcat, [[t[1] for t in trj]' for trj in rand_rec])                           # giant-component share, random runs (100 × 21)
rE = reduce(vcat, [[t[2] / E0 for t in trj]' for trj in rand_rec])                      # efficiency share, random runs
p1 = plot(0:K_CLOSE, [quantile(rL[:, i], 0.05) for i in 1:K_CLOSE+1]; fillrange=[quantile(rL[:, i], 0.95) for i in 1:K_CLOSE+1],  # panel with its labels, limits and title
          fillalpha=0.2, lw=0, color=:grey, label="", xlabel="airports reopened", ylabel="share of airports in largest component",  # axis labels, limits and title
          title="Recovery after closing the top $K_CLOSE by betweenness", legend=:bottomright)  # random band
plot!(p1, 0:K_CLOSE, vec(mean(rL; dims=1)); color=:grey, label="random (mean of 100)")  # random mean
p2 = plot(0:K_CLOSE, vec(mean(rE; dims=1)); color=:grey, label="random (mean of 100)", legend=false,  # panel with its labels, limits and title
          xlabel="airports reopened", ylabel="global efficiency (share of normal)", title="Recovery of efficiency")  # axis labels, limits and title
for ((lab, _), c) in zip(orders, ["#d62728", "#1f77b4", "#2ca02c"])  # one colour per order
    trj = rec[lab][2]                                              # its trajectory
    plot!(p1, 0:K_CLOSE, [t[1] for t in trj]; color=c, label=lab)  # giant-component curve
    plot!(p2, 0:K_CLOSE, [t[2] / E0 for t in trj]; color=c, label=lab)  # efficiency curve
end
show_fig(plot(p1, p2; layout=(1, 2), size=(1100, 400), margin=4Plots.mm), "A5_q4")  # save and display
q4_tab = DataFrame(order=[first.(orders); "random (mean of 100)"],  # one row per order
                   mean_LCC_share_during_recovery=[[mean(t[1] for t in rec[l][2]) for l in first.(orders)]; mean(rL)],  # (table columns continued)
                   mean_efficiency_during_recovery=[[mean(t[2] / E0 for t in rec[l][2]) for l in first.(orders)]; mean(rE)],  # (table columns continued)
                   first_five_reopened=[[join(NODES[rec[l][1][1:5]], ", ") for l in first.(orders)]; "—"])  # (table columns continued)
println("Closed airports: ", join(NODES[closed0], ", "))          # list the disruption
display(rnd(q4_tab, 3))                                           # show the table

# Figure A5b: average recovery under each order (area under the curves of Figure A5).
q4_plot = sort(q4_tab, :mean_LCC_share_during_recovery)           # order bars from worst to best
ys = 1:nrow(q4_plot)                                              # one row per order
p = plot()                                                        # one panel
hbar!(p, ys .+ 0.2, q4_plot.mean_LCC_share_during_recovery; h=0.4, color="#1f77b4", label="mean share connected")
hbar!(p, ys .- 0.2, q4_plot.mean_efficiency_during_recovery; h=0.4, color="#2ca02c", label="mean efficiency")
for (y, r) in enumerate(eachrow(q4_plot))                         # write the values
    annotate!(p, r.mean_LCC_share_during_recovery, y + 0.2, text(@sprintf(" %.2f", r.mean_LCC_share_during_recovery), 7, :left))  # write the value as text on the chart
    annotate!(p, r.mean_efficiency_during_recovery, y - 0.2, text(@sprintf(" %.2f", r.mean_efficiency_during_recovery), 7, :left))  # write the value as text on the chart
end
plot!(p; yticks=(ys, q4_plot.order), xlims=(0, 1), size=(800, 340), legend=:bottomright,  # panel with its labels, limits and title
      xlabel="average over the 20 reopening steps (1 = fully recovered throughout)", title="Which reopening order recovers fastest?")  # axis labels, limits and title
show_fig(p, "A5b_q4_summary")                                     # save and display

# Who regains access first? Step at which each zone has ≥ 90% of its airports back in the main component.
"""First reopening step at which zone z has at least `thr` of its airports in the main component (NaN if never)."""
first_step(trj, z; thr=0.9) = something(findfirst(t -> t[3][z] >= thr, trj), NaN) - 1  # one-line function — purpose in the docstring above

zone_tab = DataFrame(zone=ZONES, share_in_main_component_at_start=[rec["greedy (largest LCC gain)"][2][1][3][z] for z in ZONES])  # (table columns continued)
for (lab, _) in orders                                            # one column per deterministic order
    zone_tab[!, lab] = [first_step(rec[lab][2], z) for z in ZONES]  # step at which the zone is back
end
zone_tab[!, "random (median of 100)"] = [median(filter(!isnan, [first_step(trj, z) for trj in rand_rec])) for z in ZONES]  # (table columns continued)
display(rnd(zone_tab, 3))                                         # show the table

# Figure A5c: the reopening step at which each time zone is back (heatmap; lower = sooner).
steps = Matrix{Float64}(zone_tab[:, 3:end])                       # only the step columns
cols_ = ["degree", "betweenness", "greedy", "random (median)"]    # short order names
p = heatmap(cols_, ZONES, steps; c=cgrad(:RdYlGn, rev=true), clims=(0, K_CLOSE), yflip=true,  # green = early, red = late
            colorbar_title="reopening step when ≥ 90% are back", title="Who regains access first? (lower = sooner)", size=(850, 380))  # axis labels, limits and title
for i in 1:6, j in 1:4                                            # write the step in each cell
    annotate!(p, j - 0.5, i - 0.5, text(@sprintf("%.0f", steps[i, j]), 8))  # write the value as text on the chart
end
show_fig(p, "A5c_q4_zones")                                       # save and display


# --- B. Ties and homophily -----------------------------------------------------------------------------------

# --- B1. Tie strength, overlap, and the bridges that hold the network together -------------------------------
# --- B1. Tie strength and neighbourhood overlap (Granovetter; Easley–Kleinberg §3.3) ------------------------
EL = [(src(e), dst(e)) for e in edges(G)]                         # every route once, as (i, j) with i < j
bridge_set = Set((min(src(e), dst(e)), max(src(e), dst(e))) for e in bridges(G))  # routes whose removal disconnects
ties = DataFrame(u=first.(EL), v=last.(EL),                       # one row per route ...
                 strength=[STRENGTH[e] for e in EL],              # ... its strength ...
                 overlap=[overlap(ADJL, i, j) for (i, j) in EL],  # ... its neighbourhood overlap ...
                 km=[haversine(LAT[i], LON[i], LAT[j], LON[j]) for (i, j) in EL],  # ... its length ...
                 bridge=[e in bridge_set for e in EL])            # ... and whether it is a true bridge
ties.local_bridge = (coalesce.(replace(ties.overlap, NaN => 0.0), 0.0) .== 0) .& .!ties.bridge  # no shared neighbour, not a bridge
rho_so, p_so = spearman(ties.strength, ties.overlap)              # does overlap rise with strength?
ties.s = min.(ties.strength, 5)                                   # group routes by strength (5 = 5 or more)
grp = groupby(ties, :s; sort=true)                                # one group per strength level
semean(x) = std(x) / sqrt(length(x))                              # standard error of a mean
tie_tab = combine(grp, nrow => :routes,                           # routes per strength level
                  :overlap => (x -> mean(filter(!isnan, x))) => :mean_overlap,     # average overlap
                  :overlap => (x -> semean(filter(!isnan, x))) => :se_overlap,     # its standard error
                  :local_bridge => mean => :share_local_bridges,  # share that are local bridges
                  :bridge => mean => :share_bridges,              # share that are true bridges
                  :km => median => :median_km)                    # typical route length
tie_tab.share_of_routes = tie_tab.routes ./ nrow(ties)            # share of all routes
tie_tab.operating_airlines = [s < 5 ? string(s) : "5+" for s in tie_tab.s]  # label the last group "5+"
@printf("Spearman ρ(strength, overlap) = %.3f (p = %.1e); bridges: %d, local bridges: %d, articulation airports: %d\n",  # print a summary line
        rho_so, p_so, sum(ties.bridge), sum(ties.local_bridge), length(articulation(G)))  # headline numbers
p1 = bar(tie_tab.operating_airlines, tie_tab.share_of_routes; color="#1f77b4", legend=false,  # how common each strength is
         xlabel="airlines operating the route (tie strength)", ylabel="share of routes", title="Most routes are single-airline (weak) ties")  # axis labels, limits and title
p2 = plot(tie_tab.operating_airlines, tie_tab.mean_overlap; yerror=1.96 .* tie_tab.se_overlap, marker=:circle,  # mean ± 95% CI
          color="#d62728", legend=false, xlabel="airlines operating the route (tie strength)",
          ylabel="mean neighbourhood overlap", title="Stronger ties sit inside denser neighbourhoods")  # axis labels, limits and title
show_fig(plot(p1, p2; layout=(1, 2), size=(1100, 400), margin=4Plots.mm), "B1_ties")  # save and display
display(rnd(tie_tab[:, [:operating_airlines, :routes, :share_of_routes, :mean_overlap, :share_local_bridges, :share_bridges, :median_km]], 3))# show the table (rounded)

# Figure B1b: where the bridges are, and how long each kind of tie is.
xs = 1:nrow(tie_tab)                                              # one group per strength level
p1 = bar(xs .- 0.2, 100 .* tie_tab.share_bridges; bar_width=0.4, color="#d62728", label="true bridges")           # bridge share
bar!(p1, xs .+ 0.2, 100 .* tie_tab.share_local_bridges; bar_width=0.4, color="#ff7f0e", label="local bridges")   # local bridges
plot!(p1; xticks=(xs, tie_tab.operating_airlines), xlabel="airlines operating the route", ylabel="% of routes at this strength",  # panel with its labels, limits and title
      title="Bridges are almost all single-airline routes")       # axis labels, limits and title
p2 = bar(tie_tab.operating_airlines, tie_tab.median_km; color="#2ca02c", legend=false,  # median route length per level
         xlabel="airlines operating the route", ylabel="median route length (km)", title="Strong ties are long trunk routes")  # axis labels, limits and title
for (x, v) in enumerate(tie_tab.median_km)                        # write the value on each bar
    annotate!(p2, x - 0.5, v, text(@sprintf("%.0f", v), 7, :bottom))  # write the value as text on the chart
end
show_fig(plot(p1, p2; layout=(1, 2), size=(1100, 380), margin=4Plots.mm), "B1b_bridges")  # save and display

# Edge-removal test (Onnela et al. 2007): remove routes weakest-first vs strongest-first.
const FR = range(0, 0.8; length=33)                               # fractions of routes removed: 0% … 80%

"""Giant-component share as routes are removed in the given order (a permutation of the rows of `ties`)."""
function edge_curve(order)                                        # define edge_curve() — purpose in the docstring above
    h = copy(G); out = Float64[]; done = 0                        # working copy, results, routes removed so far
    for f in FR                                                   # step through the fractions
        target = floor(Int, f * length(order))                    # routes that should be gone at this step
        for k in done+1:target                                    # remove the next batch
            rem_edge!(h, ties.u[order[k]], ties.v[order[k]])      # remove the next route
        end
        done = target                                             # update the counter
        push!(out, maximum(length.(connected_components(h))) / N) # giant-component share
    end
    out                                                           # the curve
end

"""Removal order: shuffle (random tie-breaks), then a stable sort on `key`; missing overlaps (NaN) always go last."""
function removal_order(key, ascending, seed)                      # define removal_order() — purpose in the docstring above
    perm = shuffle(MersenneTwister(seed), collect(1:nrow(ties)))  # random tie-breaks
    vals = float.(ties[perm, key]); vals = ascending ? vals : -vals  # sort key (negated for descending)
    perm[sortperm(vals; alg=MergeSort)]                           # stable sort; NaN sorts last
end

ecurves = Pair{String, Vector{Float64}}[]                         # curve per removal order
for (lab, key, asc) in [("weakest (fewest airlines) first", :strength, true),   # Granovetter: weak first
                        ("strongest first", :strength, false),                 # strong first
                        ("lowest overlap first", :overlap, true),              # least embedded first
                        ("highest overlap first", :overlap, false)]            # most embedded first
    runs = [edge_curve(removal_order(key, asc, s)) for s in 0:19] # 20 random tie-breaks
    push!(ecurves, lab => vec(mean(reduce(hcat, runs); dims=2)))  # average curve
end
rand_e = [edge_curve(shuffle(MersenneTwister(100 + s), collect(1:nrow(ties)))) for s in 0:19]  # 20 random orders
push!(ecurves, "random order" => vec(mean(reduce(hcat, rand_e); dims=2)))  # average random curve
p = plot(; xlabel="share of routes removed", ylabel="share of airports in largest component",  # panel with its labels, limits and title
         title="Which routes hold the network together?", size=(750, 450), legend=:bottomleft)  # axis labels, limits and title
for ((lab, L), c, ls) in zip(ecurves, ["#d62728", "#1f77b4", "#ff7f0e", "#2ca02c", "grey"], [:solid, :solid, :dash, :dash, :dot])
    plot!(p, FR, L; color=c, ls=ls, label=lab)                    # one curve per order
end
show_fig(p, "B2_edge_removal")                                    # save and display
rnd(DataFrame(order=first.(ecurves), LCC_at_20pct_removed=[L[9] for (_, L) in ecurves],   # snapshots ...
              LCC_at_40pct_removed=[L[17] for (_, L) in ecurves], LCC_at_60pct_removed=[L[25] for (_, L) in ecurves]), 3)  # (table columns continued)


# --- B2. Homophily: routes stay inside regions ---------------------------------------------------------------
# --- B2. Homophily by region (time zone) and by distance -------------------------------------------------------
eu, ev = ties.u, ties.v                                           # endpoints of every route
cross_share(lab) = mean(lab[eu] .!= lab[ev])                      # share of routes whose ends have different labels
obs_cross = cross_share(ZONE)                                     # observed share of cross-zone routes
p_z = [mean(ZONE .== z) for z in ZONES]                           # share of airports in each zone
expected_formula = 1 - sum(p_z .^ 2)                              # Easley–Kleinberg: 1 − Σ p_g² under random mixing
rng = MersenneTwister(SEED)                                       # seeded random generator
null_cross = [cross_share(shuffle(rng, ZONE)) for _ in 1:2000]    # shuffle zones 2,000 times
assort_z = attr_assortativity(G, ZONE)                            # zone assortativity coefficient
meankm(la, lo) = mean(haversine.(la[eu], lo[eu], la[ev], lo[ev])) # mean route length for given coordinates
obs_km = meankm(LAT, LON)                                         # observed mean route length
null_km = map(1:2000) do _                                        # 2,000 shuffles of the airport locations
    pm = randperm(rng, N); meankm(LAT[pm], LON[pm])               # mean length after the shuffle
end
homo_tab = DataFrame(statistic=["share of routes crossing time zones", "mean route length (km)", "zone assortativity r"],  # (table columns continued)
                     observed=[obs_cross, obs_km, assort_z],      # observed values
                     null_mean=[mean(null_cross), mean(null_km), 0],  # expected under shuffling (2,000)
                     z=[(obs_cross - mean(null_cross)) / std(null_cross; corrected=false),  # (table columns continued)
                        (obs_km - mean(null_km)) / std(null_km; corrected=false), NaN],  # z-scores
                     p_one_sided=[(sum(null_cross .<= obs_cross) + 1) / 2001, (sum(null_km .<= obs_km) + 1) / 2001, NaN])  # (table columns continued)
@printf("Easley–Kleinberg expected cross-zone share 1 − Σp² = %.3f\n", expected_formula)  # textbook expectation
zi = Dict(z => i for (i, z) in enumerate(ZONES))                  # zone → row/column
mix = zeros(Int, 6, 6)                                            # routes between zone pairs (symmetric)
for (i, j) in zip(eu, ev)                                         # each route
    a, b = zi[ZONE[i]], zi[ZONE[j]]; mix[a, b] += 1; a != b && (mix[b, a] += 1)  # count it in both cells
end
display(rnd(homo_tab, 4))                                         # show the table

deg_z = [sum(deg[ZONE .== z]) for z in ZONES]                     # total degree of each zone
exp_mix = deg_z * deg_z' ./ sum(deg_z)                            # expected routes between zones given degrees ...
exp_mix .*= sum(mix) / sum(exp_mix)                               # ... scaled to the observed total
lr = log2.(max.(mix, 1e-9) ./ exp_mix)                            # log2(observed / expected)
lr[mix .== 0] .= -4                                               # empty cells shown at the bottom of the scale
p1 = heatmap(ZONES, ZONES, lr; c=:RdBu, clims=(-4, 4), yflip=true, xrotation=35,  # red = more routes than expected
             colorbar_title="log2(observed / expected given degrees)", title="Routes between time zones (numbers = routes)")  # axis labels, limits and title
for i in 1:6, j in 1:6                                            # write the number of routes in each cell
    annotate!(p1, j - 0.5, i - 0.5, text(string(mix[i, j]), 7, abs(lr[i, j]) > 2.3 ? :white : :black))  # write the value as text on the chart
end
p2 = histogram(null_km; bins=40, color=:grey, alpha=0.7, label="locations shuffled (2,000)",  # null distribution
               xlabel="mean route length (km)", ylabel="count", title="Routes are much shorter than chance", xlims=(0, Inf))  # axis labels, limits and title
vline!(p2, [obs_km]; color="#d62728", lw=2, label=@sprintf("observed %.0f km", obs_km))  # observed value
show_fig(plot(p1, p2; layout=Plots.grid(1, 2; widths=[0.55, 0.45]), size=(1250, 470), margin=6Plots.mm), "B3_homophily")  # save and display

# Figure B3b: share of routes that cross time zones, observed vs chance.
p = histogram(null_cross; bins=40, color=:grey, alpha=0.7, label="zones shuffled (2,000)", size=(750, 340),  # axis labels, limits and title
              xlabel="share of routes connecting two different time zones", ylabel="count", title="Routes stay inside their time zone")  # axis labels, limits and title
vline!(p, [obs_cross]; color="#d62728", lw=2, label=@sprintf("observed %.0f%%", 100obs_cross))  # observed share
vline!(p, [expected_formula]; color=:black, ls=:dot, lw=1.5, label=@sprintf("Easley–Kleinberg 1 − Σp² = %.0f%%", 100expected_formula))  # (continuation of the line above)
show_fig(p, "B3b_cross_zone")                                     # save and display


# --- B3. Communities vs time zones (Level 2.1) ---------------------------------------------------------------
# --- B3. Communities vs time zones (Level 2.1) and the airlines that cross community boundaries -------------
"""Newman modularity of a partition (vector of community labels) of graph g."""
function modularity_of(g, part)                                   # define modularity_of() — purpose in the docstring above
    m = ne(g); k = degree(g); q = 0.0                             # edges, degrees, running sum
    for e in edges(g)                                             # edges inside communities
        part[src(e)] == part[dst(e)] && (q += 1 / m)              # (continuation of the line above)
    end
    dtot = Dict{Int, Float64}()                                   # total degree per community
    for i in vertices(g); dtot[part[i]] = get(dtot, part[i], 0.0) + k[i]; end  # add up the weights per community
    q - sum((d / (2m))^2 for d in values(dtot))                   # Q = Σ_c [L_c/m − (d_c/2m)²]
end

"""Louvain community detection (Blondel et al. 2008) with random node order from `rng`."""
function louvain(g, rng; tol=1e-7)                                # define louvain() — purpose in the docstring above
    W = [Dict{Int, Float64}(w => 1.0 for w in neighbors(g, i)) for i in vertices(g)]  # weighted adjacency (level 0)
    member = collect(vertices(g))                                 # community of each original node
    while true                                                    # repeat until a level brings no gain
        n = length(W); k = [sum(values(W[i]); init=0.0) for i in 1:n]  # node strengths (self-loops counted in W[i][i])
        m2 = sum(k)                                               # 2 × total edge weight
        com = collect(1:n); tot = copy(k)                         # each node alone; community strength totals
        improved = false                                          # did this level move anyone?
        while true                                                # local moving phase
            moved = false                                         # nothing has moved yet in this pass
            for i in shuffle(rng, collect(1:n))                   # nodes in random order
                ci = com[i]; wc = Dict{Int, Float64}()            # current community, weights to neighbour communities
                for (j, w) in W[i]; j != i && (wc[com[j]] = get(wc, com[j], 0.0) + w); end  # add up the weights per community
                tot[ci] -= k[i]                                   # take i out of its community
                best, gain = ci, get(wc, ci, 0.0) - tot[ci] * k[i] / m2  # gain of staying
                for (c, w) in wc                                  # gain of joining each neighbour community
                    gc = w - tot[c] * k[i] / m2                   # modularity gain of joining community c
                    gc > gain + 1e-12 && ((best, gain) = (c, gc))  # keep the best gain so far
                end
                tot[best] += k[i]; com[i] = best                  # put i in the best community
                best != ci && (moved = true; improved = true)     # remember the move
            end
            moved || break                                        # a full pass without moves: local optimum
        end
        labels = unique(com); relab = Dict(c => t for (t, c) in enumerate(labels))  # renumber communities 1..K
        newmember = [relab[com[member[v]]] for v in eachindex(member)]  # community of each original node
        q_old = modularity_of(g, member); q_new = modularity_of(g, newmember)  # modularity before and after
        (improved && q_new - q_old > tol) || return member        # stop when the level brings no real gain
        member = newmember                                        # accept the level
        K = length(labels); W2 = [Dict{Int, Float64}() for _ in 1:K]  # aggregate graph: one node per community
        for i in 1:n, (j, w) in W[i]                              # sum the weights between communities
            a, b = relab[com[i]], relab[com[j]]; W2[a][b] = get(W2[a], b, 0.0) + w  # add the link weight between the two communities
        end
        W = W2                                                    # next level
    end
end

"""Final refinement: move single airports between communities while modularity improves."""
function refine(g, member, rng)                                   # define refine() — purpose in the docstring above
    com = copy(member); k = float.(degree(g)); m2 = sum(k)        # communities, degrees, 2 × edges
    tot = Dict{Int, Float64}()                                    # total degree per community
    for i in vertices(g); tot[com[i]] = get(tot, com[i], 0.0) + k[i]; end  # add up the weights per community
    moved = true                                                  # start with one pass
    while moved                                                   # repeat passes until nothing moves
        moved = false                                             # nothing has moved yet in this pass
        for i in shuffle(rng, collect(vertices(g)))               # airports in random order
            ci = com[i]; wc = Dict{Int, Float64}()                # current community, links to each community
            for j in neighbors(g, i); wc[com[j]] = get(wc, com[j], 0.0) + 1; end  # add up the weights per community
            tot[ci] -= k[i]                                       # take i out of its community
            best, gain = ci, get(wc, ci, 0.0) - tot[ci] * k[i] / m2  # gain of staying
            for (c, w) in wc                                      # gain of joining each neighbour community
                gc = w - tot[c] * k[i] / m2                       # modularity gain of joining community c
                gc > gain + 1e-12 && ((best, gain) = (c, gc))     # keep the best gain so far
            end
            tot[best] = get(tot, best, 0.0) + k[i]; com[i] = best # put i in the best community
            best != ci && (moved = true)                          # remember the move
        end
    end
    com                                                           # refined partition
end

"""Normalised mutual information (arithmetic normalisation) and adjusted Rand index of two labelings."""
function nmi_ari(a, b)                                            # define nmi_ari() — purpose in the docstring above
    n = length(a); ct = countmap(collect(zip(a, b)))              # contingency table
    ca, cb = countmap(a), countmap(b)                             # marginal counts
    H(c) = -sum(x / n * log(x / n) for x in values(c))            # entropy
    mi = sum(nij / n * log(n * nij / (ca[i] * cb[j])) for ((i, j), nij) in ct)  # mutual information
    c2(x) = x * (x - 1) / 2                                       # pairs among x items
    sij = sum(c2(x) for x in values(ct)); sa = sum(c2(x) for x in values(ca)); sb = sum(c2(x) for x in values(cb))  # pair counts for the adjusted Rand index
    expd = sa * sb / c2(n)                                        # expected index under random labelings
    mi / ((H(ca) + H(cb)) / 2), (sij - expd) / ((sa + sb) / 2 - expd)  # NMI, ARI
end

lv_runs = [refine(G, louvain(G, MersenneTwister(s)), MersenneTwister(s)) for s in 0:19]  # 20 Louvain runs (+ refinement)
qs = [modularity_of(G, p_) for p_ in lv_runs]                     # modularity of each run
best = lv_runs[argmax(qs)]; Q = maximum(qs)                       # keep the highest modularity
sizes_c = countmap(best); order_c = sort(collect(keys(sizes_c)); by=c -> (-sizes_c[c], minimum(findall(best .== c))))  # by size
comm = [findfirst(==(c), order_c) - 1 for c in best]              # community id 0, 1, … (0 = largest)
nmi_z, ari_z = nmi_ari(ZONE, comm)                                # agreement with time zones
ct = DataFrame(community=0:length(order_c)-1)                     # airports per community and zone
for z in ZONES; ct[!, z] = [sum((comm .== c) .& (ZONE .== z)) for c in ct.community]; end  # airports of each zone in each community
ct.airports = [sum(comm .== c) for c in ct.community]             # community size
hubs_of(c, k=3) = join(NODES[findall(comm .== c)[topk(deg[comm .== c], min(k, sum(comm .== c)))]], ", ")  # biggest airports
ct.largest_hubs = hubs_of.(ct.community)                          # three biggest airports of each community
@printf("Louvain (best of 20 seeds): %d communities, modularity Q = %.3f (seed range %.3f–%.3f); NMI with time zone = %.3f, ARI = %.3f\n",  # print a summary line
        nrow(ct), Q, minimum(qs), maximum(qs), nmi_z, ari_z)      # summary
crossing = comm[ties.u] .!= comm[ties.v]                          # routes between two communities
al_cross = countmap([a for (i, j) in EL[crossing] for a in AIRLINES[(i, j)]])  # crossing routes by airline
al_all = countmap([a for e in EL for a in AIRLINES[e]])           # all routes by airline
al_tab = DataFrame(airline=collect(keys(al_all)), all_routes=collect(values(al_all)))  # combine
al_tab.cross_community_routes = [get(al_cross, a, 0) for a in al_tab.airline]  # crossing routes of each airline
al_tab.share_of_its_routes_that_cross = al_tab.cross_community_routes ./ al_tab.all_routes  # share crossing
al_tab = first(sort(al_tab, [order(:cross_community_routes; rev=true), :airline]), 10)[:, [1, 3, 2, 4]]  # top 10 bridging airlines
display(ct)                                                       # show the table

# Figure B3c: the time-zone make-up of each community.
labels_c = ["C$(c): $(h)" for (c, h) in zip(ct.community, ct.largest_hubs)]  # community label with its hubs
ys = nrow(ct):-1:1                                                # largest community at the top
p = plot(; yticks=(ys, labels_c), xlabel="airports", size=(1000, 440), legend=:bottomright,  # panel with its labels, limits and title
         title=@sprintf("Communities vs time zones (NMI = %.2f, ARI = %.2f)", nmi_z, ari_z))  # axis labels, limits and title
left = zeros(nrow(ct))                                            # running total for stacked bars
for z in ZONES                                                    # one stacked segment per zone
    hbar!(p, ys, left .+ ct[!, z]; left=copy(left), color=ZONE_COL[z], label=z)  # add the segment
    left .+= ct[!, z]                                             # move the start of the next segment
end
show_fig(p, "B3c_comm_zones")                                     # save and display

pal = palette(:tab20)                                             # 20 distinct colours for communities
xs_, ys_ = Float64[], Float64[]                                   # every route as a line segment (NaN = break)
for (i, j) in EL                                                  # draw every route as a thin grey line ...
    abs(LON[i] - LON[j]) < 180 || continue                        # ... except lines that would wrap the date line
    append!(xs_, [LON[i], LON[j], NaN]); append!(ys_, [LAT[i], LAT[j], NaN])  # add the segment and a break
end
p = plot(xs_, ys_; color=:grey, lw=0.3, alpha=0.4, label="", xlims=(-180, -60), ylims=(15, 72), size=(1100, 520),  # panel with its labels, limits and title
         xlabel="longitude", ylabel="latitude", title=@sprintf("Louvain communities of the US domestic network (Q = %.3f)", Q),  # axis labels, limits and title
         legend=:bottomleft, legend_columns=2)                    # axis labels, limits and title
for c in ct.community                                             # draw the airports of each community
    s = findall(comm .== c)                                       # airports in this community
    scatter!(p, LON[s], LAT[s]; ms=2 .+ sqrt.(deg[s]) ./ 2, color=pal[c % 20 + 1], msw=0.2,  # size = degree
             label="C$c ($(length(s))): $(hubs_of(c, 2))")        # legend label
end
show_fig(p, "B4_communities")                                     # save and display
display(al_tab)                                                   # show the airline table

# Figure B4b: the airlines that fly routes between communities.
a10 = reverse(al_tab)                                             # largest at the top
p = plot(; yticks=(1:10, a10.airline))                            # one row per airline
hbar!(p, 1:10, a10.all_routes; color="#dddddd", label="all its domestic routes")             # all routes
hbar!(p, 1:10, a10.cross_community_routes; color="#9467bd", label="routes between communities")  # crossing routes
for (y, r) in enumerate(eachrow(a10))                             # write the share crossing
    annotate!(p, r.all_routes, y, text(@sprintf("  %.0f%% cross", 100r.share_of_its_routes_that_cross), 7, :left))  # write the value as text on the chart
end
plot!(p; xlabel="routes", xlims=(0, maximum(a10.all_routes) * 1.25), size=(900, 380), legend=:bottomright,  # panel with its labels, limits and title
      title="Network carriers do most of the bridging between communities")  # axis labels, limits and title
show_fig(p, "B4b_airlines")                                       # save and display


# --- B4. Q2: closures that look minor nationally but are severe for one region -------------------------------
# --- B4. Q2: closures that look minor nationwide but are severe for one community ------------------------------
C_IDS = [c for c in ct.community if sum(comm .== c) >= 10]        # regions: communities with ≥ 10 airports
q2 = DataFrame(iata=NODES, city=CITY, degree=deg)                 # one row per closure
q2.national_pct_lost = 100 .* q1.lost ./ q1.trips                 # national share lost
q2.worst_community_pct_lost = zeros(N); q2.community = Vector{Union{Missing, Int}}(missing, N)  # worst region
q2.worst_time_zone_pct_lost = zeros(N); q2.time_zone = fill("", N)  # worst time zone
for v in 1:N                                                      # every single closure from Q1
    r = q1r[v]                                                    # its per-origin counts
    for c in C_IDS                                                # check every region
        m_ = (comm .== c) .& ((1:N) .!= v)                        # origins in the region, excluding the closed airport
        ntrips = sum(r.valid_n[m_]); ntrips == 0 && continue      # trips starting in the region
        sh = sum(r.lost_n[m_]) / ntrips                              # share of the region's trips lost
        sh > q2.worst_community_pct_lost[v] / 100 && (q2.worst_community_pct_lost[v] = 100sh; q2.community[v] = c)  # keep the worst
    end
    wz = maximum((sum(r.lost_n[(ZONE .== z) .& ((1:N) .!= v)]) / max(1, sum(r.valid_n[(ZONE .== z) .& ((1:N) .!= v)])), z) for z in ZONES)  # worst-hit time zone (share lost, zone)
    q2.worst_time_zone_pct_lost[v] = 100wz[1]; q2.time_zone[v] = wz[2]  # same idea by time zone
end
q2.community_hubs = [ismissing(c) ? "" : hubs_of(c, 2) for c in q2.community]  # label of the worst region
q2.ratio = q2.worst_community_pct_lost ./ replace(q2.national_pct_lost, 0 => NaN)  # regional ÷ national
# "Minor nationally, severe regionally": regional share lost at least 5× the national share (and at least 2%)
hidden = sort(q2[(q2.national_pct_lost .< 5) .& (coalesce.(q2.ratio .>= 5, false)) .& (q2.worst_community_pct_lost .>= 2), :],  # closures that are minor nationally but severe regionally
              :worst_community_pct_lost; rev=true)                # most severe first
s = q2[(q2.national_pct_lost .> 0) .& (q2.worst_community_pct_lost .> 0), :]  # closures that strand anyone
p = scatter(s.national_pct_lost, s.worst_community_pct_lost; ms=2 .+ sqrt.(s.degree) ./ 1.5, msw=0, alpha=0.6, color="#9467bd",
            label="", xscale=:log10, yscale=:log10, xlabel="% of all US trips lost", ylabel="% of trips lost in the worst-hit community",  # axis labels, limits and title
            title="Closures that are small nationally but large regionally", size=(750, 500), legend=:bottomright)  # axis labels, limits and title
plot!(p, [0.1, 100], [0.1, 100]; ls=:dot, color=:black, label="same share nationally and regionally")  # equality line
plot!(p, [0.1, 20], [0.5, 100]; ls=:dash, color="#d62728", label="regional = 5 × national")             # 5× line
for code in ["ADQ", "JNU", "KTN", "DFW", "IAH", "BET", "ANC", "DEN", "ATL", "KKB"]  # label notable airports
    r = q2[IDX[code], :]; annotate!(p, r.national_pct_lost * 1.1, r.worst_community_pct_lost, text(code, 7, :left))  # label each point or bar
end
show_fig(p, "B5_q2")                                              # save and display
println("$(nrow(hidden)) closures lose < 5% of trips nationally but at least 5× that share in one community")  # count
display(rnd(first(hidden, 14)[:, [:iata, :city, :degree, :national_pct_lost, :worst_community_pct_lost, :community_hubs, :ratio]], 2))# show the table (rounded)

# Figure B5b: national vs regional damage side by side for the hidden cases.
h10 = reverse(first(hidden, 10))                                  # ten most severe, largest at the top
ys = 1:nrow(h10)                                                  # one row per closure
p = plot()                                                        # one panel
hbar!(p, ys .+ 0.2, h10.worst_community_pct_lost; h=0.4, color="#9467bd", label="trips lost in its region")  # regional bar
hbar!(p, ys .- 0.2, h10.national_pct_lost; h=0.4, color="#bbbbbb", label="trips lost nationally")            # national bar
for (y, r) in enumerate(eachrow(h10))                             # write both values
    annotate!(p, r.worst_community_pct_lost, y + 0.2, text(@sprintf(" %.1f%%", r.worst_community_pct_lost), 7, :left))  # write the value as text on the chart
    annotate!(p, r.national_pct_lost, y - 0.2, text(@sprintf(" %.1f%%", r.national_pct_lost), 7, :left))  # write the value as text on the chart
end
plot!(p; yticks=(ys, ["$(r.iata) $(r.city) (region: $(r.community_hubs))" for r in eachrow(h10)]), xlabel="% of trips lost",  # panel with its labels, limits and title
      xlims=(0, 115), title="Small nationally, severe regionally", size=(900, 440), legend=:bottomright)  # axis labels, limits and title
show_fig(p, "B5b_q2_pairs")                                       # save and display


# --- B5. Q3: backup pairs and shared exposure ----------------------------------------------------------------
# --- B5. Q3: backup pairs — airports that substitute for each other ----------------------------------------
# Exact enumeration: {u, v} is a 2-airport cut if v is an articulation point of G − u but not of G.
art0 = Set(articulation(G))                                       # airports whose closure alone strands someone
cut_pairs = Set{Tuple{Int,Int}}()                                 # candidate backup pairs
for u in 1:N                                                      # close one airport ...
    u in art0 && continue                                         # ... that strands nobody alone
    keep_ = setdiff(1:N, u); h, vmap = induced_subgraph(G, keep_) # the network without it
    for a in articulation(h)                                      # airports that now strand someone ...
        v = vmap[a]                                               # ... (original index)
        v in art0 || push!(cut_pairs, (min(u, v), max(u, v)))     # ... although neither did so alone → a backup pair
    end
end
const IU = [(i, j) for j in 1:N for i in 1:j-1]                   # each unordered pair once
rows_q3 = DataFrame()                                             # one row per backup pair
for (u, v) in cut_pairs                                           # describe each pair
    D1, open = dist_without([u, v])                               # distances with both closed
    Du, _ = dist_without([u]); Dv, _ = dist_without([v])          # distances with only one closed
    only_joint = [open[i] && open[j] && D1[i, j] == INF && D0[i, j] != INF && Du[i, j] != INF && Dv[i, j] != INF  # trips lost only when both airports close
                  for i in 1:N, j in 1:N]                         # trips lost only when both close
    h, vmap = induced_subgraph(G, setdiff(1:N, [u, v]))           # network after the joint closure
    cc = connected_components(h); main_after = Set(vmap[cc[argmax(length.(cc))]])  # its main component
    stranded = sort([NODES[i] for i in 1:N if any(only_joint[i, :]) && !(i in main_after)])  # airports cut off from it
    a, b = sort([NODES[u], NODES[v]])                             # pair label in alphabetical order
    push!(rows_q3, (pair="$(a)–$(b)", u=IDX[a], v=IDX[b],             # pair label and indices
                    km_apart=haversine(LAT[u], LON[u], LAT[v], LON[v]),  # distance
                    same_zone=ZONE[u] == ZONE[v], zone=ZONE[u] == ZONE[v] ? ZONE[u] : "mixed",  # time zone
                    trips_lost_only_if_both_close=sum(only_joint[i, j] for (i, j) in IU),  # damage that needs both closures
                    airports_stranded=length(stranded),            # number of airports cut off
                    stranded=join(stranded[1:min(8, end)], " ") * (length(stranded) > 8 ? " …" : ""),  # their codes
                    neighbour_jaccard=length(intersect(ADJL[u], ADJL[v])) / length(union(ADJL[u], ADJL[v]))))  # shared destinations
end
q3 = sort(rows_q3[rows_q3.trips_lost_only_if_both_close .> 0, :], [order(:trips_lost_only_if_both_close; rev=true), :pair])  # sort
all_km = [haversine(LAT[i], LON[i], LAT[j], LON[j]) for (i, j) in IU]  # distance between every pair of airports
@printf("%d backup pairs (neither closure alone strands anyone, both together do). Median distance apart %.0f km vs %.0f km for all airport pairs; %.0f%% are within 300 km; %.0f%% share a time zone.\n",  # print a summary line
        nrow(q3), median(q3.km_apart), median(all_km), 100mean(q3.km_apart .< 300), 100mean(q3.same_zone))  # summary
display(rnd(q3[:, [:pair, :zone, :km_apart, :trips_lost_only_if_both_close, :airports_stranded, :stranded, :neighbour_jaccard]], 2))# show the table (rounded)

# Figure B6a: where the backup pairs are (each pair joined by a red line, stranded airports in black).
views = [("Alaska", (-172, -140), (54, 68)), ("Lower 48 and Hawaii", (-162, -66), (18, 50))]  # map extents
maps = map(views) do (title, xl, yl)                              # draw both maps
    q = scatter(LON, LAT; ms=1.5, msw=0, color="#cccccc", label="", xlims=xl, ylims=yl,  # every airport as a light dot
                xlabel="longitude", ylabel="latitude", title="Backup pairs: $title")  # axis labels, limits and title
    for r in eachrow(q3)                                          # each backup pair
        plot!(q, LON[[r.u, r.v]], LAT[[r.u, r.v]]; color="#d62728", lw=1.5, label="")  # link the two airports
        scatter!(q, LON[[r.u, r.v]], LAT[[r.u, r.v]]; ms=4, msw=0, color="#d62728", label="")  # the pair
        for w in split(replace(r.stranded, " …" => ""))           # airports this pair protects
            scatter!(q, [LON[IDX[w]]], [LAT[IDX[w]]]; marker=:x, ms=4, color=:black, label="")  # stranded airport
        end
        if title != "Alaska" && xl[1] < LON[r.u] < xl[2] && yl[1] < LAT[r.u] < yl[2]  # label pairs outside Alaska
            annotate!(q, LON[r.u] + 0.8, LAT[r.u] + 0.8, text(r.pair, 7, :left))  # write the value as text on the chart
        end
    end
    q                                                             # return the finished panel
end
scatter!(maps[1], [NaN], [NaN]; color="#d62728", msw=0, label="backup pair", legend=:bottomleft)        # legend entries
scatter!(maps[1], [NaN], [NaN]; marker=:x, color=:black, label="airport stranded if both close")  # legend entry (no data)
show_fig(plot(maps...; layout=Plots.grid(1, 2; widths=[0.4, 0.6]), size=(1300, 460), margin=4Plots.mm), "B6a_q3_map")  # save and display

# Backup hubs for detours: pairs among the 30 busiest airports whose joint closure is worse than the two alone.
hubs = topk(deg, 30)                                              # 30 largest airports
syn = DataFrame()                                                 # one row per hub pair
for a in 1:30, b in a+1:30                                        # all 435 pairs
    u, v = hubs[a], hubs[b]; both = closure_impact([u, v])        # close both together
    add = q1.detoured[u] + q1.detoured[v]                         # sum of the two single closures
    push!(syn, (pair="$(NODES[u])–$(NODES[v])", km_apart=haversine(LAT[u], LON[u], LAT[v], LON[v]),  # pair and distance
                detoured_if_both_close=both.detoured, sum_of_single_closures=add,  # joint vs separate detours
                extra_synergy=both.detoured - add, lost_if_both=both.lost))  # extra detours and trips lost
end
sort!(syn, [order(:extra_synergy; rev=true), :pair])              # largest extra first
rho_syn, p_syn = spearman(syn.km_apart, syn.extra_synergy)        # are closer hub pairs worse together?
p1 = histogram(all_km; bins=50, normalize=:pdf, color=:grey, alpha=0.6, label="all airport pairs",  # all distances
               xlabel="distance between the two airports (km)", ylabel="density", title="Backup pairs are close together")  # axis labels, limits and title
histogram!(p1, q3.km_apart; bins=25, normalize=:pdf, color="#d62728", alpha=0.7, label="backup pairs ($(nrow(q3)))")
p2 = scatter(syn.km_apart, syn.extra_synergy; ms=2.5, msw=0, alpha=0.6, legend=false,  # one dot per hub pair
             xlabel="km apart", ylabel="extra detoured trips when both close", title="Hub pairs: joint closure beyond the sum of singles")  # axis labels, limits and title
for i in 1:6; annotate!(p2, syn.km_apart[i] + 40, syn.extra_synergy[i], text(syn.pair[i], 7, :left)); end  # six largest
show_fig(plot(p1, p2; layout=(1, 2), size=(1100, 400), margin=4Plots.mm), "B6_q3")  # save and display
@printf("Hub pairs: Spearman ρ(distance, synergy) = %.3f (p = %.2g)\n", rho_syn, p_syn)  # correlation
display(rnd(first(syn, 10), 1))                                   # show the table


# --- C. Structural balance in the signed airline network -----------------------------------------------------
# --- C. Structural balance in the signed airline network ----------------------------------------------------
# Positive evidence = cooperation: airline A sells seats (codeshare 'Y') on a route that exactly one airline B operates.
# Negative evidence = rivalry: two airlines both operate the same nonstop route (same direction).
coop = Dict{Tuple{String,String}, Int}(); comp = Dict{Tuple{String,String}, Int}()  # evidence counters per airline pair
for g in groupby(us_any, [:src, :dst])                            # look at each directed route
    operators = sort(unique(g.airline[.!g.cs]))                   # airlines that fly it themselves
    marketers = sort(setdiff(unique(g.airline[g.cs]), operators)) # airlines that only sell seats on it
    if length(operators) == 1                                     # the flying airline is known for sure ...
        for m_ in marketers                                       # ... so each seller cooperates with it
            key = upair(m_, operators[1]); coop[key] = get(coop, key, 0) + 1  # one more codeshare route
        end
    end
    for a in 1:length(operators), b in a+1:length(operators)      # every pair of airlines flying the route ...
        key = upair(operators[a], operators[b]); comp[key] = get(comp, key, 0) + 1  # ... is a pair of rivals
    end
end

"""Signed airline graph: + if cooperation evidence wins, − if competition evidence wins."""
function signed_graph(; min_coop=1, min_comp=1, rule=:majority)   # define signed_graph() — purpose in the docstring above
    S = SignedG()                                                 # empty signed graph
    for key in sort(collect(union(keys(coop), keys(comp))))       # every pair with any evidence (sorted → reproducible)
        c, k = get(coop, key, 0), get(comp, key, 0)               # cooperation and competition counts
        sign = if rule == :coop_wins                              # alternative rule: any codeshare means partners
            c >= min_coop ? 1 : (k >= min_comp ? -1 : 0)          # sign from the evidence counts
        else                                                      # baseline rule: majority of evidence
            (c >= min_coop && c >= k) ? 1 : ((k >= min_comp && k > c) ? -1 : 0)  # sign from the evidence counts
        end
        sign != 0 && add_signed!(S, key[1], key[2], sign)         # keep pairs that receive a sign
    end
    S                                                             # the signed graph
end

# Why the majority rule: OpenFlights codeshare flags are noisy, so "any codeshare = partner" turns big rivals into allies.
big_pairs = ["AA UA", "AA DL", "DL UA", "AA WN", "DL AF", "DL KL", "UA LH", "UA AC", "AS AA", "AS DL", "DL VS", "AA BA"]  # pairs to show
evid = DataFrame(pair=replace.(big_pairs, " " => "–"),            # pair label
                 codeshare_routes_coop=[get(coop, upair(split(p_)...), 0) for p_ in big_pairs],  # cooperation evidence
                 routes_both_fly_comp=[get(comp, upair(split(p_)...), 0) for p_ in big_pairs])   # competition evidence
evid.sign_any_codeshare = ifelse.(evid.codeshare_routes_coop .>= 1, "+", "−")                    # sign under the naive rule
evid.sign_majority_used = ifelse.(evid.codeshare_routes_coop .>= evid.routes_both_fly_comp, "+", "−")  # sign we use
println(evid, "\n")                                               # show the evidence
S = signed_graph()                                                # build the signed network with the baseline rule
const ALLIANCE = Dict(                                            # alliance membership in June 2014 (OpenFlights snapshot)
    "Star Alliance" => split("UA AC LH NH OZ SQ TG NZ LX OS SN LO SK TP TK ET SA MS A3 CA BR CM AV TA OU JP ZH"),  # members of this alliance
    "oneworld" => split("AA US BA IB QF CX JL AY LA LP XL 4M 4C JJ QR RJ AB UL S7 MH"),  # members of this alliance
    "SkyTeam" => split("DL AF KL AZ KE AM AR CI MU CZ OK RO SU SV ME KQ UX VN MF GA"))  # members of this alliance
alli = Dict(String(a) => k for (k, v) in ALLIANCE for a in v)     # airline code → alliance
sg = Dict(n => get(alli, n, "unaligned") for n in keys(S))        # alliance of every airline in S
SE = signed_edges(S)                                              # every signed tie once
npos = count(e -> e[3] > 0, SE)                                   # number of positive ties
@printf("Signed airline network: %d airlines, %d ties (%d positive, %d negative)\n", length(S), length(SE), npos, length(SE) - npos)  # print a summary line
println(sort(collect(countmap(values(sg))); by=x -> -x[2]))       # airlines per alliance

# Figure C0: cooperation vs competition evidence for the main airline pairs.
ev = reverse(evid); ys = 1:nrow(ev)                               # first pair at the top
p = plot(; ylims=(0.3, nrow(ev) + 0.7))                           # one panel
hbar!(p, ys, ev.codeshare_routes_coop; color="#2ca02c", label="codeshare routes (cooperation)")  # to the right
hbar!(p, ys, -ev.routes_both_fly_comp; color="#d62728", label="routes both fly (competition)")   # to the left
for (y, r) in enumerate(eachrow(ev))                              # write the sign used next to each pair
    annotate!(p, max(r.codeshare_routes_coop, 0) + 5, y, text("sign $(r.sign_majority_used)", 7, :left))  # write the value as text on the chart
end
vline!(p, [0]; color=:black, lw=0.8, label="")                    # zero line
plot!(p; yticks=(ys, ev.pair), xlabel="← routes both fly        codeshare routes →", size=(900, 440), xlims=(-160, 190), legend=:bottomleft,  # panel with its labels, limits and title
      title="Evidence behind each tie (majority decides the sign)")  # axis labels, limits and title
show_fig(p, "C0_evidence")                                        # save and display

"""The signed graph with the same ties as `edges_` but the given signs."""
function with_signs(edges_, signs_)                               # define with_signs() — purpose in the docstring above
    Sx = SignedG()                                                # new graph with the same ties ...
    for ((u, v, _), s) in zip(edges_, signs_); add_signed!(Sx, u, v, s); end  # ... but these signs
    Sx                                                            # return the signed graph
end
obs_t = triad_counts(S)                                           # observed triangle counts by type
signs = [e[3] for e in SE]                                        # list of all signs
rng = MersenneTwister(SEED)                                       # seeded random generator
null_t = reduce(vcat, [triad_counts(with_signs(SE, shuffle(rng, signs)))' for _ in 1:1000])  # 1,000 sign shuffles (1000 × 4)
tri_tab = DataFrame(triangle=["+ + +  (balanced)", "+ + −  (unbalanced)", "+ − −  (balanced)", "− − −  (strong: unbalanced; weak: OK)"],  # (table columns continued)
                    observed=obs_t, expected_signs_shuffled=vec(mean(null_t; dims=1)), sd=vec(std(null_t; dims=1, corrected=false)))  # (table columns continued)
tri_tab.z = (tri_tab.observed .- tri_tab.expected_signs_shuffled) ./ tri_tab.sd  # over/under-representation
tri_tab.share_of_triangles = tri_tab.observed ./ sum(obs_t)       # share of each type
strong = (obs_t[1] + obs_t[3]) / sum(obs_t)                       # strongly balanced share (even number of negatives)
weak = 1 - obs_t[2] / sum(obs_t)                                  # weakly balanced share (everything except ++−)
null_strong = (null_t[:, 1] .+ null_t[:, 3]) ./ sum(null_t; dims=2)  # same under shuffling
null_weak = 1 .- null_t[:, 2] ./ sum(null_t; dims=2)              # same under shuffling
@printf("Strongly balanced triangles: %.1f%% (shuffled %.1f%%); weakly balanced: %.1f%% (shuffled %.1f%%, p = %.3f)\n",  # print a summary line
        100strong, 100mean(null_strong), 100weak, 100mean(null_weak), (sum(null_weak .>= weak) + 1) / 1001)  # (values continued from the line above)
display(rnd(tri_tab, 2))                                          # show the table

# Frustration (edges breaking weak balance) of the alliance partition vs the best partition we can find.
"""Partition of airlines by 2014 alliance; each unaligned airline is its own group."""
alliance_part(Sx) = Dict(n => get(alli, n, "U:" * n) for n in keys(Sx))  # one-line function — purpose in the docstring above

"""Greedy node moves that lower frustration (a node may also open a new group)."""
function local_search(Sx, start, rng_; sweeps=30)                 # define local_search() — purpose in the docstring above
    part = copy(start); nodes_ = sort(collect(keys(Sx)))          # current partition, airlines to visit
    for _ in 1:sweeps                                             # repeat sweeps until nothing moves
        moved = false                                             # did any airline move in this sweep?
        shuffle!(rng_, nodes_)                                    # visit airlines in random order
        for n in nodes_                                           # try to move each airline
            groups = sort(unique(vcat([part[m] for m in keys(Sx[n])], part[n], "new:" * n)))  # neighbours' groups or a new one
            cost(g) = sum(((g == part[m]) == (s < 0)) for (m, s) in Sx[n])  # frustrated ties of n if it joins g
            g_best = groups[argmin([(cost(g), g != part[n], g) for g in groups])]  # cheapest group (stay if tied)
            if cost(g_best) < cost(part[n])                       # moving helps ...
                part[n] = g_best; moved = true                    # ... so move
            end
        end
        moved || break                                            # a full sweep without moves: a local optimum
    end
    part                                                          # final partition
end

rng_ls = MersenneTwister(SEED)                                    # seeded generator for the local search
F_all = frustration(S, alliance_part(S))                          # frustration of the real alliances
starts = vcat([alliance_part(S)], [Dict(n => string(rand(rng_ls, 0:5)) for n in sort(collect(keys(S)))) for _ in 1:59])  # + 59 random starts
cands = [local_search(S, st, rng_ls) for st in starts]            # improve each start
Fc = [frustration(S, p_) for p_ in cands]                         # frustration of each result
F_best = minimum(Fc); best_part = cands[argmin(Fc)]               # best partition found
names_ = sort(collect(keys(S))); lab_a = [alliance_part(S)[n] for n in names_]  # airlines and their alliance labels
F_null = [frustration(S, Dict(zip(names_, shuffle(rng, lab_a)))) for _ in 1:1000]  # labels shuffled 1,000 times
aligned = [n for n in names_ if haskey(alli, n)]                  # airlines that belong to an alliance
optimal = cands[Fc .== F_best]                                    # several partitions reach the minimum
ari_part = mean(nmi_ari([alli[n] for n in aligned], [p_[n] for n in aligned])[2] for p_ in optimal)  # agreement (ARI)
same(a, b) = mean(p_[a] == p_[b] for p_ in optimal)               # share of optimal partitions grouping a with b
stab = DataFrame(pairing=["UA, DL and AA in three different groups", "DL with Air France (AF)", "UA with Lufthansa (LH)",  # (table columns continued)
                          "AA with Qantas (QF)", "AA with British Airways (BA)", "Alaska (AS) with AA", "Alaska (AS) with DL"],  # (table columns continued)
                 share_of_optimal_partitions=[mean(length(Set([p_["UA"], p_["DL"], p_["AA"]])) == 3 for p_ in optimal),  # (table columns continued)
                                              same("DL", "AF"), same("UA", "LH"), same("AA", "QF"), same("AA", "BA"),  # (values continued from the line above)
                                              same("AS", "AA"), same("AS", "DL")])  # (values continued from the line above)
println("share of the $(length(optimal)) optimal partitions:"); println(rnd(stab, 2), "\n")  # stability numbers
bal_tab = DataFrame(partition=["2014 alliances (+ unaligned singletons)", "alliance labels shuffled (mean of 1,000)",  # (table columns continued)
                               "best partition found (local search, 60 starts)"],  # (table columns continued)
                    frustrated_ties=[F_all, mean(F_null), F_best],  # (table columns continued)
                    share_of_ties=[F_all, mean(F_null), F_best] ./ length(SE))  # as a share of all ties
@printf("Mean ARI between the optimal partitions and alliance membership (aligned airlines): %.3f\n", ari_part)  # print a summary line
display(rnd(bal_tab, 3))                                          # show the table

# Figure C1a: which airline pairings hold in every optimal partition.
st = reverse(stab); v_ = st.share_of_optimal_partitions           # first item at the top
p = plot(; legend=false, yticks=(1:nrow(st), st.pairing))       # one row per pairing
hbar!(p, 1:nrow(st), v_; color=[x == 1 ? "#2ca02c" : x == 0 ? "#d62728" : "#ff7f0e" for x in v_])  # always / never / sometimes
for (y, x) in enumerate(v_); annotate!(p, x, y, text(@sprintf(" %.0f%%", 100x), 7, :left)); end  # write the share
plot!(p; xlims=(0, 1.15), xlabel="share of the $(length(optimal)) partitions with minimum frustration", size=(800, 340),  # panel with its labels, limits and title
      title="Camps form around the three US majors and their partners")  # axis labels, limits and title
show_fig(p, "C1a_stability")                                      # save and display

# Which ties break the alliance pattern? Positive ties across alliances and negative ties inside one.
part_a = alliance_part(S)                                         # alliance partition
viol = [(u, v) for (u, v, s) in SE if (part_a[u] == part_a[v]) == (s < 0)]  # frustrated ties under alliances
by_airline = countmap(vcat(first.(viol), last.(viol)))            # frustrated ties per airline
who = DataFrame(airline=names_, alliance=[sg[n] for n in names_], ties=[length(S[n]) for n in names_],  # (table columns continued)
                frustrated_ties=[get(by_airline, n, 0) for n in names_])  # signed ties and frustrated ties per airline
who.share_frustrated = who.frustrated_ties ./ who.ties            # share of its ties that break the pattern
who = first(sort(who, [order(:frustrated_ties; rev=true), :airline]), 12)  # 12 most frustrated airlines
p1 = bar((1:4) .- 0.2, tri_tab.observed; bar_width=0.4, label="observed", color="#1f77b4")  # observed counts
bar!(p1, (1:4) .+ 0.2, tri_tab.expected_signs_shuffled; bar_width=0.4, yerror=1.96 .* tri_tab.sd, color=:grey,  # draw the bars
     label="signs shuffled")                                      # expected counts ± 95%
plot!(p1; xticks=(1:4, ["+++", "++−", "+−−", "−−−"]), ylabel="triangles", title="Signed triangles among airlines", legend=:topleft)  # panel with its labels, limits and title
p2 = histogram(F_null; bins=30, color=:grey, alpha=0.7, label="alliance labels shuffled",  # null distribution
               xlabel="frustrated ties (break weak balance)", ylabel="count", title="Alliances explain the signs no better than chance")  # axis labels, limits and title
vline!(p2, [F_all]; color="#d62728", lw=2, label="actual alliances: $F_all")                # real alliances
vline!(p2, [F_best]; color="#2ca02c", lw=2, ls=:dash, label="best partition found: $F_best")  # best partition
show_fig(plot(p1, p2; layout=(1, 2), size=(1200, 420), margin=4Plots.mm), "C1_balance")    # save and display
display(rnd(who, 3))                                              # show the table

# Figure C1b: the airlines with the most ties that break the alliance pattern.
w12 = reverse(who); ys = 1:nrow(w12)                              # largest at the top
p = plot(; yticks=(ys, w12.airline))                              # one row per airline
hbar!(p, ys, w12.ties; color="#eeeeee", label="all its signed ties")                                  # all ties
hbar!(p, ys, w12.frustrated_ties; color=[ALLI_COL[a] for a in w12.alliance], label="frustrated ties")  # coloured by alliance
for (y, r) in enumerate(eachrow(w12))                             # write the alliance and share
    annotate!(p, r.ties, y, text(@sprintf("  %s, %.0f%% frustrated", r.alliance, 100r.share_frustrated), 7, :left))  # write the value as text on the chart
end
plot!(p; xlabel="signed ties", xlims=(0, maximum(w12.ties) * 1.6), size=(850, 380), legend=:bottomright,  # panel with its labels, limits and title
      title="Airlines whose ties break the alliance pattern (colour = alliance)")  # axis labels, limits and title
show_fig(p, "C1b_who")                                            # save and display

# Sensitivity of the balance result to the sign rule.
sens_tab = DataFrame()                                            # one row per rule
for (lab, kw) in [("baseline: majority of evidence decides the sign", (;)),                        # rule used
                  ("majority, stricter: ≥ 2 codeshares, ≥ 3 shared routes", (min_coop=2, min_comp=3)),  # stricter
                  ("any codeshare = + (ignores competition evidence)", (rule=:coop_wins,))]     # naive rule
    Sx = signed_graph(; kw...); el = signed_edges(Sx); sx = [e[3] for e in el]  # signed graph under this rule
    t = triad_counts(Sx)                                          # its triangle counts
    nt = reduce(vcat, [triad_counts(with_signs(el, shuffle(rng, sx)))' for _ in 1:300])  # 300 sign shuffles
    Fa = frustration(Sx, alliance_part(Sx))                       # frustration of the alliances
    nm = sort(collect(keys(Sx))); la = [alliance_part(Sx)[n] for n in nm]  # airlines and alliance labels
    Fn = mean(frustration(Sx, Dict(zip(nm, shuffle(rng, la)))) for _ in 1:300)  # shuffled labels
    push!(sens_tab, (sign_rule=lab, airlines=length(Sx), ties=length(el),          # size
                     pct_positive=100mean(sx .> 0), triangles=sum(t),             # composition
                     pct_weakly_balanced=100(1 - t[2] / sum(t)),                  # observed balance
                     same_signs_shuffled=100mean(1 .- nt[:, 2] ./ sum(nt; dims=2)),  # chance balance
                     pct_ties_frustrated_by_alliances=100Fa / length(el),         # alliances
                     same_labels_shuffled=100Fn / length(el)))                    # chance
end
display(rnd(sens_tab, 1))                                         # show the table

# Figure C2: how the balance result depends on the sign rule.
short = ["majority (baseline)", "majority, stricter", "any codeshare = +"]  # short rule names
p1 = bar((1:3) .- 0.2, sens_tab.pct_weakly_balanced; bar_width=0.4, color="#1f77b4", label="observed")        # observed
bar!(p1, (1:3) .+ 0.2, sens_tab.same_signs_shuffled; bar_width=0.4, color="#bbbbbb", label="signs shuffled")  # chance
plot!(p1; xticks=(1:3, short), ylims=(60, 100), ylabel="% of triangles weakly balanced",  # panel with its labels, limits and title
      title="Weak balance beats chance under majority rules")     # axis labels, limits and title
p2 = bar((1:3) .- 0.2, sens_tab.pct_ties_frustrated_by_alliances; bar_width=0.4, color="#d62728", label="actual alliances")
bar!(p2, (1:3) .+ 0.2, sens_tab.same_labels_shuffled; bar_width=0.4, color="#bbbbbb", label="labels shuffled")
plot!(p2; xticks=(1:3, short), ylabel="% of ties frustrated", title="Alliances barely beat shuffled labels", legend=:topleft)  # panel with its labels, limits and title
show_fig(plot(p1, p2; layout=(1, 2), size=(1200, 380), margin=4Plots.mm), "C2_sign_rules")  # save and display


# --- D. Production networks: how a disruption propagates -----------------------------------------------------

# --- D1. Leontief multipliers --------------------------------------------------------------------------------
# --- D. Production-network view: how a disruption propagates through supply shares --------------------------
const DELTA = 0.5                                                 # share of an airport's traffic that is connecting
mult, A_coef = leontief_multiplier(Wfull, DELTA)                  # Leontief multiplier and coefficient matrix
infl = (1 - DELTA) / N .* mult                                    # influence vector (sums to 1), Acemoglu et al. 2012
lam_max = maximum(abs.(eigvals(Wfull)))                           # Katz needs α < 1/λ_max to converge
katz = (I - 0.9 / lam_max * Wfull) \ ones(N); katz ./= norm(katz) # Katz centrality (credit flows back along links)

"""Weighted PageRank by power iteration (damping 0.85; dangling airports spread their weight evenly)."""
function pagerank_w(W; α=0.85, tol=1e-6, maxit=100)               # define pagerank_w() — purpose in the docstring above
    n = size(W, 1); out = vec(sum(W; dims=2)); x = fill(1 / n, n) # out-strengths, start from uniform
    P = W ./ ifelse.(out .> 0, out, 1)                            # row-stochastic transition matrix
    for _ in 1:maxit                                              # power iteration
        xl = x; dang = sum(xl[out .== 0])                         # previous vector, weight on dangling airports
        x = α .* (P' * xl) .+ (α * dang + 1 - α) / n              # one step of the random surfer
        sum(abs.(x .- xl)) < n * tol && break                     # converged
    end
    x                                                             # PageRank scores
end
pr = pagerank_w(Wfull)                                            # PageRank
sole = vec(sum(A_coef .>= 0.999; dims=2))                         # airports for which i supplies ALL inbound service
pn = DataFrame(iata=NODES, city=CITY, multiplier_m=mult, influence_v=infl, degree=deg, deg_rank=cent.deg_rank,  # (table columns continued)
               sole_supplier_to=sole, trips_lost_if_closed=q1.lost)  # one row per airport
pn.mult_rank = rank_desc(pn.multiplier_m)                         # 1 = largest multiplier
dmg = q1.lost .+ q1.detoured                                      # total closure damage
comp_tab = DataFrame(measure=["Leontief multiplier", "degree", "betweenness", "eigenvector", "PageRank", "Katz"])  # six measures
vals_ = [mult, deg, btw, eig, pr, katz]                           # their values
comp_tab.rho_with_trips_lost = [spearman(x, q1.lost)[1] for x in vals_]  # rank correlation of each measure with closure damage
comp_tab.rho_with_trips_detoured = [spearman(x, q1.detoured)[1] for x in vals_]  # rank correlation of each measure with closure damage
comp_tab.rho_with_lost_plus_detoured = [spearman(x, dmg)[1] for x in vals_]  # rank correlation of each measure with closure damage
@printf("Influence concentration: √n·|v| = %.2f (1 = every airport equally influential)\n", sqrt(N) * norm(infl))  # print a summary line
display(rnd(comp_tab, 3))                                         # show the table

# Figure D0: which measure ranks closures closest to their real damage.
cpt = sort(comp_tab, :rho_with_lost_plus_detoured)                 # sort measures by performance
p = plot(; legend=false, yticks=(1:6, cpt.measure))              # one row per measure
hbar!(p, 1:6, cpt.rho_with_lost_plus_detoured;                    # draw the bars
      color=[m == "Leontief multiplier" ? "#9467bd" : m == "betweenness" ? "#1f77b4" : "#bbbbbb" for m in cpt.measure])
for (y, x) in enumerate(cpt.rho_with_lost_plus_detoured); annotate!(p, x, y, text(@sprintf(" %.2f", x), 7, :left)); end  # label each point or bar
plot!(p; xlims=(0, 0.85), xlabel="Spearman ρ with trips lost + detoured (605 closures)", size=(800, 360),  # panel with its labels, limits and title
      title="The Leontief multiplier beats degree; betweenness is still best")  # axis labels, limits and title
show_fig(p, "D0_multiplier_vs_others")                            # save and display

display(rnd(first(sort(pn, :multiplier_m; rev=true), 15), 3))     # the 15 largest multipliers

# Figure D0b: the 15 largest multipliers and how many airports depend on each one alone.
p15 = reverse(first(sort(pn, :multiplier_m; rev=true), 15))       # largest at the top
cg = cgrad(:viridis)                                              # colour scale
p = plot(; legend=false, yticks=(1:15, p15.iata))                # one row per airport
hbar!(p, 1:15, p15.multiplier_m; color=[cg[x / maximum(p15.sole_supplier_to)] for x in p15.sole_supplier_to])  # colour = sole-supplier count
for (y, r) in enumerate(eachrow(p15))                             # write degree rank and sole-supplier count
    annotate!(p, r.multiplier_m, y, text("  degree rank #$(r.deg_rank), sole supplier to $(r.sole_supplier_to)", 7, :left))
end
plot!(p; xlabel="Leontief multiplier m (δ = $DELTA)", xlims=(0, maximum(p15.multiplier_m) * 1.6), size=(900, 460),  # panel with its labels, limits and title
      title="Largest multipliers (colour = airports that depend on it alone)")  # axis labels, limits and title
show_fig(p, "D0b_top_multipliers")                                # save and display

# Is influence more concentrated than in networks with the same degrees? (directed degree-preserving rewiring)
conc(m_, d=DELTA) = sqrt(N) * norm((1 - d) / N .* m_)             # concentration √n·|v| of a multiplier vector
conc_obs = conc(mult)                                             # concentration of the real network
rng = MersenneTwister(SEED)                                       # seeded random generator
ew = [(i, j, Wfull[i, j]) for i in 1:N for j in 1:N if Wfull[i, j] > 0]  # weighted links as index triples
conc_null = map(1:100) do _                                       # 100 shuffles keeping in/out strengths
    dst_ = shuffle(rng, [e[2] for e in ew]); Wn = zeros(N, N)     # destinations are shuffled
    for (k, (i, _, w)) in enumerate(ew); Wn[i, dst_[k]] += w; end # origins and weights stay
    Wn[diagind(Wn)] .= 0                                          # no self-links
    conc(leontief_multiplier(Wn, DELTA)[1])                       # concentration of the shuffled network
end
conc_er = map(1:100) do _                                         # uniform random directed links, same number, weight 1
    Wr = zeros(N, N); k_ = 0                                      # empty weight matrix, links placed so far
    while k_ < length(ew)                                         # until there are as many links as in DG
        a, b = rand(rng, 1:N, 2)                                  # random origin and destination
        (a != b && Wr[a, b] == 0) && (Wr[a, b] = 1; k_ += 1)      # no self-links or duplicates
    end
    conc(leontief_multiplier(Wr, DELTA)[1])                       # its concentration
end
p1 = scatter(deg, mult; ms=2.5, msw=0, alpha=0.6, zcolor=log1p.(sole), c=:viridis, xscale=:log10, legend=false, colorbar=false,  # axis labels, limits and title
             xlabel="degree", ylabel="Leontief multiplier m (δ = $DELTA)", title="Multiplier vs degree (colour = sole-supplier count)")  # axis labels, limits and title
for i in topk(mult, 8); annotate!(p1, deg[i] * 1.06, mult[i], text(NODES[i], 7, :left)); end  # label the eight largest
p2 = histogram(conc_er; bins=25, color="#9ecae1", alpha=0.9, label="random links, same number (100)",  # uniform null
               xlabel="√n × (length of the influence vector)", ylabel="count", title="Concentration comes from hub sizes, not wiring")  # axis labels, limits and title
histogram!(p2, conc_null; bins=25, color=:grey, alpha=0.7, label="same in/out strengths, links shuffled (100)")  # strength null
vline!(p2, [conc_obs]; color="#d62728", lw=2, label=@sprintf("US network: %.2f", conc_obs))  # real value
show_fig(plot(p1, p2; layout=(1, 2), size=(1100, 400), margin=4Plots.mm), "D1_production")  # save and display
@printf("Concentration √n·|v|: US %.2f | random links %.2f (max %.2f) | same strengths, shuffled %.2f (%.2f–%.2f)\n",  # print a summary line
        conc_obs, mean(conc_er), maximum(conc_er), mean(conc_null), minimum(conc_null), maximum(conc_null))  # (values continued from the line above)


# --- D2. Sensitivity to δ and a regional shock ---------------------------------------------------------------
# Sensitivity to δ (the share of traffic assumed to be connecting).
dvals = [0.25, 0.5, 0.75, 0.9]                                    # values of δ tested
ms = Dict(d => leontief_multiplier(Wfull, d)[1] for d in dvals)   # multiplier per δ
sens_d = DataFrame(delta=dvals,                                   # one row per δ
                   rho_with_delta_05_ranking=[spearman(ms[d], ms[0.5])[1] for d in dvals],  # ranking stability
                   rho_with_trips_lost=[spearman(ms[d], q1.lost)[1] for d in dvals],        # predictive power
                   top_5=[join(NODES[topk(ms[d], 5)], ", ") for d in dvals],                # top five airports
                   concentration=[conc(ms[d], d) for d in dvals]) # √n·|v|
display(rnd(sens_d, 3))                                           # show the table

# Figure D2: what changes (and what does not) when δ changes.
p1 = plot(dvals, sens_d.rho_with_delta_05_ranking; marker=:circle, color="#1f77b4", label="ρ with the δ = 0.5 ranking",
          ylims=(0, 1.05), xlabel="δ (share of traffic that is connecting)", ylabel="Spearman ρ", title="The ranking barely moves with δ")  # axis labels, limits and title
plot!(p1, dvals, sens_d.rho_with_trips_lost; marker=:square, color="#d62728", label="ρ with trips lost")  # prediction
p2 = plot(dvals, sens_d.concentration; marker=:circle, color="#9467bd", legend=false, xlabel="δ",
          ylabel="√n × (length of the influence vector)", title="Concentration grows as more of a shock is passed on")  # axis labels, limits and title
hline!(p2, [1]; color=:grey, ls=:dot)                             # 1 = no concentration
show_fig(plot(p1, p2; layout=(1, 2), size=(1100, 360), margin=4Plots.mm), "D2_delta")  # save and display

# A regional shock: close every airport within 250 km of New York (JFK) and propagate it through the multiplier.
jfk = IDX["JFK"]                                                  # centre of the shock
region_ny = [i for i in 1:N if haversine(LAT[jfk], LON[jfk], LAT[i], LON[i]) < 250]  # airports closed
s_vec = zeros(N); s_vec[region_ny] .= 1                           # direct shock: 100% loss at the closed airports
x = (I - DELTA * A_coef') \ s_vec                                 # x = (I − δAᵀ)^{-1} s : losses at every airport
rest = setdiff(1:N, region_ny); loss = x[rest]                    # propagated losses outside the closed area
by_zone = DataFrame(zone=ZONES,                                   # (table columns continued)
                    mean_propagated_loss=[mean(loss[ZONE[rest] .== z]) for z in ZONES],  # (table columns continued)
                    max=[maximum(loss[ZONE[rest] .== z]) for z in ZONES],  # (continuation of the line above)
                    airports_losing_over_10pct=[sum(loss[ZONE[rest] .== z] .> 0.1) for z in ZONES])  # (continuation of the line above)
top6 = rest[topk(loss, 6)]                                        # hardest-hit airports
@printf("NY-area shock: %d airports closed (%s); %d other airports lose more than 10%% of their service; largest: %s\n",  # print a summary line
        length(region_ny), join(NODES[region_ny], ", "), sum(loss .> 0.1),  # (values continued from the line above)
        join(["$(NODES[i]) $(round(Int, 100x[i]))%" for i in top6], ", "))  # headline numbers
display(rnd(by_zone, 3))                                          # show the table

# Figure D3: map of the propagated loss after the New York-area shock (Lower 48).
lw48 = [i for i in rest if -130 < LON[i] < -60 && 24 < LAT[i] < 50]  # Lower 48 airports outside the closed area
p = scatter(LON[lw48], LAT[lw48]; zcolor=x[lw48], c=:Reds, clims=(0, 0.5), ms=2 .+ 12 .* x[lw48], msc=:grey, msw=0.2,  # draw the data
            label="", colorbar_title="share of inbound service lost", size=(1100, 500), xlabel="longitude", ylabel="latitude",  # axis labels, limits and title
            title="A New York-area shock spreads to small Eastern airports, not nationwide", legend=:bottomleft)  # axis labels, limits and title
scatter!(p, LON[region_ny], LAT[region_ny]; marker=:x, color=:black, ms=4,  # draw the data
         label="closed ($(length(region_ny)) airports within 250 km of JFK)")  # the closed airports
for i in top6; annotate!(p, LON[i] + 0.4, LAT[i] + 0.4, text("$(NODES[i]) $(round(Int, 100x[i]))%", 7, :left)); end  # label each point or bar
show_fig(p, "D3_ny_shock")                                        # save and display


# --- E. Robustness checks (V5–V7) ----------------------------------------------------------------------------
# V4/V5 robustness checks: seeds, and the data gap (airports missing from airports.dat).
keep_main = [i for i in 1:N if NODES[i] in main_codes]            # airports that are in the main file
G_main, vmap_m = induced_subgraph(G, keep_main)                   # network built only from airports.dat (no fallback)
iso = findall(degree(G_main) .== 0)                               # airports left with no route ...
G_main, _ = induced_subgraph(G_main, setdiff(vertices(G_main), iso))  # ... are not part of that network
Am = [collect(neighbors(G_main, i)) for i in vertices(G_main)]    # its adjacency list
d0m = apsp(Am, trues(nv(G_main)))                                 # its distances
eff_m = [closure_impact([i]; adjl=Am, d0=d0m) for i in vertices(G_main)]  # single closures on the smaller network
eff_main = countmap([e.lost > 0 ? "loss of access" : e.detoured > 0 ? "detours only" : "no change" for e in eff_m])  # classes
eff_q1 = countmap(q1.effect)                                      # classes in the main analysis
rho_db_m = spearman(degree(G_main), betweenness_centrality(G_main))[1]  # Level 1 without the fallback
rb = DataFrame(check=["random removal: LCC after 30 (5th–95th pct across 50 seeds)", "Louvain modularity across 20 seeds",  # (table columns continued)
                      "network without the fallback airports", "single closures without fallback: loss / detour / none",  # (table columns continued)
                      "single closures with fallback (main analysis)", "degree–betweenness Spearman without fallback"],  # (table columns continued)
               result=[@sprintf("%.3f–%.3f", quantile(RL[31, :], 0.05), quantile(RL[31, :], 0.95)),  # (continuation of the line above)
                       @sprintf("%.3f–%.3f", minimum(qs), maximum(qs)),  # (values continued from the line above)
                       "$(nv(G_main)) airports, $(ne(G_main)) routes",  # (values continued from the line above)
                       join([get(eff_main, k, 0) for k in ["loss of access", "detours only", "no change"]], " / "),  # (values continued from the line above)
                       join([get(eff_q1, k, 0) for k in ["loss of access", "detours only", "no change"]], " / "),  # (values continued from the line above)
                       @sprintf("%.3f (main: %.3f)", rho_db_m, rho[1, 2])])  # (values continued from the line above)
display(rb)                                                       # show the table

# Figure E1: single-closure outcomes with and without the fallback airports.
kinds = ["loss of access", "detours only", "no change"]           # the three outcome classes
with_fb = [get(eff_q1, k, 0) for k in kinds]                      # counts in the main analysis
without_fb = [get(eff_main, k, 0) for k in kinds]                 # counts without the fallback airports
p = bar((1:3) .- 0.2, without_fb; bar_width=0.4, color="#bbbbbb", label="airports.dat only ($(nv(G_main)) airports)")  # without
bar!(p, (1:3) .+ 0.2, with_fb; bar_width=0.4, color="#1f77b4", label="with fallback airports ($N airports)")         # with
for x in 1:3                                                      # write the counts
    annotate!(p, x - 0.2, without_fb[x], text(string(without_fb[x]), 7, :bottom))  # write the value as text on the chart
    annotate!(p, x + 0.2, with_fb[x], text(string(with_fb[x]), 7, :bottom))  # write the value as text on the chart
end
plot!(p; xticks=(1:3, kinds), ylabel="single closures", ylims=(0, 520), size=(750, 340), legend=:topleft,  # panel with its labels, limits and title
      title="The fallback airports change the Q1 counts")         # axis labels, limits and title
show_fig(p, "E1_fallback")                                        # save and display


# --- V6–V7. Independent checks for Q2 and Q3 -----------------------------------------------------------------
# V6–V7. Independent checks for the two headline claims that had none: Q2 (regional damage) and Q3 (backup pairs).

# V6. Does the Q2 list survive a different community partition? Recompute it for each of the 20 Louvain runs.
"""Closures that lose < 5% of trips nationally but ≥ 5× (and ≥ 2%) that share in one community of ≥ 10 airports."""
function q2_hidden(cm)                                            # define q2_hidden() — purpose in the docstring above
    regions = [c for c in unique(cm) if count(==(c), cm) >= 10]   # communities with at least 10 airports
    out = Dict{String,Float64}()                                  # airport → share lost in its worst-hit region
    for v in 1:N                                                  # every single closure
        r = q1r[v]                                                # its per-origin counts from Q1
        nat = 100 * q1.lost[v] / q1.trips[v]                      # national share of trips lost
        (nat == 0 || nat >= 5) && continue                        # strands no one, or is not minor nationally
        worst = 0.0                                               # largest regional share lost so far
        for c in regions                                          # every region
            m_ = (cm .== c) .& ((1:N) .!= v)                      # its origins, minus the closed airport
            tot = sum(r.valid_n[m_])                              # trips starting there
            tot > 0 && (worst = max(worst, 100 * sum(r.lost_n[m_]) / tot))  # share of the region's trips lost
        end
        (worst >= 2 && worst >= 5nat) && (out[NODES[v]] = worst)  # the same rule as Table B5
    end
    out                                                           # hidden closures and their regional share
end

@assert Set(keys(q2_hidden(comm))) == Set(hidden.iata)            # the function reproduces Table B5 exactly
runs_q2 = [q2_hidden(p_) for p_ in lv_runs]                       # the Q2 list under each of the 20 partitions
freq = countmap([v for r in runs_q2 for v in keys(r)])            # how many partitions list each airport
v6 = DataFrame(closure=collect(keys(freq)), partitions_listing_it=collect(values(freq)))  # one row per listed closure
v6.regional_pct_lost_min = [minimum(r[v] for r in runs_q2 if haskey(r, v)) for v in v6.closure]  # smallest regional share
v6.regional_pct_lost_max = [maximum(r[v] for r in runs_q2 if haskey(r, v)) for v in v6.closure]  # largest regional share
v6.in_table_B5 = [v in hidden.iata for v in v6.closure]           # listed by the best partition?
sort!(v6, [order(:partitions_listing_it; rev=true), order(:regional_pct_lost_max; rev=true)])  # most stable first
@printf("V6: list size across 20 partitions: %d–%d (best partition: %d); Kodiak listed in %d of 20\n",  # print a summary line
        minimum(length.(runs_q2)), maximum(length.(runs_q2)), nrow(hidden), count(r -> haskey(r, "ADQ"), runs_q2))  # (values continued from the line above)

# V7. Q3 by brute force: close every pair of airports that are safe on their own and test connectivity directly.
"""Number of connected components among the open airports (breadth-first search on an adjacency list)."""
function n_components(adjl, open)                                 # define n_components() — purpose in the docstring above
    seen = .!open; k = 0                                          # closed airports count as already visited
    for s in eachindex(adjl)                                      # start a search from every unvisited airport
        seen[s] && continue                                       # already in a component
        k += 1; seen[s] = true; queue = [s]                       # a new component
        while !isempty(queue)                                     # breadth-first search
            x = pop!(queue)                                       # next airport
            for y in adjl[x]                                      # its open, unvisited neighbours
                seen[y] || (seen[y] = true; push!(queue, y))      # join the component
            end
        end
    end
    k                                                             # number of components
end

"""All pairs {u, v} where neither closure alone disconnects anyone but closing both does (direct search)."""
function backup_pairs_brute(adjl)                                 # define backup_pairs_brute() — purpose in the docstring above
    n = length(adjl); allopen = trues(n)                          # number of airports; nothing closed
    k0 = n_components(adjl, allopen)                              # components of the full network
    safe = Int[]                                                  # airports whose closure alone strands no one
    for i in 1:n                                                  # close each airport alone
        o = copy(allopen); o[i] = false                           # every other airport open
        n_components(adjl, o) <= k0 - isempty(adjl[i]) && push!(safe, i)  # no split (an isolated airport just disappears)
    end
    pairs = Set{Tuple{Int,Int}}()                                 # pairs that strand someone together
    for (a, i) in enumerate(safe), j in safe[a+1:end]             # every pair of safe airports, each once
        o = copy(allopen); o[i] = false; o[j] = false             # close both
        gone = (adjl[i] == [j] && adjl[j] == [i]) ? 1 : 0         # a two-airport component disappears entirely
        n_components(adjl, o) > k0 - gone && push!(pairs, (i, j)) # some remaining component split → a backup pair
    end
    pairs                                                         # set of pairs (i < j)
end

toy_adj(g) = [collect(neighbors(g, i)) for i in vertices(g)]      # adjacency list of a small test graph
@assert length(backup_pairs_brute(toy_adj(cycle_graph(6)))) == 9  # toy: in a 6-cycle every non-adjacent pair (9) is a cut
@assert isempty(backup_pairs_brute(toy_adj(complete_graph(5))))   # toy: a complete graph has no 2-airport cuts
t0 = time()                                                       # time the full search
brute = backup_pairs_brute(ADJL)                                  # direct search on the real network
q3_pairs = Set((min(u, v), max(u, v)) for (u, v) in zip(q3.u, q3.v))  # pairs found in Table B6
@printf("V7: brute force finds %d backup pairs in %.0fs; Table B6 has %d; identical: %s\n",  # print a summary line
        length(brute), time() - t0, length(q3_pairs), brute == q3_pairs)  # (values continued from the line above)
display(rnd(v6, 1))                                               # show the V6 table (rounded)


# --- Failed checks and what we learned -----------------------------------------------------------------------

# =============================================================================================================
# 5. Discussion
# =============================================================================================================

# --- What the results mean -----------------------------------------------------------------------------------

# --- What the results do not show ----------------------------------------------------------------------------

# --- How this connects to the course -------------------------------------------------------------------------

# --- What we would do next -----------------------------------------------------------------------------------

# =============================================================================================================
# 6. Conclusion
# =============================================================================================================
