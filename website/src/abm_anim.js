  // ---------- "Day by day on the map": auto-playing replay of an ABM run ----------
  // Closed airports (red, green once reopened), a yellow bubble for travelers still waiting on each,
  // and lines to the open airports travelers used instead that day (blue: nearby airport, green: replacement connection).
  const AN = { timer: null, day: 0, playing: false, n: 0, draw: null };
  const ANW = 760, ANH = 430, AN_STEP = 1700;
  const anStill = () => window.matchMedia && matchMedia("(prefers-reduced-motion: reduce)").matches;
  function animHtml() {
    return `<h3 class="abmh">Day by day on the map</h3>
      <p class="hint" style="margin:0 0 8px">A replay of this run. Red: airport closed · green: reopened · yellow bubble: travelers still waiting, drawn at the airport where their trip starts (so trips to the closed airports show up across the country) ·
        lines: open airports travelers used instead that day (<span style="color:${ABC.near};font-weight:800">blue</span> = drove to a nearby airport,
        <span style="color:${ABC.rebook};font-weight:800">green</span> = connected somewhere else). <b>Click an airport</b> to see its numbers and, in <span style="color:#D6336C;font-weight:800">pink</span> lines, where its waiting travelers cannot fly to yet.</p>
      <div class="anfs" id="anFs"><div class="anwrap"><div class="anmap"><div class="mapbar"><button class="fsbtn" id="anFsBtn" title="Full screen" aria-label="Full screen">⛶</button>
        <button id="anZin" title="Zoom in" aria-label="Zoom in">+</button><button id="anZout" title="Zoom out" aria-label="Zoom out">−</button><button id="anZreset" title="Reset view" aria-label="Reset view">⟲</button></div><svg id="abmAnim" viewBox="0 0 ${ANW} ${ANH}" role="img" aria-label="Animated map of the closure, day by day"></svg></div>
        <div class="anbox" id="anBox" aria-live="polite"></div></div>
      <div class="anctl"><button class="btn" id="anPrev" title="Previous day" aria-label="Previous day">\u2039 Day</button><button class="btn primary" id="anPlay" aria-label="Play">\u25B6\uFE0E Play</button><button class="btn" id="anNext" title="Next day" aria-label="Next day">Day \u203A</button>
        <input type="range" id="anDay" min="1" max="1" step="1" value="1" aria-label="Day">
        <span class="hint" id="anDayLab" style="margin:0;white-space:nowrap"></span></div></div>`;
  }
  // full screen for the replay (map, numbers and play controls together); falls back to a fixed overlay
  function wireAnFs() {
    const box = document.getElementById("anFs"), btn = document.getElementById("anFsBtn"); if (!box || !btn) return;
    const nat = () => document.fullscreenElement || document.webkitFullscreenElement;
    const on = () => nat() === box || box.classList.contains("fs");
    const ui = () => { const f = on(); btn.textContent = f ? "✕" : "⛶"; btn.title = f ? "Exit full screen (Esc)" : "Full screen"; btn.setAttribute("aria-label", btn.title); };
    const fallback = () => { box.classList.add("fs"); document.body.style.overflow = "hidden"; ui(); };
    btn.onclick = () => {
      if (box.classList.contains("fs")) { box.classList.remove("fs"); document.body.style.overflow = ""; return ui(); }
      if (nat()) { const ex = document.exitFullscreen || document.webkitExitFullscreen; if (ex) ex.call(document); return; }
      const req = box.requestFullscreen || box.webkitRequestFullscreen; if (!req) return fallback();
      try { const p = req.call(box); if (p && p.catch) p.catch(fallback); } catch (e) { fallback(); }
    };
    if (!AN.fsWired) { AN.fsWired = true;
      ["fullscreenchange", "webkitfullscreenchange"].forEach(ev => document.addEventListener(ev, () => { const b = document.getElementById("anFsBtn"); if (b) { const f = !!nat(); b.textContent = f ? "✕" : "⛶"; } }));
      document.addEventListener("keydown", e => { const x = document.getElementById("anFs"); if (e.key === "Escape" && x && x.classList.contains("fs")) document.getElementById("anFsBtn").click(); }); }
  }
  function stopAnim() { if (AN.timer) clearInterval(AN.timer); AN.timer = null; AN.playing = false;
    const b = document.getElementById("anPlay"); if (b) { b.textContent = AN.day >= AN.n ? "\u21BA\uFE0E Replay" : "\u25B6\uFE0E Play"; b.setAttribute("aria-label", b.textContent.split(" ").pop()); } }
  function playAnim() {
    if (AN.day >= AN.n) AN.day = 0;
    AN.playing = true; const b = document.getElementById("anPlay"); b.textContent = "\u275A\u275A Pause"; b.setAttribute("aria-label", "Pause");
    const tick = () => { if (!document.getElementById("abmAnim")) return stopAnim(); AN.day++; AN.draw(AN.day, true); if (AN.day >= AN.n) stopAnim(); };
    tick(); AN.timer = setInterval(tick, AN_STEP);
  }
  function drawAbmAnim() {
    stopAnim();
    const r = abmRes, days = r.days, sv = d3.select("#abmAnim"); if (sv.empty()) return;
    sv.selectAll("*").remove(); AN.n = days.length; AN.day = 0;
    // which airports appear: the closed ones and every backup used on any day
    const involved = new Set(S.closed); days.forEach(d => d.flows.forEach(f => { involved.add(f.from); involved.add(f.to); }));
    const cnt = d3.rollup(S.closed, v => v.length, i => AP[i].region), region = [...cnt.entries()].sort((a, b) => b[1] - a[1])[0][0];
    // travelers wait all over the country (trips to and from the closed airports), so the Lower 48 is shown whole
    const pts = [...involved].filter(i => AP[i].region === region);
    const P0 = pts.map(i => [AP[i].lon, AP[i].lat]), cx = d3.mean(P0, p => p[0]), cy = d3.mean(P0, p => p[1]);
    const span = region === "Hawaii" ? 1.2 : 5;
    const box = region === "Lower 48" ? lower48 : { type: "MultiPoint", coordinates: P0.concat([[cx - span, cy - span / 1.6], [cx + span, cy + span / 1.6]]) };
    const base = region === "Alaska" ? d3.geoConicEqualArea().parallels([55, 65]).rotate([154, 0]) : region === "Hawaii" ? d3.geoMercator() : d3.geoAlbers();
    const pj = base.fitExtent(region === "Lower 48" ? [[30, 34], [ANW - 16, ANH - 12]] : [[50, 46], [ANW - 50, ANH - 30]], box), gp = d3.geoPath(pj);
    sv.append("rect").attr("width", ANW).attr("height", ANH).attr("fill", "#A8DCFF");
    const gLand = sv.append("g");     // land is moved by the zoom transform; markers are re-placed so they keep their size
    gLand.append("g").selectAll("path").data(countries.features).join("path").attr("d", gp).attr("fill", "#F1F1EC").attr("stroke", "#fff").attr("stroke-width", 1.2).attr("vector-effect", "non-scaling-stroke");
    gLand.append("g").selectAll("path").data(statesFC.features).join("path").attr("d", gp).attr("fill", f => CANDY[STATE_COLOR[FIPS[f.id]]]).attr("stroke", "#fff").attr("stroke-width", 1.2).attr("vector-effect", "non-scaling-stroke");
    let T = d3.zoomIdentity;
    const xy = i => { const q = pj([AP[i].lon, AP[i].lat]); return q && T.apply(q); };
    const gX = sv.append("g").attr("pointer-events", "none"), gF = sv.append("g"), gW = sv.append("g"), gB = sv.append("g"), gC = sv.append("g"), gS = sv.append("g").attr("pointer-events", "none"), gL = sv.append("g");
    AN.sel = null;
    // yellow bubbles: travelers still waiting, at the airport where their trip starts (closed airports and everywhere else)
    const inReg = i => AP[i].region === region && xy(i);
    const top = d3.max(days, d => d3.max([...d.stuck.values()]) || 0) || 1;
    const rW = d3.scaleSqrt().domain([0, top]).range([0, 40]);
    const topF = d3.max(days, d => d3.max(d.flows, f => f.v) || 0) || 1;
    const wF = d3.scaleSqrt().domain([0, topF]).range([1.5, 9]);
    const closedPts = S.closed.filter(i => AP[i].region === region && xy(i));
    const allOrig = new Set(); days.forEach(d => d.stuck.forEach((v, i) => { if (v >= 1 && inReg(i)) allOrig.add(i); }));
    // label the biggest closed airports only (a quake or storm area can close a dozen small ones)
    const closedLab = closedPts.slice().sort((a, b) => AP[b].degree - AP[a].degree).slice(0, 5);
    // labels: closed airports always; backups when busy
    const busy = new Map(); days.forEach(d => d.flows.forEach(f => busy.set(f.to, (busy.get(f.to) || 0) + f.v)));
    const backLab = [...busy.entries()].filter(([i]) => !S.closed.includes(i) && AP[i].region === region).sort((a, b) => b[1] - a[1]).slice(0, 5).map(e => e[0]);
    const tr = (sel, anim) => (anim && !anStill() ? sel.transition().duration(650) : sel);
    const slider = document.getElementById("anDay"), lab = document.getElementById("anDayLab"), boxEl = document.getElementById("anBox");
    slider.max = AN.n;
    AN.draw = (n, anim) => {
      const d = days[n - 1], shut = new Set(d.shut);
      slider.value = n; lab.textContent = `Day ${n} of ${AN.n}`;
      document.getElementById("anPrev").disabled = n <= 1; document.getElementById("anNext").disabled = n >= AN.n;
      // lines to backup airports used today
      const fl = d.flows.filter(f => f.from !== f.to && AP[f.from].region === region && AP[f.to].region === region).sort((a, b) => b.v - a.v).slice(0, 30);
      const lines = gF.selectAll("line").data(fl, f => f.kind + f.from + ":" + f.to);
      lines.exit().call(s => tr(s, anim).attr("stroke-opacity", 0).remove());
      const le = lines.enter().append("line").attr("class", "anflow").attr("stroke-linecap", "round").attr("stroke-opacity", 0)
        .attr("x1", f => xy(f.from)[0]).attr("y1", f => xy(f.from)[1]).attr("x2", f => xy(f.to)[0]).attr("y2", f => xy(f.to)[1]);
      le.merge(lines).attr("x1", f => xy(f.from)[0]).attr("y1", f => xy(f.from)[1]).attr("x2", f => xy(f.to)[0]).attr("y2", f => xy(f.to)[1]);
      tr(le.merge(lines), anim).attr("stroke", f => (f.kind === "near" ? ABC.near : ABC.rebook)).attr("stroke-width", f => wF(f.v)).attr("stroke-opacity", 0.75);
      gF.selectAll("line").each(function (f) { d3.select(this).selectAll("title").data([f]).join("title")
        .text(`Day ${n}: ${paxFmt(f.v)} travelers used ${AP[f.to].iata} instead of ${AP[f.from].iata}`); });
      // backup airports used today
      const bk = [...new Set(fl.map(f => f.to))].filter(i => !S.closed.includes(i));
      gB.selectAll("circle").data(bk, i => i).join(e => e.append("circle").attr("r", 0).attr("stroke", "#fff").attr("stroke-width", 1.5),
        u => u, x => x.call(s => tr(s, anim).attr("r", 0).remove()))
        .attr("cx", i => xy(i)[0]).attr("cy", i => xy(i)[1]).attr("fill", "#1B2A4A").attr("class", "anpick").attr("data-i", i => i).call(s => tr(s, anim).attr("r", 4));
      // waiting bubbles at every trip's starting airport (keyed by airport so they grow and shrink between days)
      const wt = [...new Set([...allOrig])].map(i => ({ i, v: d.stuck.get(i) || 0 }));
      gW.selectAll("circle").data(wt, w => w.i).join(e => e.append("circle").attr("r", 0)).attr("cx", w => xy(w.i)[0]).attr("cy", w => xy(w.i)[1])
        .attr("fill", ABC.waiting).attr("fill-opacity", 0.42).attr("stroke", "#C99400").attr("stroke-width", 1).attr("class", "anpick").attr("data-i", w => w.i)
        .call(s => tr(s, anim).attr("r", w => (w.v >= 1 ? Math.max(2, rW(w.v)) : 0)))
        .each(function (w) { d3.select(this).selectAll("title").data([w]).join("title").text(`${AP[w.i].iata} ${AP[w.i].city}: ${paxFmt(w.v)} travelers whose trip starts here are still waiting (end of day ${n})`); });
      const topWait = wt.filter(w => w.v >= 1 && !S.closed.includes(w.i)).sort((a, b) => b.v - a.v).slice(0, 6).map(w => w.i);
      gC.selectAll("circle").data(closedPts, i => i).join("circle").attr("cx", i => xy(i)[0]).attr("cy", i => xy(i)[1]).attr("r", 7)
        .attr("stroke", "#fff").attr("stroke-width", 2).attr("class", "anpick").attr("data-i", i => i).call(s => tr(s, anim).attr("fill", i => (shut.has(i) ? "#FF3B30" : "#16A765")));
      const labs = [...new Set(closedLab.concat(topWait, backLab.filter(i => bk.includes(i) && xy(i))))];
      gL.selectAll("text").data(labs.filter(i => xy(i)), i => i).join("text").text(i => AP[i].iata)
        .attr("x", i => xy(i)[0] + 9).attr("y", i => xy(i)[1] - 8).attr("font-size", i => (S.closed.includes(i) ? 13 : 11.5)).attr("font-weight", 900)
        .attr("fill", i => (!S.closed.includes(i) ? "#1B2A4A" : shut.has(i) ? "#9B1C13" : "#0B5C35")).attr("stroke", "#fff").attr("stroke-width", 3.5).attr("paint-order", "stroke").attr("class", "anpick").attr("data-i", i => i);
      // selected airport: where its waiting travelers cannot get to yet (links), a ring, and its numbers in the side box
      const dests = AN.sel === null ? [] : destsOf(AN.sel, d);
      const dl = dests.filter(e => xy(e.i)).slice(0, 40), wX = d3.scaleSqrt().domain([0, d3.max(dl, e => e.v) || 1]).range([1, 7]);
      gX.selectAll("line").data(dl, e => e.i).join("line").attr("x1", () => xy(AN.sel)[0]).attr("y1", () => xy(AN.sel)[1])
        .attr("x2", e => xy(e.i)[0]).attr("y2", e => xy(e.i)[1]).attr("stroke", "#D6336C").attr("stroke-opacity", 0.6).attr("stroke-width", e => wX(e.v)).attr("stroke-linecap", "round");
      gX.selectAll("circle").data(dl, e => e.i).join("circle").attr("cx", e => xy(e.i)[0]).attr("cy", e => xy(e.i)[1]).attr("r", 3).attr("fill", "#A61E4D");
      const si = AN.sel !== null && xy(AN.sel) ? [AN.sel] : [];
      gS.selectAll("circle").data(si).join("circle").attr("cx", i => xy(i)[0]).attr("cy", i => xy(i)[1]).attr("r", 12)
        .attr("fill", "none").attr("stroke", "#7C3AED").attr("stroke-width", 3);
      dl.slice(0, 6).filter(e => !labs.includes(e.i)).forEach(e => gL.append("text").attr("class", "anpick").attr("data-i", e.i).text(AP[e.i].iata)
        .attr("x", xy(e.i)[0] + 7).attr("y", xy(e.i)[1] - 6).attr("font-size", 11.5).attr("font-weight", 900).attr("fill", "#A61E4D")
        .attr("stroke", "#fff").attr("stroke-width", 3.5).attr("paint-order", "stroke"));
      if (si.length && !labs.includes(AN.sel)) gL.append("text").attr("class", "anpick").attr("data-i", AN.sel).text(AP[AN.sel].iata)
        .attr("x", xy(AN.sel)[0] + 13).attr("y", xy(AN.sel)[1] - 10).attr("font-size", 13).attr("font-weight", 900).attr("fill", "#5B21B6")
        .attr("stroke", "#fff").attr("stroke-width", 3.5).attr("paint-order", "stroke");
      // the day's numbers
      const nShut = d.shut.length;
      const keepTop = boxEl.querySelector(".aninner") && AN.lastSel === AN.sel ? boxEl.querySelector(".aninner").scrollTop : 0; AN.lastSel = AN.sel;
      boxEl.innerHTML = `<div class="aninner"><div class="anday">Day ${n}</div>
        <div class="anst ${nShut ? "bad" : "ok"}">${nShut ? `${nShut} of ${S.closed.length} airport${S.closed.length > 1 ? "s" : ""} closed` : "All airports open"}</div>
        <div class="anrow"><i style="background:${ABC.waiting}"></i>Still waiting <b>${paxFmt(d.waiting)}</b></div>
        ${["rebook", "near", "drive", "late", "quit"].map(k => `<div class="anrow"><i style="background:${ABC[k]}"></i>${ABS[k]} today <b>${paxFmt(d[k])}</b></div>`).join("")}
        ${AN.sel === null ? idleHtml(d, n) : selHtml(AN.sel, d, n)}</div>`;
      boxEl.querySelectorAll("tr[data-pick]").forEach(tr => tr.onclick = () => { AN.sel = +tr.dataset.pick; AN.draw(n, false); });
      boxEl.querySelector(".aninner").scrollTop = keepTop;
      const cx = boxEl.querySelector(".anselx"); if (cx) cx.onclick = () => { AN.sel = null; AN.draw(n, false); };
      d3.selectAll("#abmChart .daymark").attr("opacity", m => (m === n ? 1 : 0));
    };
    // what the side box says about one airport on day n
    const rec = new Map(r.recovery.map(x => [x.i, x]));
    // travelers still waiting on day d whose trip starts at x, by where they are trying to go
    const OD = r.groupsOD;
    // why a group is still waiting on day d (its airports' state that day)
    const WHY = ["Destination closed", "Airport closed", "Connection closed", "Waiting for seats"];
    function destsOf(x, d) {
      const shut = new Set(d.shut), m = new Map();
      for (let a = 0; a < OD.GI.length; a++) { const v = d.snap[a]; if (v <= 1e-6 || OD.GI[a] !== x) continue;
        const j = OD.GJ[a], h1 = OD.G1[a], h2 = OD.G2[a];
        const w = shut.has(j) ? 0 : shut.has(x) ? 1 : (h1 >= 0 && shut.has(h1)) || (h2 >= 0 && shut.has(h2)) ? 2 : 3;
        if (!m.has(j)) m.set(j, { i: j, v: 0, why: [0, 0, 0, 0] }); const e = m.get(j); e.v += v; e.why[w] += v; }
      return [...m.values()].filter(e => e.v >= 1).map(e => Object.assign(e, { w: e.why.indexOf(Math.max(...e.why)) })).sort((a, b) => b.v - a.v);
    }
    const destTable = (ds, x0) => `<table class="antab"><thead><tr><th>To</th><th class="num">Waiting</th><th>Why</th></tr></thead><tbody>${ds.map(e =>
      `<tr data-pick="${e.i}"><td><b>${AP[e.i].iata}</b><span class="anc">${esc(AP[e.i].city)}</span></td><td class="num">${paxFmt(e.v)}</td><td class="anw w${e.w}">${e.w === 0 ? AP[e.i].iata + " closed" : e.w === 1 ? AP[x0].iata + " closed" : WHY[e.w]}</td></tr>`).join("")}</tbody></table>`;
    // nothing selected: the airports with the most travelers still waiting today (trip starts there)
    function idleHtml(d, n) {
      const top = [...d.stuck.entries()].filter(e => e[1] >= 1).sort((a, b) => b[1] - a[1]).slice(0, 25), shut = new Set(d.shut);
      return `<p class="anhint">Click an airport on the map, or a row below, to see where its travelers cannot fly to yet.</p>
        ${top.length ? `<div class="anh2">Most travelers waiting, by home airport</div>
        <table class="antab"><thead><tr><th>Airport</th><th class="num">Waiting</th><th>Today</th></tr></thead><tbody>${top.map(([i, v]) =>
          `<tr data-pick="${i}"><td><b>${AP[i].iata}</b><span class="anc">${esc(AP[i].city)}</span></td><td class="num">${paxFmt(v)}</td><td class="anw ${S.closed.includes(i) ? (shut.has(i) ? "w1" : "w3") : ""}">${S.closed.includes(i) ? (shut.has(i) ? "Closed" : "Reopened") : "Open"}</td></tr>`).join("")}</tbody></table>` : `<p class="anhint">Nobody is waiting at the end of day ${n}.</p>`}`;
    }
    function selHtml(x, d, n) {
      const A = AP[x], row = (k, v) => `<div class="anrow">${k}<b>${v}</b></div>`, L = [];
      const status = S.closed.includes(x) ? (d.shut.includes(x) ? `<span class="anst bad">Closed</span>`
        : `<span class="anst ok">Reopened on day ${rec.get(x).reopenDay}</span>`) : `<span class="anst ok">Open</span>`;
      L.push(row("Waiting, trip starts here", paxFmt(d.stuck.get(x) || 0)));
      const dr = d.dir.get(x);
      if (dr) { L.push(row("Waiting, trip starts or ends here", paxFmt(dr.out + dr.in))); L.push(row("Waiting to connect here", paxFmt(dr.via))); }
      if (rec.has(x)) L.push(row("Trips given up (whole run)", paxFmt(rec.get(x).quit)));
      const inn = d.flows.filter(f => f.to === x && f.from !== x), out = d.flows.filter(f => f.from === x && f.to !== x).sort((a, b) => b.v - a.v);
      if (inn.length) L.push(row(`Used today instead of ${[...new Set(inn.map(f => AP[f.from].iata))].slice(0, 3).join(", ")}`, paxFmt(d3.sum(inn, f => f.v))));
      if (out.length) L.push(`<div class="anrow">Its travelers used today:</div><div class="anlist">${out.slice(0, 4).map(f => `${AP[f.to].iata} ${paxFmt(f.v)}`).join(" · ")}</div>`);
      const ds = destsOf(x, d);
      if (ds.length) L.push(`<div class="anh2">Can't fly yet to</div><div class="anhint" style="margin:0 0 4px">Trips from ${A.iata} still waiting at the end of day ${n}, ${ds.length} destination${ds.length > 1 ? "s" : ""}. Click a row to select that airport.</div>${destTable(ds, x)}`);
      return `<div class="ansel"><div class="anselh"><b>${A.iata}</b> ${esc(A.city)}<button class="anselx" aria-label="Close airport details">×</button></div>
        <div class="anselsub">${esc(A.name)} · ${status} · day ${n}</div>${L.join("")}</div>`;
    }
    // pick the drawn airport whose centre is nearest the click (bubbles overlap, so the top element is not always the one meant)
    sv.on("click", ev => { const [px, py] = d3.pointer(ev, sv.node()); let best = null, bd = 22;
      sv.selectAll(".anpick").each(function () { const i = +this.getAttribute("data-i"), q = xy(i); if (!q) return;
        const dd = Math.hypot(q[0] - px, q[1] - py); if (dd < bd) { bd = dd; best = i; } });
      AN.sel = best; AN.draw(Math.max(1, AN.day), false); });
    // zoom and pan (wheel, drag, pinch, or the + / − buttons)
    const zoom = d3.zoom().extent([[0, 0], [ANW, ANH]]).scaleExtent([1, 12]).translateExtent([[-100, -100], [ANW + 100, ANH + 100]])
      .on("zoom", ev => { T = ev.transform; gLand.attr("transform", T); AN.draw(Math.max(1, AN.day), false); });
    sv.call(zoom).on("dblclick.zoom", null);
    const zb = (id, f) => { const b = document.getElementById(id); if (b) b.onclick = f; };
    zb("anZin", () => sv.transition().duration(250).call(zoom.scaleBy, 1.6));
    zb("anZout", () => sv.transition().duration(250).call(zoom.scaleBy, 1 / 1.6));
    zb("anZreset", () => sv.transition().duration(300).call(zoom.transform, d3.zoomIdentity));
    wireAnFs();
    const step = k => { AN.day = Math.min(AN.n, Math.max(1, (AN.day || 1) + k)); stopAnim(); AN.draw(AN.day, true); };
    document.getElementById("anPrev").onclick = () => step(-1);
    document.getElementById("anNext").onclick = () => step(1);
    // left and right arrow keys step a day when the replay has focus
    document.getElementById("anFs").onkeydown = e => { if (e.target.tagName === "INPUT") return;
      if (e.key === "ArrowLeft") { e.preventDefault(); step(-1); } if (e.key === "ArrowRight") { e.preventDefault(); step(1); } };
    slider.oninput = () => { stopAnim(); AN.day = +slider.value; AN.draw(AN.day, false); };
    document.getElementById("anPlay").onclick = () => (AN.playing ? stopAnim() : playAnim());
    if (anStill()) { AN.day = 1; AN.draw(1, false); stopAnim(); }
    else { AN.draw(1, false); AN.day = 0; setTimeout(() => { if (document.getElementById("abmAnim") && !AN.playing && AN.day === 0) playAnim(); }, 600); }
  }
