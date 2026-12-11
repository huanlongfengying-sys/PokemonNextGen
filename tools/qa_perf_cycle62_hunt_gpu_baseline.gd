extends "res://tools/qa_perf_restore_speed_dec06.gd"

func dispatch(w)->int:
	w.set_meta("exact_landing_search_context",false)
	return super.dispatch(w)
