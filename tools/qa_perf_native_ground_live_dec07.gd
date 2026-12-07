extends "res://tools/qa_perf_restore_speed_dec06.gd"

# The production formal scene and dense admission, with only the opt-in
# native motor candidate enabled. No save or fixture mutation is persisted.
func dispatch(w)->int:
	w.set_meta("native_ground_run",true)
	print("NATIVE_GROUND_LIVE actors=",w.get_meta("native_ground_run_actors",0)," packed_reuses=",w.get_meta("native_ground_packed_reuses",0))
	return super.dispatch(w)
