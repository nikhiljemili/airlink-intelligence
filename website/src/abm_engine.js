  // ---------- traveler reactions (agent-based model) ----------
  // Agents are traveler groups: everyone flying the same 2014 itinerary on the same day (DB1B). Each day a group
  // whose trip touches a closed airport follows its contingency plan, competing for the empty seats on each route
  // (T-100, June 2014: seats minus passengers). Travelers whose trips avoid the closed airports keep their own seats.
  // Closed airports reopen all at once or one per day in a chosen order.
  const SEATS = JSON.parse(document.getElementById("seats").textContent);   // per route and direction, per day
  const NR = RT.length, legOf = new Map();
  RT.forEach(r => { legOf.set(r.s * N + r.d, r.k); legOf.set(r.d * N + r.s, r.k); });
  const ROAD = 1.2;   // road miles per straight-line mile (rough average)
  function gcMiles(a, b) {
    const r = Math.PI / 180, dp = (b.lat - a.lat) * r, dl = (b.lon - a.lon) * r;
    const h = Math.sin(dp / 2) ** 2 + Math.cos(a.lat * r) * Math.cos(b.lat * r) * Math.sin(dl / 2) ** 2;
    return 2 * 3958.8 * Math.asin(Math.sqrt(h));
  }
  const roadMiles = (i, j) => ROAD * gcMiles(AP[i], AP[j]);
  const canDrive = (i, j) => AP[i].region === "Lower 48" && AP[j].region === "Lower 48";
  const BIGNBR = adj.map(list => list.slice().sort((x, y) => AP[y].degree - AP[x].degree).slice(0, 30));
  const ABM_DEFAULT = { days: 2, patience: 3, driveMax: 400, nearMax: 150, driveShare: 60, extra: 20, reopen: "together",
                        plans: { rebook: true, drive: true, near: true, wait: true } };
  const REOPEN = { together: "All at once", degree: "Most routes first", betweenness: "Biggest bridge first",
                   stranded: "Most travelers waiting first", random: "Random order" };

  function abmRun(closedIdx, o) {
    const c = new Uint8Array(N); closedIdx.forEach(i => (c[i] = 1));
    const C = o.days, P = o.patience, share = o.driveShare / 100;
    const staged = o.reopen !== "together" && closedIdx.length > 1;
    const maxDays = C + (staged ? closedIdx.length - 1 : 0) + 14;
    let seed = 7; const rnd = () => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648; };
    // affected groups: the usual itinerary starts, ends or connects at an airport that closes.
    // The DB1B table stores each airport pair once (both directions together), so each pair becomes two groups,
    // half the travelers each way (A to B through its connections, and B to A back through them).
    const GI = [], GJ = [], G1 = [], G2 = [], GP = [];
    for (let k = 0; k < NOD; k++) {
      const i = ODI[k], j = ODJ[k], h1 = OH1[k], h2 = OH2[k];
      if (!(c[i] || c[j] || (h1 >= 0 && c[h1]) || (h2 >= 0 && c[h2]))) continue;
      GI.push(i, j); GJ.push(j, i); G1.push(h1, h2 >= 0 ? h2 : h1); G2.push(h2, h2 >= 0 ? h1 : -1); GP.push(ODP[k] / 2, ODP[k] / 2);
    }
    const nA = GI.length;
    const order = Int32Array.from({ length: nA }, (_, a) => a);
    for (let a = nA - 1; a > 0; a--) { const b = Math.floor(rnd() * (a + 1)); const t = order[a]; order[a] = order[b]; order[b] = t; }
    // reopening plan for the staged orders
    let queue = closedIdx.slice();
    if (o.reopen === "degree") queue.sort((x, y) => AP[y].degree - AP[x].degree);
    if (o.reopen === "betweenness") queue.sort((x, y) => AP[y].btw - AP[x].btw);
    if (o.reopen === "random") for (let a = queue.length - 1; a > 0; a--) { const b = Math.floor(rnd() * (a + 1)); [queue[a], queue[b]] = [queue[b], queue[a]]; }
    const reopened = new Uint8Array(N), reopenDay = new Map();
    // nearby open airports for each closed airport (same region, by road); re-checked against today's closures
    const near = new Map();
    closedIdx.forEach(x => {
      const L = [];
      if (AP[x].region === "Lower 48") for (let y = 0; y < N; y++) {
        if (y === x || AP[y].region !== "Lower 48") continue;
        const m = roadMiles(x, y); if (m <= o.nearMax) L.push([m, y]);
      }
      near.set(x, L.sort((p, q) => p[0] - q[0]).map(p => p[1]));
    });
    // candidate itineraries with up to two connections, avoiding today's closed airports (cached per closure state)
    const caches = new Map(); let cache = null;
    function paths(u, v) {
      const key = u * N + v; if (cache.has(key)) return cache.get(key);
      const out = [];
      if (c[u] || c[v]) { cache.set(key, out); return out; }
      const lim = 2.5 * gcMiles(AP[u], AP[v]) + 500, legM = (x, y) => gcMiles(AP[x], AP[y]);
      if (legOf.has(u * N + v)) out.push([legM(u, v), u, v]);
      for (const h of adj[u]) if (h !== v && !c[h] && legOf.has(h * N + v)) { const m = legM(u, h) + legM(h, v); if (m <= lim) out.push([m, u, h, v]); }
      if (out.length < 4) for (const h1 of BIGNBR[u]) { if (h1 === v || c[h1]) continue;
        for (const h2 of BIGNBR[v]) { if (h2 === u || h2 === h1 || c[h2] || !legOf.has(h1 * N + h2)) continue;
          const m = legM(u, h1) + legM(h1, h2) + legM(h2, v); if (m <= lim) out.push([m, u, h1, h2, v]); } }
      out.sort((p, q) => p[0] - q[0]); const res = out.slice(0, 6).map(p => p.slice(1));
      cache.set(key, res); return res;
    }
    const cap = new Float64Array(2 * NR);
    const slot = (x, y) => { const k = legOf.get(x * N + y); return 2 * k + (RT[k].s === x ? 0 : 1); };
    function fly(u, v, amt, onBook) {   // book up to amt seats on the best itineraries with room; returns seats booked
      let got = 0;
      for (const p of paths(u, v)) {
        if (amt - got <= 1e-9) break;
        let room = amt - got;
        for (let t = 0; t + 1 < p.length; t++) room = Math.min(room, cap[slot(p[t], p[t + 1])]);
        if (room <= 1e-9) continue;
        for (let t = 0; t + 1 < p.length; t++) cap[slot(p[t], p[t + 1])] -= room;
        got += room; if (onBook) onBook(p, room);
      }
      return got;
    }
    // backup use: which open airports took over from each closed one
    const nearUse = new Map(), hubUse = new Map();
    let todayFlow = new Map();      // per-day backup use for the animated map: key "kind:from:to"
    const credit = (M, x, y, v) => { const key = x * N + y; M.set(key, (M.get(key) || 0) + v);
      const tk = (M === nearUse ? "near:" : "hub:") + x + ":" + y; todayFlow.set(tk, (todayFlow.get(tk) || 0) + v); };
    const wait = Array.from({ length: P + 1 }, () => new Float64Array(nA));
    const tot = { affected: 0, rebook: 0, near: 0, drive: 0, late: 0, quit: 0, lateDays: 0 };
    const recov = new Map(closedIdx.map(x => [x, { i: x, reopenDay: null, clearDay: null, peak: 0, quit: 0 }]));
    const out = [];
    for (let d = 0; d < maxDays; d++) {
      // reopen airports from day C on: all at once, or one per day in the chosen order
      if (d >= C && queue.length) {
        let pick;
        if (!staged) pick = queue.slice();
        else if (o.reopen === "stranded") {        // a controller agent reopens the airport with the most travelers waiting on it
          const cnt = new Map(queue.map(x => [x, 0]));
          for (let age = 1; age <= P; age++) { const w = wait[age]; for (let a = 0; a < nA; a++) if (w[a] > 1e-9) {
            for (const x of [GI[a], GJ[a], G1[a], G2[a]]) if (cnt.has(x)) cnt.set(x, cnt.get(x) + w[a]); } }
          pick = [queue.reduce((b, x) => (cnt.get(x) > cnt.get(b) ? x : b), queue[0])];
        } else pick = [queue[0]];
        for (const x of pick) { c[x] = 0; reopened[x] = 1; reopenDay.set(x, d + 1); recov.get(x).reopenDay = d + 1; }
        queue = queue.filter(x => !pick.includes(x));
      }
      const sig = queue.length ? closedIdx.filter(x => c[x]).join(",") : "";
      if (!caches.has(sig)) caches.set(sig, new Map()); cache = caches.get(sig);
      const anyShut = queue.length > 0;
      for (let k = 0; k < NR; k++) {
        const s = RT[k].s, t = RT[k].d;
        const f = c[s] || c[t] ? 0 : SEATS.f[k] + (reopened[s] || reopened[t] ? o.extra / 100 * SEATS.s[k] : 0);   // airlines add seats after reopening
        cap[2 * k] = f; cap[2 * k + 1] = f;
      }
      todayFlow = new Map();
      const day = { day: d + 1, shut: closedIdx.filter(x => c[x]), open: !anyShut, closedNow: closedIdx.filter(x => c[x]).length, fresh: 0, rebook: 0, near: 0, drive: 0, late: 0, quit: 0, waiting: 0, stuck: new Map() };
      if (anyShut) for (let a = 0; a < nA; a++) {      // new trips today that touch an airport still closed
        const h1 = G1[a], h2 = G2[a];
        if (c[GI[a]] || c[GJ[a]] || (h1 >= 0 && c[h1]) || (h2 >= 0 && c[h2])) { wait[0][a] = GP[a]; day.fresh += GP[a]; }
      }
      tot.affected += day.fresh;
      for (let age = P; age >= 0; age--) {            // those waiting longest book first
        const w = wait[age];
        for (let n = 0; n < nA; n++) {
          const a = order[n]; let x = w[a]; if (x <= 1e-9) continue;
          const i = GI[a], j = GJ[a], h1 = G1[a], h2 = G2[a];
          const endShut = c[i] || c[j], connShut = (h1 >= 0 && c[h1]) || (h2 >= 0 && c[h2]);
          const driveOk = age === 0 && o.plans.drive && canDrive(i, j) && roadMiles(i, j) <= o.driveMax;
          if (!endShut && !connShut) {                 // its airports are open again: fly on the empty seats
            const g = fly(i, j, x); x -= g; day.late += g; tot.lateDays += g * age;
          } else if (!endShut) {                       // connection closed, own airports open
            if (o.plans.rebook) {
              const shutHubs = [h1, h2].filter(h => h >= 0 && c[h]);
              const g = fly(i, j, x, (p, room) => { const alt = p.slice(1, -1);
                shutHubs.forEach(h => alt.length ? alt.forEach(y => credit(hubUse, h, y, room / alt.length)) : credit(hubUse, h, h, room)); });
              x -= g; day.rebook += g;
            }
            if (driveOk) { const g = x * share; x -= g; day.drive += g; }
          } else {                                      // own departure or arrival airport closed
            if (driveOk) { const g = x * share; x -= g; day.drive += g; }
            if (o.plans.near && x > 1e-9) {
              const us = c[i] ? (near.get(i) || []).filter(y => !c[y]).slice(0, 3) : [i];
              const vs = c[j] ? (near.get(j) || []).filter(y => !c[y]).slice(0, 3) : [j];
              for (const u of us) for (const v of vs) {
                if (x <= 1e-9 || u === v) continue;
                const g = fly(u, v, x); if (g <= 0) continue;
                x -= g; day.near += g;
                if (u !== i) credit(nearUse, i, u, g); if (v !== j) credit(nearUse, j, v, g);
              }
            }
          }
          if (!o.plans.wait && (endShut || connShut) && x > 1e-9) { day.quit += x;
            for (const y of new Set([i, j, h1, h2])) if (recov.has(y)) recov.get(y).quit += x; x = 0; }
          w[a] = x;
        }
      }
      const last = wait[P];                             // patience used up: give up
      for (let a = 0; a < nA; a++) if (last[a] > 1e-9) { day.quit += last[a];
        for (const x of new Set([GI[a], GJ[a], G1[a], G2[a]])) if (recov.has(x)) recov.get(x).quit += last[a]; }
      for (let age = P; age > 0; age--) wait[age] = wait[age - 1];
      wait[0] = last; last.fill(0);
      const waitAt = new Map(), dir = new Map();       // dir: per closed airport, travelers waiting to leave it, to reach it, to connect there
      const addDir = (x, k, v) => { if (!recov.has(x)) return; if (!dir.has(x)) dir.set(x, { out: 0, in: 0, via: 0 }); dir.get(x)[k] += v; };
      for (let age = 1; age <= P; age++) { const w = wait[age]; for (let a = 0; a < nA; a++) if (w[a] > 1e-9) {
        day.waiting += w[a]; day.stuck.set(GI[a], (day.stuck.get(GI[a]) || 0) + w[a]);
        addDir(GI[a], "out", w[a]); addDir(GJ[a], "in", w[a]);
        for (const h of new Set([G1[a], G2[a]])) if (h >= 0 && h !== GI[a] && h !== GJ[a]) addDir(h, "via", w[a]);
        for (const x of new Set([GI[a], GJ[a], G1[a], G2[a]])) if (recov.has(x)) waitAt.set(x, (waitAt.get(x) || 0) + w[a]); } }
      day.waitAt = waitAt; day.dir = dir;
      const snap = new Float32Array(nA);                 // travelers still waiting per group, for the clickable map's links
      for (let age = 1; age <= P; age++) { const w = wait[age]; for (let a = 0; a < nA; a++) snap[a] += w[a]; }
      day.snap = snap;
      day.flows = [...todayFlow.entries()].map(([k, v]) => { const [kind, f, t] = k.split(":"); return { kind, from: +f, to: +t, v }; }).filter(f => f.v >= 1);
      for (const r of recov.values()) {
        const v = waitAt.get(r.i) || 0; r.peak = Math.max(r.peak, v);
        if (r.clearDay === null && r.reopenDay !== null && v < 1) r.clearDay = d + 1;
      }
      for (const key of ["rebook", "near", "drive", "late", "quit"]) tot[key] += day[key];
      out.push(day);
      if (!queue.length && day.waiting < 1) break;
    }
    const peak = out.reduce((b, x) => (x.waiting > b.waiting ? x : b), out[0]);
    const rows = (M, kind) => [...M.entries()].map(([key, v]) => ({ from: Math.floor(key / N), to: key % N, v, kind }));
    const backups = [...rows(nearUse, "near"), ...rows(hubUse, "hub")].filter(r => r.v >= 1).sort((p, q) => q.v - p.v);
    return { days: out, groupsOD: { GI, GJ, G1, G2 }, tot, peak, clearDay: out.at(-1).waiting < 1 ? out.at(-1).day : null, groups: nA,
             backups, recovery: [...recov.values()], reopenOrder: [...reopenDay.entries()].sort((p, q) => p[1] - q[1]).map(p => p[0]) };
  }
