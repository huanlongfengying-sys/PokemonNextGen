# Core rebuild 2026-12-06

Status: PARTIAL. Real 10x acceptance FAILED. No alternate save, no fake timing, no user save writes.

## Integrated changes
- Scoped active motion queue with combat participant and dirty-event merging; conservative fallback for complex interactions. Queue still reconstructed across frame boundaries, not a permanent native registration service.
- Idle skill timer spans: decrement actual cooldowns over elapsed fixed steps; stop at biology boundaries.
- V6 GDExtension: native contiguous swept candidate query for ground and air carriers, original narrow phase and semantic gates retained. Native ordered multi-step ground integration, commits exact completed prefix only, with fallback at interaction/collision/grid/arrival boundaries. Ground span remains disabled by default: stress comparison did not demonstrate global advantage.
- Reused original GAS BTInstance with transient guard and eligibility callables; derived receipt-kind index over authoritative event ring, not a second ledger.
- Bounded VM checkpoints for default world-space samples, exact consumed trace prefix required; shared original interpreter, not a native VM. Nondefault/local paths retain original interpreter.

## Acceptance
Logs: .motion-unification/core-rebuild-dec06/
- integrated.log exit 0, dependency fingerprints identical: 296 paid cooldown fixtures, 120 steps, 67.505 -> 1.818 ms; 32 ground admissions, 80 steps, 27 native span steps / 848 actor steps, 223.333 -> 194.705 ms; 188 concurrent legal movement admissions, 360 steps, scans 360 -> 12, 348 combat merges, 2992.417 -> 2714.701 ms. Complete snapshot equivalence.
- carrier2.log: 1440 ground/air checks exact, 355 positive, 4327.975 -> 317.512 ms.
- framework.log: 1500 selection comparisons exact, 771 nonempty; 409.744 -> 230.019 ms; 1060 event index comparisons exact. Scoped selection fixture, not full paid-chain regression.
- vm.log: 1080 exact comparisons, 1068 checkpoint hits, 32016 repeated interpretation ticks avoided, 150.065 -> 68.179 ms; includes mutated history.
- high-0.log default span off: actual 2.129934x, P95 40.8 ms, 296 animals, peak 240 motors, 1329 admissions, debt 157.694 s. Exit 1.
- high-1.log span on: actual 2.052169x, P95 43.614 ms, 5078 native actor steps, debt 157.074 s. Exit 1. Dependency fingerprint changed (ecology_trainer_ball_flight.gd external edit); not a controlled causal comparison. Keep span off by default.
- final-gpu.log after VM patch: 25.001486 s, 296 animals, 1402 frames, actual 3.565788x, P95 35.921 ms, P99 61.054 ms, max 158.311 ms, 2 frames >100 ms, none >500 ms, debt 161.32063 s, 6 remote commits / 0 failures. Exit 1. Short sample, no separate before/after fingerprint, not proof of long-run stability or controlled comparison with previous round.

## Remaining
Permanent cross-frame active registration, fully event-driven AI, comprehensive native motion and skill execution (not just broadphase/checkpoints), parallel regional scheduler, active map migration/startup validation, 48-region long-duration acceptance, and sustained real 10x with ordinary movement/combat/biology. Existing regional worker remains single persistent worker. Do not mark these complete. No new donor library imported; reused existing native kernel and GAS framework, actual RimWorld scheduling patterns studied. No Git commit/push in this turn.
