  // ---------- area closures: close every airport in a storm or quake zone at once ----------
  // Each preset is one or more circles [lat, lon, miles]; only Lower 48 airports inside a circle close.
  const AREAS = [
    { id: "fl", kind: "Hurricane", name: "Florida peninsula", c: [[27.3, -81.4, 230]], note: "Like Hurricane Irma in September 2017, when Florida’s main airports closed." },
    { id: "hou", kind: "Hurricane", name: "Houston", c: [[29.76, -95.37, 110]], note: "Like Hurricane Harvey in August 2017, when flooding closed Bush (IAH) and Hobby." },
    { id: "gulf", kind: "Hurricane", name: "New Orleans and the Gulf Coast", c: [[30.2, -89.6, 120]], note: "A storm landing between Baton Rouge and Mobile." },
    { id: "ne", kind: "Blizzard", name: "New York to Boston", c: [[42.36, -71.0, 90], [40.7, -73.9, 80], [41.4, -72.6, 60]], note: "Like the January 2015 blizzard, which grounded thousands of flights in the Northeast." },
    { id: "ma", kind: "Winter storm", name: "Washington to Philadelphia", c: [[38.9, -77.03, 80], [39.95, -75.17, 50]], note: "Heavy snow from Washington, DC to Philadelphia." },
    { id: "chi", kind: "Blizzard", name: "Chicago and Milwaukee", c: [[41.88, -87.63, 110]], note: "Heavy snow around the south end of Lake Michigan." },
    { id: "den", kind: "Blizzard", name: "Denver", c: [[39.74, -104.99, 100]], note: "Heavy snow along the Front Range." },
    { id: "atl", kind: "Ice storm", name: "Atlanta", c: [[33.75, -84.39, 110]], note: "Freezing rain across north and central Georgia." },
    { id: "la", kind: "Earthquake", name: "Los Angeles", c: [[34.05, -118.25, 75]], note: "A strong quake that shuts the Los Angeles basin airports." },
    { id: "pnw", kind: "Earthquake", name: "Seattle and Portland", c: [[46.5, -122.6, 150]], note: "A large Pacific Northwest quake (a planning scenario, not a past event)." }
  ];
  const inCircles = cs => AP.filter(a => a.region === "Lower 48" && cs.some(([la, lo, r]) => gcMiles(a, { lat: la, lon: lo }) <= r)).map(a => a.i);
  AREAS.forEach(z => (z.ids = inCircles(z.c)));
  const AREA = { r: 100, center: null };
  function areaBlock() {
    const open = S.closed.length ? "" : " open";
    return `<details class="area"${open}><summary>Close a whole area</summary>
      <p class="hint" style="margin:6px 0 8px">Storms and earthquakes close every airport in a region at once. Pick one:</p>
      <div class="areas">${AREAS.map(z => `<button class="areaBtn" data-a="${z.id}" title="${esc(z.note)}"><span class="ak">${z.kind}</span>
        <b>${esc(z.name)}</b><small>${z.ids.length} airports</small></button>`).join("")}</div>
      <p class="hint" id="areaNote" style="margin:8px 0 0" aria-live="polite">Hover or focus a scenario to see what it is based on.</p>
      <p style="margin:12px 0 6px"><b>Or draw your own:</b> close every airport within <b id="areaR">${AREA.r} miles</b> of</p>
      <input type="range" id="areaRange" min="25" max="300" step="25" value="${AREA.r}" aria-label="Radius in miles" style="width:100%;accent-color:var(--accent)">
      <div class="search" style="margin-top:6px"><input id="areaInput" list="airportList" placeholder="an airport, e.g. MCO" autocomplete="off" value="${AREA.center === null ? "" : AP[AREA.center].iata + " · " + esc(AP[AREA.center].city)}">
        <button class="btn danger" id="areaBtn">Close area</button></div>
      <p class="hint" id="areaPrev" style="margin:6px 0 0"></p></details>`;
  }
  function closeArea(ids) { const add = ids.filter(i => !S.closed.includes(i)); if (!add.length) return; S.closed = S.closed.concat(add); closuresChanged(); }
  function wireArea(el) {
    const note = el.querySelector("#areaNote"); if (!note) return;
    el.querySelectorAll(".areaBtn").forEach(b => { const z = AREAS.find(x => x.id === b.dataset.a);
      const show = () => (note.textContent = `${z.kind} · ${z.name}: ${z.note} Closes ${z.ids.map(i => AP[i].iata).join(", ")}.`);
      b.onmouseenter = show; b.onfocus = show; b.onclick = () => closeArea(z.ids); });
    const rng = el.querySelector("#areaRange"), inp = el.querySelector("#areaInput"), prev = el.querySelector("#areaPrev");
    const ids = () => (AREA.center === null ? [] : AP.filter(a => (a.region === AP[AREA.center].region) && gcMiles(a, AP[AREA.center]) <= AREA.r).map(a => a.i));
    const preview = () => { el.querySelector("#areaR").textContent = AREA.r + " miles";
      const L = ids(); prev.textContent = AREA.center === null ? "Type an airport to see which airports this closes." : `Closes ${L.length} airport${L.length === 1 ? "" : "s"}: ${L.map(i => AP[i].iata).join(", ")}.`; };
    rng.oninput = () => { AREA.r = +rng.value; preview(); };
    inp.addEventListener("change", () => { const i = parseAirport(inp.value); AREA.center = i; preview(); });
    const go = () => { const i = parseAirport(inp.value); if (i === null) { inp.select(); return; } AREA.center = i; closeArea(ids()); };
    el.querySelector("#areaBtn").onclick = go; inp.addEventListener("keydown", e => { if (e.key === "Enter") go(); });
    preview();
  }
