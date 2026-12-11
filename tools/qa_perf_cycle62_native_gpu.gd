extends "res://tools/qa_perf_native_ground_gpu_cycle42.gd"

func _initialize()->void:
	call_deferred("swap_then_run")

func swap_then_run()->void:
	var old:=GDExtensionManager.unload_extension("res://runtime/native/ecology_motion/ecology_motion.gdextension")
	var loaded:=GDExtensionManager.load_extension("res://.codex-maker/performance-continuous-20261207-024627-213b99/cycle-0062/v15.gdextension") if old==OK else -1
	print("V15_TEST_EXTENSION old=",old," new=",loaded)
	if old!=OK or loaded!=OK:
		quit(1)
		return
	await super.run()
