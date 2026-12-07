extends SceneTree
var failures:Array[String]=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func run()->void:
	var g=load("res://runtime/ecology/ecology_gallery.tscn").instantiate()
	root.add_child(g); await process_frame
	var pooled:Sprite2D=null
	for round_index in range(2):
		g.choose(0,"leaf_pass",2); g.start_actual()
		g.controls.hide(); g.playing=false
		var w=g.lab.world
		var serial:int=w.totals.get("leaf_transfer_serial",0)
		for i in range(40):
			g.advance_visual(0.8)
			if int(w.totals.get("leaf_transfer_serial",0))>serial: break
		check(int(w.totals.get("leaf_transfer_serial",0))>serial,"round "+str(round_index)+" actual leaf receipt")
		# The same model receipt may already complete its animation in the
		# 0.8s tick; retrieve the released sprite or active transfer.
		var fx:Sprite2D=null
		if not g.lab.leaf_transfers.is_empty(): fx=g.lab.leaf_transfers.values()[0].sprite
		elif not g.lab.leaf_transfer_pool.is_empty(): fx=g.lab.leaf_transfer_pool.back()
		check(is_instance_valid(fx),"shared transfer allocated")
		if round_index==0: pooled=fx
		else: check(fx==pooled,"actual second receipt reuses first transfer sprite")
		g.lab.animate_actors(0.65)
		check(g.lab.leaf_transfers.is_empty() and g.lab.leaf_transfer_pool.has(fx) and not fx.visible,"transfer returned hidden to pool")
		check(not g.lab.actors.values().any(func(n):return bool(n.get_meta("leaf_in_transfer",false))),"no stale participant handover state")
	print("LEAF_POOL_QA failed=",failures)
	quit(0 if failures.is_empty() else 1)
