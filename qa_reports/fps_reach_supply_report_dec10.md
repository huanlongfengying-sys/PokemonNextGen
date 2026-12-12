# Shared reachability and habitat supply optimization, 2026-12-10

- Production `ecology_local_reach.gd`: one BFS for dry distances and water predecessors, one authoritative height reference per query, synchronous rejected-cell memo; same cardinal order and passability/height/actor constraints. No persistent extra terrain owner.
- `ecology_habitat_owner.gd`: hoist invariant diet and distance; cache water contact classification within the existing catchment search while preserving tie order and live stock/water-quality recheck.
- `ecology_snapshot_cohorts.gd`: defer specialist path search until a candidate exists; reuse the same parent's reachable range across unsuccessful pair venue attempts. No changes to birth probability, budgets, diet, damage or resource stocks.

## Native evidence
- `fps_reach_dec10.log`: 192/192, 96 dry and 96 wet queries, original reference maps and insertion order identical, world snapshot unchanged. Reference 538663 us, shared 370668 us (-31.2%). Native live and dormant ledger, 0/12/24 radius, blocked cells and aquatic actor where available.
- `fps_reach_habitat_dec10.log`: 48 biological steps, 201 habitat events, 30 founder identities retained, restoration succeeds. Exact digest 8251d35445ddee8af67252aa42d19c485a8ebbc49f437fe37fb2da02cad54d1a (same as previous baseline). Habitat processing 1287880 us versus prior 1793960 us.
- `fps_supply_habitat_dec10.log`: final supply revision same digest, 201 events, retention and restore true. 1372706 us; single-run timing noise, no claim that each small optimization separately improved elapsed time.
- `fps_supply_qa_habitat_specialists_dec09.log`: 21/21; `fps_supply_qa_cohort_habitat_dec08.log`: 9/9, actual 72h dormant ecology, 25 births, 10 hatches, 19 deaths, 78 arrivals, 197 unmet-need events, restoration passed. This is not a healthy-population balance certification. `fps_supply_qa_habitat_deadline_dec09.log`: 7/7.
- `fps_research_reach_dec10.log`: before final supply revision, actual GPU short repeat, 149 initial actors, 1000x700, RTX5060 Laptop GL compatibility. Static 42.32 FPS, rotation 23.95 FPS, requested 10x actual 4.85x (prior 4.29x), live FPS 26.45 (prior 27.49), p95 66.93 ms. Other game running on machine, short sample not a controlled performance certification. Stable 60 FPS and sustained 10x remain FAIL. No final whole-game performance repeat after small supply edits.

## Remaining
- Depth mesh rebuilding, GPU projection, batching and solar shadow sync/cache remain blocked by `orbit-low-angle-dec10` exact-file claims. Do not override them. Need full dense 296+ and sustained live test.
- No official save changed, no alternative playable project, no Git push. All production edits and tests are in formal root.
