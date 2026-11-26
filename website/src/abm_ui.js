  const AB = Object.assign({}, ABM_DEFAULT, { plans: Object.assign({}, ABM_DEFAULT.plans) });
  let abmRes = null, abmKey = "", abmCmp = null;
  const RPC = { together: "#5D6B85", degree: "#7C3AED", betweenness: "#FF9500", stranded: "#16A765", random: "#1E6BFF" };
  const ABC = { rebook: "#16A765", near: "#1E6BFF", drive: "#FF9500", late: "#7C3AED", quit: "#FF3B30", waiting: "#F5B700" };
  const ABL = { rebook: "Rebooked another route", near: "Flew from a nearby airport", drive: "Drove instead",
                late: "Flew after waiting", quit: "Gave up the trip", waiting: "Still waiting" };
  const ABS = { rebook: "Rebooked", near: "Nearby airport", drive: "Drove", late: "Flew after waiting", quit: "Gave up", waiting: "Still waiting (line)" };
  function abmKeyNow() { return S.closed.slice().sort((a, b) => a - b).join(",") + "|" + JSON.stringify(AB); }
  function tog(id, on) { return `<label class="tog"><input type="checkbox" data-plan="${id}" ${on ? "checked" : ""}><span></span></label>`; }
  const SETS = {
    days: [1, 7, 1, v => `Airports closed for <b>${v} day${v > 1 ? "s" : ""}</b>`],
    patience: [1, 7, 1, v => `Travelers give up after waiting <b>${v} day${v > 1 ? "s" : ""}</b>`],
    driveMax: [100, 800, 50, v => `Longest drive instead of a flight: <b>${v} mi</b>`],
    driveShare: [0, 100, 10, v => `Travelers willing to drive: <b>${v}%</b>`],
    nearMax: [50, 300, 25, v => `Nearby airport within <b>${v} mi</b> by road`],
    extra: [0, 50, 10, v => `Extra seats airlines add after reopening: <b>${v}%</b>`] };
  function rng(id) { const [min, max, step, lab] = SETS[id];
    return `<label class="abmset"><span id="${id}Lab">${lab(AB[id])}</span>
      <input type="range" data-set="${id}" min="${min}" max="${max}" step="${step}" value="${AB[id]}"></label>`; }
  const tv = (id, txt) => `<span class="t-${id}">${txt}</span>`;
  const dayWord = v => `${v} day${v > 1 ? "s" : ""}`;
  function renderAbmPanel() {
    const el = document.getElementById("abmPanel");
    if (!S.closed.length) {
      el.innerHTML = `<h2>How travelers react</h2>
        <p class="sub">An agent-based model: traveler groups follow a contingency plan, day by day, while airports are closed and after they reopen.</p>
        <p class="hint" style="font-size:14px">Close one or more airports in the <b>Disruption simulator</b> above, then come back here to run it.</p>`;
      return;
    }
    const P = AB.plans, stale = abmRes && abmKey !== abmKeyNow();
    el.innerHTML = `<h2>How travelers react</h2>
      <p class="sub">An agent-based model of the airports closed above. Each group of travelers on the same trip follows a contingency
        plan, day by day, and competes for the empty seats on each route. Trips that avoid the closed airports keep their own seats.</p>
      <div class="abmsettings">${Object.keys(SETS).map(rng).join("")}
      </div>
      <div class="plans">
        <div class="plan"><h3>If my connecting airport closes</h3><ol>
          <li>${tog("rebook", P.rebook)} Rebook another route that has free seats</li>
          <li>${tog("drive", P.drive)} Drive instead, if the trip is under ${tv("driveMax", AB.driveMax)} miles</li>
          <li>${tog("wait", P.wait)} Wait and try again the next day</li>
          <li>Give up after ${tv("patience", dayWord(AB.patience))} of waiting</li></ol></div>
        <div class="plan"><h3>If my own airport closes</h3><ol>
          <li>${tog("drive", P.drive)} Drive the whole way, if the trip is under ${tv("driveMax", AB.driveMax)} miles</li>
          <li>${tog("near", P.near)} Drive to an open airport within ${tv("nearMax", AB.nearMax)} miles and fly from there</li>
          <li>${tog("wait", P.wait)} Wait for the airport to reopen</li>
          <li>Give up after ${tv("patience", dayWord(AB.patience))} of waiting</li></ol></div>
        <div class="plan"><h3>When the airports reopen</h3><ol>
          <li>${S.closed.length > 1 && AB.reopen !== "together" ? `One airport reopens per day: <b>${REOPEN[AB.reopen].toLowerCase()}</b>` : "All closed airports reopen together"}</li>
          <li>Airlines add ${tv("extra", AB.extra)}% more seats on the reopened routes</li>
          <li>Travelers who waited longest are rebooked first</li>
          <li>New trips fly as normal</li></ol></div>
      </div>
      ${S.closed.length > 1 ? `<div class="group"><div class="label">Reopening order</div>
        <div class="seg" id="reopenSeg">${Object.entries(REOPEN).map(([k, v]) => `<button data-v="${k}" aria-pressed="${AB.reopen === k}">${v}</button>`).join("")}</div>
        <p class="hint">Except “All at once”, one airport reopens per day, starting the day after the closure ends.</p></div>` : ""}
      <div style="display:flex;gap:10px;align-items:center;flex-wrap:wrap;margin:4px 0 12px">
        <button class="btn primary" id="abmRun">${abmRes ? "Run again" : "Run the simulation"}</button>
        <span class="hint" id="abmStatus" style="margin:0">${stale ? "Settings changed: run again to update." : ""}</span></div>
      <div id="abmOut"></div>
      <p class="hint">Model assumptions: trips are real April–June 2014 trips (BTS DB1B); empty seats per route are June 2014 seats minus
        passengers (BTS T-100); itineraries have up to two connections; driving distance is 1.2 × straight-line distance, Lower 48 only;
        drivers decide on the first day. A rough illustration of reactions, not a forecast.</p>`;
    el.querySelectorAll("input[data-set]").forEach(inp => inp.oninput = () => {
      const id = inp.dataset.set, v = +inp.value; AB[id] = v;
      el.querySelector(`#${id}Lab`).innerHTML = SETS[id][3](v);
      el.querySelectorAll(`.t-${id}`).forEach(sp => (sp.textContent = id === "patience" ? dayWord(v) : v));
      markStale();
    });
    el.querySelectorAll("input[data-plan]").forEach(inp => inp.onchange = () => {
      AB.plans[inp.dataset.plan] = inp.checked;
      el.querySelectorAll(`input[data-plan="${inp.dataset.plan}"]`).forEach(o => (o.checked = inp.checked));
      markStale();
    });
    el.querySelectorAll("#reopenSeg button").forEach(b => b.onclick = () => { AB.reopen = b.dataset.v; renderAbmPanel(); markStale(); });
    el.querySelector("#abmRun").onclick = runAbm;
    if (abmRes) renderAbmOut();
  }
  function markStale() {
    const st = document.getElementById("abmStatus");
    if (st) st.textContent = abmRes && abmKey !== abmKeyNow() ? "Settings changed: run again to update." : "";
  }
  function runAbm() {
    const st = document.getElementById("abmStatus"), b = document.getElementById("abmRun");
    st.textContent = "Running…"; b.disabled = true;
    setTimeout(() => {
      abmRes = abmRun(S.closed, AB); abmRes.opt = JSON.parse(JSON.stringify(AB)); abmKey = abmKeyNow(); abmCmp = null;
      renderAbmPanel();
    }, 30);
  }
  function renderAbmOut() {
    const r = abmRes, T = r.tot, el = document.getElementById("abmOut"), A = T.affected || 1;
    const pc = x => (100 * x / A).toFixed(0) + "%";
    const avgWait = T.late ? T.lateDays / T.late : 0;
    el.innerHTML = `<p class="summary">Over ${dayWord(r.opt.days)} of closure, <b>${paxFmt(T.affected)}</b> trips are affected.
        <b>${pc(T.rebook + T.near + T.drive)}</b> adapt right away (rebook, use a nearby airport or drive), <b>${pc(T.late)}</b> fly after waiting
        and <b>${pc(T.quit)}</b> give up. The backlog peaks at <b>${paxFmt(r.peak.waiting)}</b> travelers on day ${r.peak.day}
        ${r.clearDay ? `and is gone by day ${r.clearDay}` : "and is not cleared in the time shown"}.</p>
      <div class="metrics">
        ${metric("Rebooked", paxFmt(T.rebook), pc(T.rebook) + " · another route")}
        ${metric("Nearby airport", paxFmt(T.near), pc(T.near) + " · drove to fly")}
        ${metric("Drove", paxFmt(T.drive), pc(T.drive) + " · skipped the flight")}
        ${metric("Flew late", paxFmt(T.late), pc(T.late) + (T.late ? " · waited " + avgWait.toFixed(1) + " days on average" : ""))}
        ${metric("Gave up", paxFmt(T.quit), pc(T.quit) + " · trip canceled")}</div>
      <svg class="chart" id="abmChart" viewBox="0 0 760 330" role="img" aria-label="Traveler reactions by day"></svg>
      ${animHtml()}
      ${waitTables(r)}`;
    el.insertAdjacentHTML("beforeend", backupHtml(r) + reopenHtml(r));
    el.querySelectorAll("tr[data-i]").forEach(tr => tr.onclick = () => select(+tr.dataset.i));
    el.querySelectorAll("button[data-close]").forEach(b => b.onclick = () => addClosure(+b.dataset.close));
    const cb = el.querySelector("#abmCompare"); if (cb) cb.onclick = runCompare;
    drawAbmChart(); drawAbmAnim(); if (abmCmp) drawCmpChart();
  }
  // who is still waiting on the peak day: per closed airport (leaving / going there / connecting), then by home airport
  function waitTables(r) {
    const pk = r.peak, rows = [...pk.dir.entries()].sort((a, b) => (b[1].out + b[1].in + b[1].via) - (a[1].out + a[1].in + a[1].via));
    const home = [...pk.stuck.entries()].sort((a, b) => b[1] - a[1]).slice(0, 12);
    if (!rows.length) return "";
    return `<details style="margin-top:8px" open><summary>Who is still waiting on day ${pk.day} (the peak)</summary>
      <div class="tablewrap" style="max-height:260px;margin-top:8px"><table><thead><tr><th>Closed airport</th><th class="num">Affected travelers</th>
        <th class="num">Connecting there</th></tr></thead>
        <tbody>${rows.map(([i, d]) => `<tr class="click" data-i="${i}"><td><b>${AP[i].iata}</b> ${esc(AP[i].city)}</td><td class="num">${paxFmt(d.out + d.in)}</td>
          <td class="num">${paxFmt(d.via)}</td></tr>`).join("")}</tbody></table></div>
      <p class="hint" style="margin:6px 0 10px">Affected travelers: still waiting on a trip that starts or ends at this airport (both directions).
        Connecting there: trips that only change planes there. A trip between two closed airports is counted on both rows.</p>
      <div class="tablewrap" style="max-height:240px"><table><thead><tr><th>Home airport (where the trip starts)</th><th>City</th><th class="num">Waiting</th></tr></thead>
        <tbody>${home.map(([i, v]) => `<tr class="click" data-i="${i}"><td><b>${AP[i].iata}</b>${S.closed.includes(i) ? ' <span class="pill loss">closed</span>' : ""}</td><td>${esc(AP[i].city)}</td><td class="num">${paxFmt(v)}</td></tr>`).join("")}</tbody></table></div></details>`;
  }
  function drawAbmChart() {
    const days = abmRes.days, keys = ["rebook", "near", "drive", "late", "quit"];
    const sv = d3.select("#abmChart"); sv.selectAll("*").remove();
    const m = { l: 62, r: 16, t: 34, b: 44 }, w = 760 - m.l - m.r, h = 330 - m.t - m.b;
    const x = d3.scaleBand().domain(days.map(d => d.day)).range([0, w]).padding(0.28);
    const top = d3.max(days, d => Math.max(d.waiting, keys.reduce((s, k) => s + d[k], 0))) || 1;
    const y = d3.scaleLinear().domain([0, top]).nice().range([h, 0]);
    const g = sv.append("g").attr("transform", `translate(${m.l},${m.t})`);
    g.append("g").attr("class", "grid").call(d3.axisLeft(y).ticks(5).tickSize(-w).tickFormat("")).select(".domain").remove();
    g.append("g").attr("class", "axis").attr("transform", `translate(0,${h})`).call(d3.axisBottom(x).tickFormat(d => "Day " + d));
    g.append("g").attr("class", "axis").call(d3.axisLeft(y).ticks(5).tickFormat(d3.format("~s")));
    days.forEach(d => { if (!d.open) g.append("rect").attr("x", x(d.day) - x.step() * x.paddingInner() / 2).attr("y", 0)
      .attr("width", x.step()).attr("height", h).attr("fill", "#FF3B30").attr("opacity", 0.07); });
    g.selectAll("rect.daymark").data(days.map(d => d.day)).join("rect").attr("class", "daymark").attr("x", d => x(d) - x.step() * x.paddingInner() / 2)
      .attr("y", -4).attr("width", x.step()).attr("height", h + 8).attr("rx", 8).attr("fill", "none").attr("stroke", "#1B2A4A").attr("stroke-width", 2).attr("opacity", 0);
    const stack = d3.stack().keys(keys)(days);
    stack.forEach(layer => g.append("g").selectAll("rect").data(layer).join("rect")
      .attr("x", d => x(d.data.day)).attr("width", x.bandwidth()).attr("y", d => y(d[1])).attr("height", d => Math.max(0, y(d[0]) - y(d[1])))
      .attr("fill", ABC[layer.key]).append("title").text(d => `Day ${d.data.day}: ${paxFmt(d.data[layer.key])} ${ABL[layer.key].toLowerCase()}`));
    const line = d3.line().x(d => x(d.day) + x.bandwidth() / 2).y(d => y(d.waiting));
    g.append("path").attr("d", line(days)).attr("fill", "none").attr("stroke", ABC.waiting).attr("stroke-width", 4).attr("stroke-linejoin", "round");
    g.selectAll("circle.wt").data(days).join("circle").attr("class", "wt").attr("cx", d => x(d.day) + x.bandwidth() / 2).attr("cy", d => y(d.waiting))
      .attr("r", 5).attr("fill", ABC.waiting).attr("stroke", "#fff").attr("stroke-width", 2)
      .append("title").text(d => `End of day ${d.day}: ${paxFmt(d.waiting)} still waiting`);
    const lg = sv.append("g").attr("transform", "translate(62,14)"); let lx = 0;
    [...keys, "waiting"].forEach(k => {
      const t = ABS[k], it = lg.append("g").attr("transform", `translate(${lx},0)`);
      if (k === "waiting") it.append("rect").attr("y", -2).attr("width", 16).attr("height", 4).attr("rx", 2).attr("fill", ABC[k]);
      else it.append("rect").attr("y", -6).attr("width", 12).attr("height", 12).attr("rx", 3).attr("fill", ABC[k]);
      const tx = it.append("text").attr("x", 18).attr("y", 4).attr("font-size", 11.5).attr("font-weight", 700).text(t);
      lx += 34 + (tx.node().getComputedTextLength ? tx.node().getComputedTextLength() : t.length * 6.5);
    });
    g.append("text").attr("x", w / 2).attr("y", h + 38).attr("text-anchor", "middle").attr("font-size", 12.5).attr("font-weight", 800)
      .text("Bars: what travelers did that day · shaded days: airports closed");
  }
  const HAZARD = 150;   // miles: airports this close can be hit by the same storm
  function backupHtml(r) {
    const rows = r.backups.filter(b => b.from !== b.to || b.kind === "hub").slice(0, 10);
    if (!rows.length) return "";
    const how = b => b.kind === "near" ? "Nearby airport: trips start or end here instead" : b.from === b.to ? "Nonstop flight instead of connecting" : "Replacement connection";
    return `<h3 class="abmh">Backup airports</h3>
      <p class="hint" style="margin:0 0 8px">Open airports that took over from the closed ones in this run. A backup within ${HAZARD} miles could be hit by the same storm:
        press Close to shut it too, then run again.</p>
      <div class="tablewrap" style="max-height:320px"><table><thead><tr><th>Closed</th><th>Backup</th><th>How it helped</th><th class="num">Travelers</th>
        <th class="num">Miles apart</th><th>Same storm?</th><th></th></tr></thead><tbody>${rows.map(b => {
          const same = b.from === b.to, mi = same ? 0 : gcMiles(AP[b.from], AP[b.to]), close = !same && mi <= HAZARD;
          return `<tr><td><b>${AP[b.from].iata}</b></td><td>${same ? "—" : `<b>${AP[b.to].iata}</b> ${esc(AP[b.to].city)}`}</td><td>${how(b)}</td>
            <td class="num">${paxFmt(b.v)}</td><td class="num">${same ? "" : fmt(Math.round(mi))}</td>
            <td>${same ? "" : close ? `<span class="pill loss">Likely</span>` : "Unlikely"}</td>
            <td>${same || S.closed.includes(b.to) ? "" : `<button class="btn" data-close="${b.to}">Close</button>`}</td></tr>`; }).join("")}</tbody></table></div>`;
  }
  function reopenHtml(r) {
    if (S.closed.length < 2) return "";
    const rec = r.recovery.slice().sort((p, q) => p.reopenDay - q.reopenDay);
    return `<h3 class="abmh">Reopening order</h3>
      <p class="hint" style="margin:0 0 8px">${REOPEN[r.opt.reopen]}: the day each airport reopens, and the trips through it
        (starting, ending or connecting there) that were given up. A trip through two closed airports counts for both.</p>
      <div class="tablewrap" style="max-height:260px"><table><thead><tr><th>Airport</th><th class="num">Reopens on day</th>
        <th class="num">Most travelers waiting</th><th class="num">Trips given up</th></tr></thead>
        <tbody>${rec.map(x => `<tr><td><b>${AP[x.i].iata}</b> ${esc(AP[x.i].city)}</td><td class="num">${x.reopenDay ?? "—"}</td>
          <td class="num">${paxFmt(x.peak)}</td><td class="num">${paxFmt(x.quit)}</td></tr>`).join("")}</tbody></table></div>
      <div style="display:flex;gap:10px;align-items:center;flex-wrap:wrap;margin:12px 0 8px">
        <button class="btn primary" id="abmCompare">${abmCmp ? "Compare again" : "Compare all reopening orders"}</button>
        <span class="hint" id="cmpStatus" style="margin:0"></span></div>
      <div id="cmpOut">${abmCmp ? cmpHtml() : ""}</div>`;
  }
  function runCompare() {
    const keys = Object.keys(REOPEN), res = {}, st = document.getElementById("cmpStatus"), b = document.getElementById("abmCompare");
    b.disabled = true; const base = abmRes.opt; let n = 0;
    const step = () => {
      if (n === keys.length) { abmCmp = { res, opt: base }; renderAbmOut(); return; }
      st.textContent = `Running ${n + 1} of ${keys.length}: ${REOPEN[keys[n]].toLowerCase()}…`;
      setTimeout(() => { res[keys[n]] = abmRun(S.closed, Object.assign({}, base, { reopen: keys[n] })); n++; step(); }, 20);
    };
    step();
  }
  function cmpHtml() {
    const R = abmCmp.res, keys = Object.keys(R), staged = keys.filter(k => k !== "together");
    const best = staged.reduce((b, k) => (R[k].tot.quit < R[b].tot.quit ? k : b), staged[0]);
    return `<p class="summary">Reopening one airport a day, <b>${REOPEN[best].toLowerCase()}</b> loses the fewest trips here
        (${paxFmt(R[best].tot.quit)} given up). Reopening everything at once loses ${paxFmt(R.together.tot.quit)}.</p>
      <div class="tablewrap"><table><thead><tr><th>Reopening order</th><th>Sequence</th><th class="num">Gave up</th><th class="num">Flew after waiting</th>
        <th class="num">Average wait</th><th class="num">Clear by day</th></tr></thead><tbody>${keys.map(k => {
          const r = R[k], T = r.tot;
          return `<tr${k === best ? ' style="background:var(--accent-soft)"' : ""}><td><span class="dot" style="background:${RPC[k]}"></span> ${REOPEN[k]}</td>
            <td>${k === "together" ? "all on day " + (abmCmp.opt.days + 1) : r.reopenOrder.map(i => AP[i].iata).join(" → ")}</td>
            <td class="num">${paxFmt(T.quit)}</td><td class="num">${paxFmt(T.late)}</td>
            <td class="num">${T.late ? (T.lateDays / T.late).toFixed(1) + " days" : "—"}</td><td class="num">${r.clearDay ?? "later"}</td></tr>`; }).join("")}</tbody></table></div>
      <svg class="chart" id="cmpChart" viewBox="0 0 760 300" role="img" aria-label="Travelers still waiting by day for each reopening order" style="margin-top:10px"></svg>
      <p class="hint">Random order is one fixed shuffle. Line colors match the dots in the table. Degree and betweenness come from the map’s network.</p>`;
  }
  function drawCmpChart() {
    const R = abmCmp.res, keys = Object.keys(R), sv = d3.select("#cmpChart"); if (sv.empty()) return; sv.selectAll("*").remove();
    const m = { l: 62, r: 16, t: 34, b: 44 }, w = 760 - m.l - m.r, h = 300 - m.t - m.b;
    const nd = d3.max(keys, k => R[k].days.length), top = d3.max(keys, k => d3.max(R[k].days, d => d.waiting)) || 1;
    const x = d3.scaleLinear().domain([1, nd]).range([0, w]), y = d3.scaleLinear().domain([0, top]).nice().range([h, 0]);
    const g = sv.append("g").attr("transform", `translate(${m.l},${m.t})`);
    g.append("g").attr("class", "grid").call(d3.axisLeft(y).ticks(5).tickSize(-w).tickFormat("")).select(".domain").remove();
    g.append("g").attr("class", "axis").attr("transform", `translate(0,${h})`).call(d3.axisBottom(x).ticks(nd).tickFormat(d => "Day " + d));
    g.append("g").attr("class", "axis").call(d3.axisLeft(y).ticks(5).tickFormat(d3.format("~s")));
    const line = d3.line().x(d => x(d.day)).y(d => y(d.waiting));
    keys.forEach(k => g.append("path").attr("d", line(R[k].days)).attr("fill", "none").attr("stroke", RPC[k]).attr("stroke-width", 3.5)
      .attr("stroke-linejoin", "round").append("title").text(REOPEN[k]));
    g.append("text").attr("x", w / 2).attr("y", h + 38).attr("text-anchor", "middle").attr("font-size", 12.5).attr("font-weight", 800).text("Travelers still waiting at the end of each day");
  }
  // linked with the trip planner (planner.html on the same site): closures are saved in the browser and read by both pages
  const LINK = "airlink.closed", LINK_HOURS = 12;
  function readLink() { try { const r = JSON.parse(localStorage.getItem(LINK) || "null"); return r && Date.now() - r.t < LINK_HOURS * 3600e3 ? r.closed : null; } catch (e) { return null; } }
  function syncPlanner() {
    const codes = S.closed.map(i => AP[i].iata).join(",");
    try { if (codes !== readLink()) localStorage.setItem(LINK, JSON.stringify({ closed: codes, t: Date.now() })); } catch (e) { /* storage off: the links still carry them */ }
    const href = S.closed.length && S.closed.length <= 60 ? "planner.html?closed=" + codes : "planner.html";
    ["plannerLink", "planLink"].forEach(id => { const a = document.getElementById(id); if (a) a.href = href; });
  }
  function applyLink() {
    const c = readLink(); if (c === null) return false;
    const ids = c.split(",").map(x => BY[x.trim()]).filter(Boolean).map(a => a.i);
    if (ids.join() === S.closed.join()) return false;
    S.closed = ids; closuresChanged(); return true;
  }
  window.addEventListener("storage", e => { if (e.key === LINK) applyLink(); });
