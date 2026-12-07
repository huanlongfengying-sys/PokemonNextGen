extends "res://tools/qa_perf_restore_speed_dec06.gd"

func dispatch(w)->int:
	w.set_meta("detailed_perf",true)
	return super.dispatch(w)
