# Building bugfix / 2026-12-10
Only formal production project. Autosave disabled before scene load, memory-only fixtures. No official journal changes.
- Shared Buildings.live checks canonical dictionary identity; used by near, connected, network_stores, storage_bag, control, signal_value, capture_ambient, mechanical_run, storage_hourly, gnaw.
- Belt destinations occupied at phase start cannot receive belt-to-belt stock during that phase, irrespective of processing order. Empty destinations still arbitrate incoming items in deterministic ID order. This is a synchronous one-hop model, not maximum-throughput simultaneous chain displacement.
- Hive, compost and nursery production reuse work_at; same 360-minute interval cannot produce twice. Existing save records lacking this optional producer timestamp remain valid. New producers start at placement timestamp. No new resource system. Direct duplicate fixture verified for compost; other producers covered by normal regression, not separate duplicate tests.
- Native test 30/30 (building_bugfix_dec10.log), composition 107/107, remaining facilities 96/96, components24 130/130 (bugfix_regression_*.log); all exit0, no script errors in these logs. Total 363 assertions, overlapping suites not 363 distinct features.
- Remote Ledger fixture matches native compost and old producer record validator accepts missing timestamp. Canonical restoration verified.
- No new visual changes, GPU run, sustained simulation/performance certification or Git publication.
