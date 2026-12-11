extends "res://tools/qa_perf_restore_speed_dec06.gd"
func dispatch(w)->int:
	w.set_meta("local_cohort_policy",true)
	w.set_meta("remote_cohort_enabled",true)
	w.set_meta("lod_event_queue",true)
	return super.dispatch(w)
