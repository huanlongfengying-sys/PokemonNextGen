extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Games=preload("res://runtime/ecology/ecology_games.gd")
const Leisure=preload("res://runtime/ecology/ecology_leisure.gd")
var fails:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: fails.append(label)
	print("PASS " if ok else "FAIL ",label)
func run_game(mode:String,ids:Array)->void:
	var w:=Model.new(); w.setup(); w.minute=420
	for p in w.animals.values(): p.activity="rest"; p.entertainment=100; p.social=100
	var center:=Vector2i(16,16)
	for y in range(8,25):
		for x in range(8,25):
			var c:=Vector2i(x,y)
			if w.walkable(c) and Games.grass_sites(w,c).size()>=4: center=c; break
		if center!=Vector2i(16,16): break
	var a:Dictionary=w.animals[ids[0]]
	for uid in ids:
		var b:Dictionary=w.animals[uid]; b.activity="rest"; b.hunger=5.0; b.thirst=5.0; b.energy=95.0; b.entertainment=45.0; b.social=45.0; b.cell=w.xy(center)
	if not Leisure.start(w,a,mode):
		check(false,mode+" start"); return
	var s:Dictionary=w.activities[a.leisure_id]
	for uid in ids.slice(1):
		var b:Dictionary=w.animals[uid]
		if not Leisure.join(w,s,b,"performer",Leisure.slot_for(w,s,b)):
			check(false,mode+" member joins"); return
	check(Games.configure(w,s),mode+" real venue configured")
	if not s.has("game"): return
	var before:float=a.entertainment
	var result:=Games.tick(w,s)
	check(result=="continue" and a.entertainment==before and a.practice_minutes.is_empty(),mode+" assembling gives no reward")
	var copy:=Model.new()
	check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),mode+" live round restore")
	var legal:=true
	var arrived:=false
	var found_count:=0
	for i in range(36):
		var prev:Dictionary={}
		for uid in ids: prev[uid]=w.pos(w.animals[uid].cell)
		w.minute+=5
		result=Games.tick(w,s)
		for uid in ids:
			if w.distance(prev[uid],w.pos(w.animals[uid].cell))>1: legal=false
		if s.game.phase!="assemble": arrived=true
		if result!="continue": break
	check(arrived and legal,mode+" physical assembly and one-cell movement")
	check(result=="complete",mode+" actual round completed")
	if mode=="hide_seek":
		found_count=s.game.found.size()
		check(found_count==ids.size()-1 and int(s.game.inspections)>=found_count,mode+" all hiders physically discovered")
		check(w.events.any(func(e):return e.kind=="hide_inspected"),mode+" recorded inspected grass")
	elif mode=="race":
		var finished:=true
		for uid in ids:
			var lane:Dictionary=s.game.lanes[uid]
			if lane.finished<0 or lane.step!=5 or w.animals[uid].cell!=lane.path[5]: finished=false
		check(finished,mode+" all participants cross real finish cells")
		check(w.events.any(func(e):return e.kind=="race_finished"),mode+" actual finish times")
	else:
		check(s.game.rounds.size()==ids.size(),mode+" every participant becomes runner")
		check(w.events.filter(func(e):return e.kind=="chase_round").size()==ids.size(),mode+" physical tag or escape receipts")
	check(int(w.totals.leisure_modes.get(mode,0))>0 and a.practice_minutes.get(mode,0)>0,mode+" reward only from actual interaction")
func run()->void:
	run_game("hide_seek",["wild:caterpie:000001","wild:caterpie:000002","wild:caterpie:000003"])
	run_game("race",["wild:caterpie:000001","wild:caterpie:000002","wild:caterpie:000003"])
	run_game("race",["wild:caterpie:000007","wild:caterpie:000008"])
	run_game("chase",["wild:caterpie:000001","wild:caterpie:000002"])
	print("GAMES_QA ",checks," failed=",fails)
	quit(0 if fails.is_empty() else 1)
