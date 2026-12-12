# Building closeout / 2026-12-10
Formal project only; autosave disabled before scene instantiation. No official journal edits.
- Corrected asymmetric mechanical edge predecessor lookup; turnout now preserves ratio and accumulated efficiency.
- Rain collector intercepts actual liquid precipitation at shared soil input; snow branch unchanged; no separate rainfall scheduler.
- Sediment flush refuses to debit nonexistent sink stock. Evaporator no longer treated as a lamp.
- Existing formal resource menu exposes counter reset and sediment flush; sensor inspection uses shared condition/measurement.
- Signal lights use existing lamp art and native lighting; alarm uses original local HS_buzzer.ogg and shared viewport/event/audio cache. Particles-disabled audio tested.
- Current GPU screenshot: building_signal_live_closeout_dec10.png. Native GPU 51/51, exit0 (building_controls_gpu_live_dec10.log); earlier screenshot used an unsuitable daylight fixture. Two adjacent signal lights overlap brightly; final visual intensity tuning not applied because caterpie_lab.gd is claimed by terrain-fx-followup-dec10. No foreign claim overridden.
- Mechanical/weather/processing suite 56/56 exit0: building_closeout_second_dec10.log.
- Headless control suite 48/48 exit0: building_controls_closeout_dec10.log (overlaps GPU tests, not independent functionality).
- Sediment/waste suite 13/13 exit0: building_settle_waste_dec10.log; controlled intake through native waste owner, actual release/diffusion, capture, flush, duplicate rejection and canonical restore. Paid poison-carrier scenario not passed: first shoreline geometry unavailable, then configuration and combat admission rejected (building_sediment_closeout_dec10.log and building_sediment_retry_dec10.log); no relaxation of skill requirements.
- Limited-hour fixtures, not long-run performance or autonomous production certification. Compressor remains finite stored mechanical work rather than continuous gas pressure. No Git publish.
