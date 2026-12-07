extends SceneTree

func _initialize()->void:call_deferred("run")

func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	game.ecology.SpatialMotion.native_available()
	var rows:=PackedVector3Array([Vector3(0,0,0),Vector3(2,2,4),Vector3(2,2,4),Vector3(100,0,0),Vector3(2,2,4),Vector3(2,2,4)])
	var jobs:=PackedFloat64Array([0,32,0,0,0,100,0.5,1,0.6,1,1,1,0.5,0,0,0,0,0,0])
	var solids:=PackedVector3Array()
	var h:Variant=ClassDB.class_call_static("NextGenMotionNative","spatial_begin",rows)
	var prepared:Variant=ClassDB.class_call_static("NextGenMotionNative","ground_prepare",h,7,jobs,solids)
	var moved:Variant=ClassDB.class_call_static("NextGenMotionNative","ground_run_prepared",h,7)
	var initial:bool=h is int and h>0 and prepared==1 and moved is PackedFloat64Array and moved.size()==7 and moved[0]==1
	prepared=ClassDB.class_call_static("NextGenMotionNative","ground_prepare",h,7,jobs,solids)
	var changed:Variant=ClassDB.class_call_static("NextGenMotionNative","spatial_update",h,0,Vector3(1,0,0),Vector3(2,2,4),Vector3(2,2,4))
	var invalidated:Variant=ClassDB.class_call_static("NextGenMotionNative","ground_run_prepared",h,7)
	var dirty_ok:bool=prepared==1 and changed==1 and invalidated is PackedFloat64Array and invalidated.size()==1 and invalidated[0]==0
	prepared=ClassDB.class_call_static("NextGenMotionNative","ground_prepare",h,7,jobs,solids)
	for i in range(8):ClassDB.class_call_static("NextGenMotionNative","spatial_begin",rows)
	var stale:Variant=ClassDB.class_call_static("NextGenMotionNative","ground_run_prepared",h,7)
	var stale_ok:bool=prepared==1 and stale is PackedFloat64Array and stale.size()==1 and stale[0]==0
	print("NATIVE_GROUND_HANDLES initial=",initial," dirty_invalidation=",dirty_ok," evicted_handle=",stale_ok)
	root.remove_child(game);game.free()
	quit(0 if initial and dirty_ok and stale_ok else 1)
