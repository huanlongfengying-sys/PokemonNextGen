# Performance recovery 2026-12-06

## Implemented
- Region simulation is isolated in one headless Godot child per remote job; pipe I/O is on a worker thread. Original world model, 480-step goal, oldest-lag selection, epoch and prior-snapshot checks preserved. No time credit before completion. Cancellation on travel/restore/exit; synchronous real-simulation fallback on failure or unavailable source-project runtime.
- Length-framed input and GZIP/base64 response; bounded 64 MB, 45 s timeout. Read available pipe bytes rather than seek-based line handling. No independent disk save or formal journal writes.
- V5 native collision candidate: original permits_index remains default. New local-index option disabled by default because measured performance regressed.

## Evidence
- local-exact.log: 3200 mathematical comparisons, 600 fixed steps and complete snapshots identical; 191 admitted, 11562 queries. Local candidate 2223.323 ms vs old 2014.607 ms, not selected.
- stress-hot.log: first 30 steps 635 ms, motor 621 ms; dispatch 1163 ms.
- remote-exact4.log: two actual remote regions advanced to step 480; full snapshots equal synchronous reference, formal envelope valid, no failures. Setup 4385.101 ms total, worker 4743.083 ms, main peak 0.359 ms.
- remote-final-offscreen.log: exit 0, REGIONAL_OFFSCREEN 14 failed=[]; includes formal combined restore and unvisited state retention.
- GPU sync: 0.850432737x, P95 115.55 ms, 640 moves, 3 waves, peak 240, 6 remote commits, 0 failures, debt 183.25249 s.
- GPU async: 2.3994558034x, P95 42.463 ms, 1333 moves, 6 waves, peak 242, 2 remote commits, 0 failures, debt 152.22589 s, setup 6276.767 ms, elapsed 20.004536 s.
- Both GPU gates exit 1: 10x NOT achieved. Region session script changed during paired runs (integer version checking by parallel construction), hence not controlled speedup proof. Remote throughput differs; debt retained, not erased.
- Prior IPC attempts failed on line reading and unsupported zstd dynamic decompression; corrected with byte chunks and GZIP. Logs retained.

## Remaining
- Stable 10x, motor dispatch/step costs, global regional fairness and throughput, multi-day integration.
- One child per job adds startup and memory cost. Windows source runtime verified; export fallback synchronous; no cross-platform or full migration performance certification.
- No formal save altered, no Git publication.
