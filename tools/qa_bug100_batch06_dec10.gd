extends SceneTree
const Session=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const NPC=preload("res://runtime/ecology/ecology_human_npc.gd")
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
func _initialize():call_deferred("run")
func run()->void:
	var w:=Session.create_at_epoch("7,5",0)
	if w==null:quit(2);return
	var a:Dictionary={}
	var target:=Vector2i(-1,-1)
	for y in range(2,w.map_height-2):
		for x in range(2,w.map_width-2):
			var p:=Vector2i(x,y)
			if not w.walkable(p) or not w.walkable(p+Vector2i.RIGHT):continue
			var uid:=w.spawn("HUMAN",p,"MALE",false,[],true)
			if uid=="":continue
			a=w.animals[uid];target=p+Vector2i.RIGHT;break
		if not a.is_empty():break
	if a.is_empty():quit(2);return
	var s:Dictionary=w.snapshot()
	var ledger:=Macro.Ledger.new(s,"7,5")
	a=ledger.animals[a.uid]
	a.hunger=0.0;a.thirst=0.0;a.energy=98.0
	var budgets:Dictionary={a.uid:10}
	ledger.human_move=func(body,p,radius):
		return Macro.strategic_move(s,ledger,[body.uid],body,p,budgets,Macro.Reach.distances(ledger,ledger.pos(body.cell),radius,{}))>0
	var ok:=NPC.move_to(ledger,a,target,25)
	ok=ok and ledger.pos(a.cell)==target and budgets[a.uid]==5 and a.energy<98.0
	print("BUG042 ","PASS" if ok else "FAIL"," radius 25 uses paid dormant movement")
	ledger.human_move=Callable()
	var rejected:=not NPC.move_to(ledger,a,target+Vector2i.RIGHT,25)
	print("REMOTE_BOUNDARY ","PASS" if rejected else "FAIL"," unowned movement rejected")
	quit(0 if ok and rejected else 1)
