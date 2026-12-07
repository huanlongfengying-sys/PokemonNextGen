extends SceneTree
const Cases=[["eat_leaf",0,"leaf_eaten","FoodLeaf"],["nectar",2,"nectar_eaten","MouthContact"],["drink",0,"water_drunk","MouthContact"],["eat_seed",3,"seed_eaten","FoodLeaf"],["eat_seed",4,"seed_eaten","FoodLeaf"],["eat_seed",5,"seed_eaten","FoodLeaf"],["eat_seed",6,"seed_eaten","FoodLeaf"],["eat_seed",7,"seed_eaten","FoodLeaf"]]
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func run()->void:
	var g=load("res://runtime/ecology/ecology_gallery.tscn").instantiate(); root.add_child(g)
	await process_frame
	g.controls.hide()
	for case in Cases:
		g.choose(case[1],case[0],1); g.start_actual()
		# Continuous travel uses the real 480-step biology clock. Accelerate
		# the isolated replay, not the resource decision or receipt.
		g.playback=4.0 if g.lab.world.realtime_combat_enabled else 1.0
		var w=g.lab.world; var uid:String=g.preview_ids[0]
		var a:Dictionary=w.animals[uid]; var node:Node2D=g.lab.actors[uid]
		var before:int=w.totals.get(case[2],0)
		var limit:=Time.get_ticks_msec()+15000
		while int(w.totals.get(case[2],0))==before and Time.get_ticks_msec()<limit: await process_frame
		check(int(w.totals.get(case[2],0))>before and a.activity==case[0],case[0]+" actual resource acquisition "+a.species_id)
		g.playback=1.0
		g.actual=false
		var receipt:Dictionary=node.get_meta("food_receipt",{})
		check(receipt.get("kind","")==case[0] and receipt.get("uid","")==uid and receipt.get("data",{}).get("amount",0)>0,case[0]+" authoritative renderer receipt")
		var sheet:=Image.create_empty(1440,640,false,Image.FORMAT_RGBA8)
		var visible:=false; var stages:Dictionary={}; var committed:int=w.totals.get(case[2],0)
		for i in range(6):
			await create_timer(0.12).timeout
			visible=visible or node.get_node(case[3]).visible
			stages[str(node.get_meta("phase"))]=true
			if DisplayServer.get_name()!="headless":
				await RenderingServer.frame_post_draw
				var im:=root.get_texture().get_image(); im.resize(480,320,Image.INTERPOLATE_NEAREST)
				sheet.blit_rect(im,Rect2i(0,0,480,320),Vector2i(i%3*480,i/3*320))
		check(visible and stages.size()>=2,case[0]+" visible object during actual body sequence")
		check(int(w.totals.get(case[2],0))==committed,case[0]+" visual playback cannot consume additional stock")
		if DisplayServer.get_name()!="headless": check(sheet.save_png(ProjectSettings.globalize_path("res://.motion-unification/visual040_feeding_"+str(case[0])+"_"+a.species_id+".png"))==OK,case[0]+" actual time-sampled GPU frames")
		g.interrupt_preview(); await process_frame
		check(not node.get_node(case[3]).visible,case[0]+" interruption clears food effect")
	print("FEEDING_VISUAL_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
