# ai-patterns-visualizer — Spec & Architecture Doc

## 1. Purpose

A companion viewer for the Enterprise AI Practices Playbook (`noelo/ai-patterns`). The upstream site is a single long-form card list with text search; this visualizer adds **navigation** — seeing how 35 practices cluster, which ones bridge islands, and where one's area or tech stack creates gravity. The primary view is a **dynamic network** (force layout that reagitates on interaction); a secondary **table** provides linear scan, sort, and density. Both share the same filter state so they teach each other.

## 2. Goals / Non-Goals

### Goals
- Toggleable multiple views over identical data (network primary, table secondary).
- Dynamic graph that "moves as I click" — not a static hairball. Clicking should reheat the physics so the focused neighborhood visibly coheres.
- Works locally with one command and deploys trivially to GitHub Pages (static, no build).
- Respects the upstream repo as submodule (single source of truth for content).

### Non-Goals (v1)
- Authoring / editing practices inside the visualizer.
- User accounts, persistence, analytics.
- Custom edge editing or layout annotation.
- Replacing the upstream card UI — this is a navigator, not a rewrite.

## 3. Audience

Playbook readers deciding where to start, how practices couple, and which ones are hubs. Consulting teams onboarding to the 35. Anyone who wants the "at-a-glance dependency map" the card list can't give.

## 4. Data Model

### 4.1 Source

`ai-patterns/data/practices.json` (submodule `noelo/ai-patterns.git`, `data/` folder). Version 1, single array under `practices`. Upstream enforces on load:
- `practices` non-empty.
- Every `relatedId` points at an existing `id`.

### 4.2 Record Shape

```json
{
  "id": 1,
  "area": "Data",
  "title": "Gather and process customer feedback",
  "technology": "MLflow, observability, EvalHub",
  "solution": "AI Incubator",
  "solutionarea": "Agentic Ops",
  "relatedId": 2,
  "relatedTitle": "Evaluations are production foundations",
  "description": "…",
  "details_link": ""  // or e.g. "details/30-multi-tenancy.html" for #30
}
```

| Field | Type | Notes |
|-------|------|-------|
| `id` | int | 1–35, displayed zero-padded (`01`–`35`) |
| `area` | enum | `Data`/`Hardware`/`Model`/`Platform`/`Security` |
| `title` | string | Used as node label |
| `technology` | CSV string | Comma-separated tech tokens; the raw edge derivation input |
| `solution` / `solutionarea` | string | Consulting packaging; `solutionarea` drives one edge mode |
| `relatedId` / `relatedTitle` | int / string | Single author-declared edge per record (not all reciprocal) |
| `description` | string | Full card body; shown in drawer + table subtitle |
| `details_link` | string | `""` or path like `details/30-multi-tenancy.html`; drawer renders as `ai-patterns/details/<value>` (relative, no `../`) so it resolves to `/ai-patterns-visualizer/ai-patterns/...` on Pages (CI publishes it into `docs/ai-patterns/`) and to `docs/ai-patterns/...` locally. |

### 4.3 Distributions (35 records)

- Areas: Data 8, Platform 8, Security 8, Model 6, Hardware 5.
- Solution areas: Enterprise AI Platform 10, AI Inference at Scale 7, AI Model Factory 6, Agentic Ops 4, AI Application & Agent Factory 4, AI Safety and Governance 4.

## 5. Graph Derivations

All live in `buildGraph(practices, mode)` — called on load and on every edge-mode switch, rebuilding the D3 simulation.

### 5.1 Edge Modes

Controlled by the `#edgeMode` `<select>`; default is `combined`.

| Mode | Edges | Components | Meaning |
|------|-------|------------|---------|
| `related` | 24 | 12 islands (`[3,4,3,2,2,4,3,3,2,4,2,3]`) | Only author `relatedId` links (deduped). Truthful but fragmented — the upstream intent map. |
| `tech` | 83 | 2 (`[31,4]`) | Shared-technology cliques (see 5.2). Tooling gravity — MLflow/LLM-D/KFP clusters. |
| `combined` | 92 | 2 (`[31,4]`) | Union of `related` + `tech` (pair-deduped: 24 + 83 − 15 overlap; `related` wins styling). **Default.** Renders like the reference screenshot (hub-and-spoke with peripheral fans). Hardware island `9-12-20-30` stays separate — legitimately no shared tech. |
| `solutionarea` | 99 | ~6 | Clique per `solutionarea` value. Consulting-packaging view. Dense; mostly useful for auditing solution grouping. |

`related` edges use heavier link force (`distance:54 strength:0.45`) than `tech`/`solutionarea` (`distance:34 strength:0.06`) so author intent is more load-bearing than co-occurrence.

### 5.2 Technology Overlap Derivation

```js
normalizeTechToken(raw) {
  k = raw.trim().toLowerCase();
  return TECH_SYNONYMS[k] ?? k;
}
// group practice ids by normalized token; emit complete subgraph per token
```

Synonym table (the remaining near-misses after lowercasing — original data has casing variance):

| Raw variants | Folded to |
|--------------|----------|
| `Prompt registries` / `prompt registries` | `prompt registry` |
| `Garak red teaming` | `garak` |
| `Models as a Service` | `maas` |

`MaaS`/`Models as a Service` appears both in `technology` and `solution` — only `technology` tokens are derived; `solution`-level "MaaS solution" / "Models as a Service solution" variance is intentionally not folded (different field, not part of tech-edge derivation).

### 5.3 Node Size (Degree Encoding)

`degree` is tallied from the *currently active* edge set so size answers "how connected here." D3 mutates `link.source/target` from numeric ids to node-object refs when `forceLink` initializes, so the tally unwraps refs correctly:

```js
const s = l.source.id ?? l.source, t = l.target.id ?? l.target;
```

(An earlier bug did not unwrap, so every node collapsed to base radius `5.5`; fixed at `26bada8` + verified in-browser.)

Radius: `r = 5.5 + min(7, log2(deg+1) * 3.2)` → ~8.7px for deg 1 up to ~12.5px for deg ≥6.

### 5.4 Force Configuration

```
forceLink(id:d.id, dist/strength by kind)
forceManyBody(-220)
forceCenter(W/2, H/2)
forceCollide(radiusOf(d)+6)
forceX(W/2, 0.04) / forceY(H/2, 0.04)
alphaDecay 0.022  (reheat sets alpha 0.9)
```

## 6. Interaction Design

### 6.1 Network

- **Hover** → floating tooltip + hint bar shows `#NN · Area — Title` (glow on hover/selected).
- **Click node** → `selectNode(id, {reheat:true})`: pins as `selectedId`, `highlightNeighborhood()` dims non-neighbors (via `neighborsOf()` on current links), reheats simulation so neighbors gravitate; drawer opens.
- **Click same node again** → toggles `pinned` (affects drag-end pinning).
- **Double-click node** → `centerOn(id)` pans/zooms the viewport to the node (uses `d3.zoomTransform` + `transition`).
- **Drag** → sets `fx/fy` during drag; on end releases pin unless this is the selected+pinned node.
- **Wheel / drag canvas** → D3 zoom (0.35–4x).
- **Controls:** Reset (clear selection + reset zoom + reheat), Reheat (re-agitate layout), Labels toggle (`auto`→`on`→`off`). `auto` shows only hubs (deg≥4) plus selected-neighborhood; `on`/`off` show all/none.

### 6.2 Filters (shared)

- **Search** input — live `input` event, case-insensitive substring across `title|technology|solution|solutionarea|description|area`.
- **Area chips** — `All` + 5 areas, colored by `COL` map (`textOn()` picks chip text color for contrast).
- **Legend** dots mirror `COL`.

Filtering dims filtered-out nodes in the graph (`filteredIds()` set) and hides non-matching table rows. Edge recomputation is not triggered by filtering (edges stay derived from the full dataset; only visibility dims).

### 6.3 Table

- Columns: `#`, Title (+ 120-char description preview), Area badge, Technology, Solution, Solution area, Related link.
- Headers clickable to sort by that key (toggles dir on same-key click; `id`/`relatedId` numeric, others lexicographic).
- Row click → `selectNode(id, {center:true, reheat:true})` — switches into network focus for that practice.
- Selected row gets `tr.hl` highlight.

### 6.4 Drawer (reading pane)

Right panel in network view. Shows area pill, title, full `description`, Technology/Solution kv pairs, Related link (jumpable → `selectNode(relatedId)`), detail link if `details_link` non-empty (resolves to `ai-patterns/<details_link>` relative to `docs/`, no `../`), plus Pin/Center/"Open in table" actions.

## 7. Visual Design

- **Theme:** Ink/charcoal/red palette matching upstream Red Hat visual language. Thin borders (`--line`), sticky header. Network (2) uses a dark canvas (`#0d0f14` → `#080a0f`) with glow/hulls/glassmorphism; Network (3) uses Sigma WebGL with the same dark gradient.
- **Area colors:** Data `#0066cc` (blue), Hardware `#c58a00` (amber), Model `#6753ac` (purple), Platform `#3a9d5d` (green), Security `#c9190b` (red). Used for node fill, chip accent, drawer kicker, table badge dots.
- **Links:** `tech` thin light gray, `related` slightly heavier gray; dimmed neighbors via `.dim {opacity:.12}`, focused links via `.hl`.
- **Labels:** 10px with white halo (`paint-order:stroke`), dim with nodes, auto-culling logic.
- **Responsive:** Below 900px the graph and drawer stack vertically; graph height drops to 520px.

## 8. Architecture

### 8.1 Files

Single static site. No build. Two renderers share the same data contract and `buildGraph()` (pair-deduped union for `combined` → 92). `docs/index.html` is Network (2) canvas + D3; `docs/network3.html` is Network (3) Sigma 4 + Graphology + FA2 via `esm.sh` (FA2 has no UMD, hence ESM).

#### Renderer generations

- Network (1): SVG + D3 (retired, git history at `d797476^`).
- Network (2): Canvas + DPR + glow/curves/hulls (default, `docs/index.html`, probe `window.__n2expose`/`__n2ready`).
- Network (3): Sigma 4 WebGL + Graphology + FA2 via `esm.sh` (opt-in at `docs/network3.html`, probe `window.__n3graph`/`__n3ready`, `order 35 / size 92`).

```
docs/index.html structure:
  <head>  — title/meta, <style>, D3 CDN
  <body>
    sticky header    — brand + view toggle (Network (1)/Table)
    hero             — "Multiple views, one dataset" + explainer
    controls-wrap    — search + edge-mode select + area chips
    meta bar         — "Showing N of 35" + legend + hint
    <main>
      #view-network  — graph-wrap (SVG) + drawer aside
      #view-table    — filterable sortable table
    <script>         — all JS
```

```js
<script> globals:
  COL, TECH_SYNONYMS               — constants
  raw, filtered, activeArea,       — app state
  query, edgeMode, sortKey/Dir,
  selectedId, pinned, showLabels,
  sim, nodes, links, g/zoomLayer,   — D3 runtime
  linkSel/nodeSel/labelSel
  $, esc, textOn, normalizeTech*, buildGraph
  filteredIds, applyFilters, renderMeta/Filters/Table/Drawer
  neighborsOf, selectNode, highlightNeighborhood
  radiusOf, reheat, centerOn, refreshGraphDim/Labels
  initGraph, installGraph, switchView, loadData → .then(wire)
```

### 8.2 Data Loading

`loadData()` tries four URLs (to stay compatible with serving from repo root or `docs/`):

1. `./data/practices.json` (Pages canonical)
2. `../ai-patterns/data/practices.json` (repo-root dev)
3. `../data/practices.json`
4. `./ai-patterns/data/practices.json`

First `ok` + `has .practices` wins. Failure renders a retry message. `file://` URLs are intentionally unsupported (browsers block `fetch` on local files).

- **GitHub Pages:** `docs/` is the Pages root. Push to `main` runs `.github/workflows/pages.yml`: checkout with `submodules:true` → copy `practices.json` + `details`+`assets` into `docs/ai-patterns/` (so detail links resolve to `/ai-patterns-visualizer/ai-patterns/...`) → `configure-pages@v5` (`enablement:true` so first enable is automatic) → artifact upload of `docs/` → deploy. Repo Settings → Pages → **Source: GitHub Actions** must be enabled. Detail pages reference assets via relative paths; CI copies `assets/` alongside `details/` for the same reason. Drawer links use `ai-patterns/<details_link>` (no `../`) so they resolve correctly from both `docs/` (Pages, where the live URL is `/ai-patterns-visualizer/`) and repo-root serving.
- **Local:** `python3 -m http.server --directory docs 8000` (or any static server). `./scripts/sync-data.sh` keeps `docs/data/practices.json`, `docs/ai-patterns/details|assets`, and `.nojekyll` in sync with the submodule. A root `data/` copy is also written as a dev convenience for alternate serving roots (e.g. repo-root `python3 -m http.server 8000`); it is gitignored and not read by the Pages artifact.
## 9. What / Why

| Decision | Why |
|----------|-----|
| Single HTML file, no build | Upstream ships the same way; zero tooling tax for contributors; easy to diff. |
| D3 force, not a static layout library | Meets "moves dynamically as I click" — reheat + drag + zoom are native behaviors. |
| Edge mode dropdown over hidden derivation | Transparency: the viewer is an interpretation (especially `tech` overlap); user picks which truth they want. |
| Tech edges from normalized CSV tokens | Upstream authored `technology` as a listing, not a graph; we infer it cheaply rather than maintaining a second curated list. |
| `combined` default | `related` alone is 12 fragments (lonely islands); combined yields the referential screenshot's hub-and-spoke. |
| Views share filters | Toggling between geometric and linear scan over the *same* subset keeps mental context. |
| Submodule + gitignored copies | Upstream is the single source of truth; Pages needs files in `docs/`; sync script closes the gap idempotently. |

## 10. Known Gaps / Next Steps

- **Labels busy at default zoom** — center clusters collide; auto-culling helps but a force-directed label pass or collision radius tune would improve legibility.
- **`aria-selected`** — N2/N3 now use `setAttribute('aria-selected', …)` correctly; verified fixed.
- **Search is substring only** — no stemming/fuzzy; long descriptions produce false-positive-ish hits.
- **`details_link` only on #30** — drawer detail affordance appears once in 35; easy to miss as a feature.
- **Edge derivation is heuristic** — tech token synonyms are hand-maintained (3 rules); adding many more risks over-folding distinct tools. A future move could replace it with an explicit `relatedIds: number[]` in the JSON once upstream wants true graph authoring.
- **Combined was 107 pre-2026-12** — kind-keyed `buildGraph` emitted 107 edges (15 parallel pairs with both `related` + `tech`); now pair-deduped to 92 with `related` winning styling (both renderers fixed).
- **Canvas labels** — N2 canvas-drawn, N3 Sigma-rendered; culling may differ from old SVG `paint-order:stroke` halo — monitor small viewports.

## 11. How to Extend

- **New areas / colors:** add to `COL` map; chips + nodes + legend update automatically.
- **New edge strategy:** add a case in `buildGraph()` and an `<option>` in the select; wire `edgeMode` → installGraph.
- **New table columns:** add a `<th data-k="…">` header and render cell; sorting keys route through `sortKey/sortDir` already.
- **Search fields:** extend the `hay` join in `applyFilters()`.
