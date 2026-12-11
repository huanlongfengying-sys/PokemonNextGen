extends "res://tools/qa_human_settlement_dec09.gd"
func run()->void:
	var region:="7,5";var w:=Session.create_at_epoch(region,0)
	if w==null:quit(2);return
	var uid:=""
	for y in range(48,90):
		for x in range(48,90):
			var p:=Vector2i(x,y)
			if not w.walkable(p):continue
			uid=w.spawn("HUMAN",p,"MALE",false,[],true)
			if uid!="":break
		if uid!="":break
	ck(uid!="","actual dormant resident")
	if uid=="":result();return
	w.minute=720
	var a:Dictionary=w.animals[uid]
	a.age=2880;a.stage_age=2880;a.hunger=5.0;a.thirst=65.0;a.energy=98.0;a.sleep_pressure=0.0;a.activity="rest"
	supplies(w,a,{"ECO_CANTEEN_FULL":1})
	var state:Dictionary=w.snapshot()
	var out:=Macro.advance(state,Macro.clock(state)+480,region)
	ck(out.get("ok",false),"actual dormant snapshot advances")
	if out.get("ok",false):
		var next:Dictionary=out.snapshot;var bag:Dictionary=next.trainers[NPC.owner(a)].bag
		ck(bag.get("ECO_CANTEEN_FULL",0)==0 and bag.get("ECO_CANTEEN",0)==1 and next.animals[uid].thirst<40 and next.events.any(func(e):return e.kind=="remote_human_reserve" and e.uid==uid),"BUG061 dormant residents use real carried water")
		ck(Session.restore_native(region,JSON.parse_string(JSON.stringify(next)))!=null,"native restore of dormant consumption")
	result()
