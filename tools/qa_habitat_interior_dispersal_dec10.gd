extends "res://tools/qa_habitat_migration_dec09.gd"
func run():
	var w:=S.create_at_epoch("7,5",20*96)
	if w==null:quit(2);return
	var s:Dictionary=w.snapshot();var ledger:=C.Ledger.new(s,"7,5")
	var a:Dictionary={};var start:=Vector2i(-1,-1)
	for actor in s.animals.values():
		if not M.portable(ledger,actor) or w.Profiles.aquatic_resident(actor) or actor.attached!="":continue
		for y in range(54,ledger.map_height-54):
			for x in range(54,ledger.map_width-54):
				var q:=Vector2i(x,y)
				if ledger.walkable(q) and C.stage_site(ledger,actor,q,true):
					a=actor;start=q;break
			if start.x>=0:break
		if not a.is_empty():break
	ck(not a.is_empty(),"legal real inland body beyond 49-cell border radius")
	if a.is_empty():quit(1);return
	a.cell=ledger.xy(start);a.erase("rt_position");a.energy=100.0;a.hunger=0.0;a.thirst=0.0
	var uid:String=a.uid;var identity:int=a.personal_id
	ck(not C.migrate(s,ledger,a,20) and a.cell==ledger.xy(start),"healthy resident does not disperse without cause")
	a.hunger=85.0
	ck(S.restore_native("7,5",JSON.parse_string(JSON.stringify(s)))!=null,"inland fixture is canonical before approach")
	ck(not C.migrate(s,ledger,a,1) and a.cell==ledger.xy(start),"insufficient time cannot move inland resident")
	var old_steps:int=s.totals.steps;var before:float=a.energy
	var ok:=C.migrate(s,ledger,a,20)
	var receipts:Array=s.events.filter(func(e):return e.uid==uid and e.kind=="remote_migration_approach")
	ck(ok and not receipts.is_empty(),"real inland shortage starts paid approach")
	if not ok:quit(1);return
	var row:Dictionary=receipts.back().data
	var delta:=M.delta("7,5",row.target)
	ck(Vector2(ledger.pos(a.cell)-start).dot(Vector2(delta))>0.0 and int(row.cells)<=10 and int(s.totals.steps)-old_steps==int(row.cells) and a.energy<before,"paid route moves toward viable regional direction")
	ck(not a.has("region_journey") and not M.ready(ledger,a),"inland approach does not forge transfer admission")
	var restored:=S.restore_native("7,5",JSON.parse_string(JSON.stringify(s)))
	print("INTERIOR_RESTORE ",restored!=null)
	ck(restored!=null and int(restored.snapshot().animals[uid].personal_id)==identity and ledger.pos(restored.snapshot().animals[uid].cell)==ledger.pos(a.cell),"inland journey preserves original identity and canonical restore")
	print("INTERIOR_DISPERSAL ",JSON.stringify({"checks":checks,"failures":failures,"uid":uid,"species":a.species_id,"from":ledger.xy(start),"to":a.cell,"receipt":row}))
	quit(0 if failures.is_empty() else 1)
