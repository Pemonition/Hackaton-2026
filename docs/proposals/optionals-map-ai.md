# Proposal: cheap options for the map and AI-summary optionals

Status: proposal (2026-12-10, one day before Demo Day). Documentation only; nothing here is implemented.
Context: the brief lists three optional extras. The restoration forecast is done (#46, deterministic
median). `docs/ai-usage.md` states SignalX has no AI at runtime and that the map and AI summary were not
built. Audit #33 item 9 says to drop both if there is no time.

## What the code already has

- **No geography.** `Topology` is synthetic: 3 OLTs → 24 PON ports → 192 CTOs → 3,072 customers, plus
  12 fictitious areas (`AREA-01`..`AREA-12`, "Vila Aurora", …). Nodes carry `id`, `type`, `parentId`,
  `areaId`; there are no coordinates.
- **`GET /api/topology`** (`SimulationController`) already returns every node with `parentId`, `areaId`
  and customer count; the simulator view already calls it.
- **Incidents** expose `rootNodeId`/`rootNodeType` and `areaNames` (a display string truncated after 4
  areas, so it cannot be used to map areas reliably).
- **The panel already has a "map" card**: `_NetworkMap` in `frontend/lib/panel/incidents_view.dart` is a
  list of up to 5 incident chips titled "Mapa esquemático da rede" with the subtitle
  "Backbone e distribuição · Vale do Itajaí / SC". The areas are fictitious, so that subtitle overstates
  what exists and should be corrected whatever we decide.

## Option A — schematic area grid (no real geography)

**What the jury sees:** the existing map card becomes a 4×3 grid of the 12 areas. Each tile shows the
area name and customer count and is coloured by the worst active incident touching it (normal /
attention / critical, the legend already exists). Injecting a fault in the simulator turns the affected
tiles red within the detection time; a power outage lights one area, a fiber cut on a PON lights parts of
two areas. That shows visually why a power fault and a fiber fault hit different customer sets.

**Files:** `frontend/lib/panel/incidents_view.dart` only (`_NetworkMap` plus its call site at line ~239,
fetch `/api/topology` once, like `simulator_view.dart` does). Area mapping is done client-side from the
root node: `AREA` → itself; `CTO` → its `areaId`; `PON` → `areaId`s of CTOs with that parent; `OLT` →
CTOs whose PON has that parent. No backend, schema or contract change. Change the subtitle to
"Áreas fictícias · topologia sintética".

**Effort:** 2–3 h including a manual check with each fault type. **Risks:** low. No AI, no secrets,
works offline. Only risk is touching the main screen the day before; keep the current chip list below
the grid as the fallback and revert if anything looks off. `docs/ai-usage.md`: one wording change
("a schematic area map was built; no geographic map").

**Recommendation: GO**, if one person can own it by early afternoon of 2026-12-10 and it is merged
behind a green CI build before the dress rehearsal. Otherwise ship only the subtitle fix (5 minutes).

## Option B — AI incident summary behind an env flag

**What the jury sees:** in the incident detail, a "Resumo" paragraph (cause, root node, areas, customers
affected/restored, elapsed time, estimate). With `SIGNALX_AI_SUMMARY=off` (default) it is a deterministic
Portuguese template built like `Messages.java`; with the flag on and a key present, the backend sends the
same facts to an LLM and returns its text, labelled "gerado por IA".

**Files:** new `incident/IncidentSummarizer.java` (template + optional HTTP call via Spring `RestClient`),
`web/IncidentController.java` (new `summary` field in `IncidentDetail`),
`application.properties` + `docker-compose.yml` (flag and key env vars), `incidents_view.dart` (render the
paragraph and label), `docs/ai-usage.md`, README.

**Effort:** template only 1–2 h; with the LLM path, timeout, fallback and label 4–6 h.
**Risks:**
- *Integrity / disclosure:* contradicts the current "no AI at runtime" statement and the slide built on
  it; must be updated in `docs/ai-usage.md`, the pitch and the hub. Organizers already flagged AI use
  around the challenge text; adding an LLM the day before invites "did the AI detect the outage?"
  questions and dilutes the "deterministic, explainable line by line" message.
- *Secret:* needs an API key on the demo machine / Render, never in the repo (public). A paid key is money (L3).
- *Offline:* the demo runs on Compose, possibly on venue Wi-Fi; the LLM call can be slow or fail, so the
  template fallback is mandatory, which makes the AI part invisible exactly when it fails.
- *Data:* only synthetic node/area names would be sent; still has to be declared.

**Recommendation: NO-GO for the LLM path. Optional GO for the template-only summary** (1–2 h, no AI,
no key, offline-safe) if someone has spare time after Option A; present it honestly as a deterministic
summary. Mention an LLM summary as "next step" in the pitch instead.

## Summary

| Option | Jury value | Effort | Risk to core demo | Decision |
|---|---|---|---|---|
| A. Schematic area grid | High (visual cause → area) | 2–3 h, frontend only | Low | **GO** (time-boxed) |
| B1. Template summary | Medium | 1–2 h | Low | Optional |
| B2. LLM summary behind flag | Low–medium | 4–6 h | Medium–high (disclosure, key, network) | **NO-GO** |

In every case, fix the "Vale do Itajaí / SC" subtitle so the panel does not suggest real geography.
