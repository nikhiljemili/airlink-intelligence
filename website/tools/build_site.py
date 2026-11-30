"""Build website/index.html (v1.9): the v1.6 page with network data from the analysis notebook (src/base_v19.html, made by
make_base.py and make_base_v19.py) + data/seats.json +
the traveler model, animated map and area closures (src/*.js). Usage: python3 tools/build_site.py"""
import re, os
HERE = os.path.dirname(os.path.abspath(__file__)); W = os.path.dirname(HERE)   # website/
P = lambda *a: os.path.join(W, *a)
s = open(P('src', 'base_v19.html'), encoding='utf-8').read()
eng = open(P('src', 'abm_engine.js'), encoding='utf-8').read(); ui = open(P('src', 'abm_ui.js'), encoding='utf-8').read()
def rep(old, new):
    global s
    assert s.count(old) == 1, (old[:70], s.count(old)); s = s.replace(old, new)
rep(".summary{background:var(--surface-2);border-radius:14px;padding:10px 12px;font-weight:700;margin:0 0 12px}",
""".summary{background:var(--surface-2);border-radius:14px;padding:10px 12px;font-weight:700;margin:0 0 12px}
#abmPanel h2{font-size:20px;font-weight:900}
#abmPanel .sub{color:var(--muted);margin:2px 0 12px}
.abmh{font-size:16px;font-weight:900;margin:18px 0 6px}
.abmsettings{display:grid;grid-template-columns:repeat(auto-fit,minmax(230px,1fr));gap:6px 18px;margin:0 0 12px}
.abmset{display:flex;flex-direction:column;font-size:14px}
.abmset b{color:var(--accent)}
.plans{display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:12px;margin:0 0 12px}
.plan{border:2px solid var(--border);border-radius:14px;padding:10px 12px;min-width:0}
.plan h3{font-size:15px;font-weight:900;margin:0 0 6px}
.plan ol{margin:0;padding-left:20px;font-size:14px}
.plan li{margin-bottom:6px}
.tog{display:inline-block;position:relative;width:30px;height:18px;vertical-align:-4px;margin-right:4px}
.tog input{opacity:0;width:0;height:0;position:absolute}
.tog span{position:absolute;inset:0;background:var(--border);border-radius:999px;cursor:pointer;transition:.15s}
.tog span::before{content:"";position:absolute;width:12px;height:12px;left:3px;top:3px;background:#fff;border-radius:50%;transition:.15s}
.tog input:checked+span{background:var(--green)}
.tog input:checked+span::before{transform:translateX(12px)}
.tog input:focus-visible+span{outline:2px solid var(--accent);outline-offset:2px}
.anwrap{display:grid;grid-template-columns:minmax(0,1fr) 260px;border-radius:14px;overflow:hidden;border:2px solid var(--border);background:var(--surface)}
.anmap{min-width:0;background:#A8DCFF;position:relative}
.anmap .mapbar{top:8px;right:8px}
.anmap .mapbar button{width:34px;height:34px;font-size:18px}
#abmAnim{touch-action:none;cursor:grab}
.anfs:fullscreen,.anfs.fs{display:flex;flex-direction:column;background:var(--bg);padding:14px;width:100%;height:100%}
.anfs:-webkit-full-screen{display:flex;flex-direction:column;background:var(--bg);padding:14px;width:100%;height:100%}
.anfs.fs{position:fixed;inset:0;z-index:1000}
.anfs:fullscreen .anwrap,.anfs.fs .anwrap{flex:1;min-height:0}
.anfs:-webkit-full-screen .anwrap{flex:1;min-height:0}
.anfs:fullscreen .anmap,.anfs.fs .anmap{display:flex;align-items:center;justify-content:center}
.anfs:fullscreen #abmAnim,.anfs.fs #abmAnim{width:100%;height:100%}
.anfs:-webkit-full-screen #abmAnim{width:100%;height:100%}
#abmAnim{display:block;width:100%;height:auto}
.anbox{position:relative;font-size:12.5px;line-height:1.5;border-left:2px solid var(--border);min-height:200px}
.aninner{position:absolute;inset:0;overflow:auto;padding:12px}
.anday{font-size:20px;font-weight:900}
.anst{font-weight:800;margin-bottom:4px}
.anst.bad{color:var(--red)}.anst.ok{color:var(--green)}
.anrow{display:flex;align-items:center;gap:6px}
.anrow i{width:10px;height:10px;border-radius:3px;flex:none}
.anrow b{margin-left:auto;padding-left:10px;font-variant-numeric:tabular-nums}
.anflow{stroke-dasharray:6 6;animation:anflow 0.9s linear infinite}
@keyframes anflow{to{stroke-dashoffset:-12}}
@media (prefers-reduced-motion:reduce){.anflow{animation:none}}
.anctl{display:flex;align-items:center;gap:10px;margin:8px 0 4px}
.anctl input{flex:1;accent-color:var(--accent);min-width:0}
.anctl{flex-wrap:wrap}
#abmAnim .anpick{cursor:pointer}
.anhint{color:var(--muted);font-size:12px;margin:8px 0 0}
.ansel{margin-top:10px;padding-top:8px;border-top:2px solid var(--border)}
.anselh{display:flex;align-items:center;gap:6px;font-size:15px}
.anselh b{font-size:17px;font-weight:900}
.anselx{margin-left:auto;border:0;background:transparent;color:inherit;font-size:18px;font-weight:900;cursor:pointer;width:26px;height:26px;border-radius:8px}
.anselx:hover{background:var(--surface-2)}
.anselsub{color:var(--muted);font-size:12px;margin-bottom:4px}
.anselsub .anst{display:inline;margin:0}
.anlist{font-size:12px;font-weight:700;margin-bottom:2px}
.antab{width:100%;border-collapse:collapse;font-size:12px;margin-top:4px;table-layout:fixed}
.antab th:nth-child(1){width:40%}.antab th:nth-child(2){width:24%}
.anh2{font-weight:900;font-size:13px;margin-top:10px}
.antab th{text-align:left;font-size:10.5px;text-transform:uppercase;letter-spacing:.04em;color:var(--muted);padding:3px 4px;border-bottom:2px solid var(--border);position:sticky;top:-12px;background:var(--surface)}
.antab td{padding:3px 4px;border-bottom:1px solid var(--border);vertical-align:top}
.antab .num{text-align:right;font-variant-numeric:tabular-nums;white-space:nowrap}
.antab tr[data-pick]{cursor:pointer}
.antab tr[data-pick]:hover td{background:var(--surface-2)}
.antab .anc{display:block;color:var(--muted);font-weight:600;font-size:11px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.anw{font-weight:700;line-height:1.25;overflow-wrap:anywhere}
.anw.w0,.anw.w1{color:var(--red)}.anw.w2{color:#B45309}.anw.w3{color:var(--muted)}
.anctl .btn:disabled{opacity:.4;cursor:default}
@media (max-width:700px){.anwrap{grid-template-columns:minmax(0,1fr)}.anbox{border-left:0;border-top:2px solid var(--border);min-height:0}.aninner{position:static}}
.area{margin:12px 0 4px;border:2px solid var(--border);border-radius:14px;padding:10px 12px}
.areas{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:8px}
.areaBtn{display:flex;flex-direction:column;align-items:flex-start;text-align:left;border:2px solid var(--border);background:var(--surface);color:var(--text);border-radius:12px;padding:6px 10px;cursor:pointer;font:inherit;min-width:0}
.areaBtn:hover,.areaBtn:focus-visible{border-color:var(--red);outline:none}
.areaBtn .ak{font-size:11px;font-weight:900;text-transform:uppercase;letter-spacing:.05em;color:var(--red)}
.areaBtn b{font-size:14px;line-height:1.25}
.areaBtn small{color:var(--muted);font-size:12px}""")
rep("""      <section class="card panel" id="scenPanel"></section>
    </div>
""", """      <section class="card panel" id="scenPanel"></section>
    </div>

    <section class="card" id="abmPanel"></section>
""")
rep('<script type="application/json" id="states">', '<script type="application/json" id="seats">' + open(P('data', 'seats.json'), encoding='utf-8').read() + '</script>\n<script type="application/json" id="states">')
rep("  // ---------- map geometry ----------", eng + "\n  // ---------- map geometry ----------")
rep("  function addClosure(i) {", ui + open(P('src', 'abm_anim.js'), encoding='utf-8').read() + open(P('src', 'area_ui.js'), encoding='utf-8').read() + "  function addClosure(i) {")
# area closures (storms, quakes) in the disruption simulator
rep("""<div style="margin-top:8px">${closeControl("e.g. ATL or Atlanta")}</div></div>""",
    """<div style="margin-top:8px">${closeControl("e.g. ATL or Atlanta")}</div></div>
        ${areaBlock()}""")
rep("""      wireCloseControl(el); wireCloseAll(el);
      return;""", """      wireCloseControl(el); wireCloseAll(el); wireArea(el);
      return;""")
rep("""${ALL ? "" : `<div style="margin-bottom:12px">${closeControl("Close another airport")}</div>`}""",
    """${ALL ? "" : `<div style="margin-bottom:12px">${closeControl("Close another airport")}${areaBlock()}</div>`}""")
rep("""    wireCloseControl(el); wireCloseAll(el);
  }""", """    wireCloseControl(el); wireCloseAll(el); wireArea(el);
  }""")
rep("  function closuresChanged() { scen = S.closed.length ? scenario(S.closed) : null; update(); }",
    "  function closuresChanged() { scen = S.closed.length ? scenario(S.closed) : null; abmRes = null; abmCmp = null; update(); renderAbmPanel(); syncPlanner(); }")
rep("  drawBase(); update(); renderRank(); renderQ1(); renderQ2(); renderRob();", "  drawBase(); update(); renderAbmPanel(); renderRank(); renderQ1(); renderQ2(); renderRob(); if (!applyLink()) syncPlanner();")
rep("window.__airlink = { S, select, setScope, addClosure, scenario, BY, update, setColorBy };", "window.__airlink = { S, select, setScope, addClosure, scenario, BY, update, setColorBy, abmRun, AB };")
rep("""BTS T-100 checks it
          against official route counts, and the BTS ticket survey (DB1B) supplies the travelers.""", """BTS T-100 checks it
          against official route counts and supplies seats, and the BTS ticket survey (DB1B) supplies the travelers.""")
rep("""<td>A check on the network: 98.9% of our routes (2,851 of 2,883) appear in T-100, and 97.5% of T-100 passengers fly routes we have.</td>""",
"""<td>A check on the network: 98.9% of our routes (2,851 of 2,883) appear in T-100, and 97.5% of T-100 passengers fly routes we have. Its June seats and passengers give the empty seats per route in the traveler model.</td>""")
rep("""            <li>The simulator assumes rerouted travelers find seats; flight capacity is not modeled.</li>""",
"""            <li>The closure counts above assume rerouted travelers find seats; the “How travelers react” model adds seat limits (June 2014 empty seats).</li>""")
rep("""      <p>US domestic nonstop passenger routes · OpenFlights, June 2014 · CAP 6318</p>
    </div>
""", """      <p>US domestic nonstop passenger routes · OpenFlights, June 2014 · CAP 6318</p>
    </div>
    <a class="btn" id="plannerLink" href="planner.html" style="margin-left:auto;text-decoration:none">Trip planner →</a>
""")
rep("""<button class="btn" id="clearClosed">Reopen all airports</button>${ALL ? "" : closeAllBtn()}</div>`;""",
"""<button class="btn" id="clearClosed">Reopen all airports</button>${ALL ? "" : closeAllBtn()}
        ${ALL ? "" : `<a class="btn primary" id="planLink" style="text-decoration:none" href="planner.html?closed=${names.join(",")}">Plan a trip around these closures →</a>`}</div>`;
    syncPlanner();""")
rep("CAP 6318 team project · Version 1.6</footer>", "CAP 6318 team project · Version 1.9</footer>")
open(P('index.html'), 'w', encoding='utf-8', newline='').write(s)
print('built index.html', len(s.encode('utf-8')), 'bytes')
