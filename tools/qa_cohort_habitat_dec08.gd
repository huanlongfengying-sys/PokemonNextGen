extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("HABITAT ","PASS " if ok else "FAIL ",label)
func run():
	var id:="7,5";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	var start:Dictionary=w.snapshot();var ledger:=C.Ledger.new(start,id)
	var subject:Dictionary={};var stock:Dictionary={};var origin:=Vector2i(-1,-1);var target:=Vector2i(-1,-1)
	# Actual fruit/plant resource, actual sector boundary, actual legal stand.
	# Restrict the query to one existing source only to isolate the behavior.
	for a in start.animals.values():
		if a.species_id=="KANGASKHAN":subject=a;break
	if subject.is_empty():quit(2);return
	for r in start.resources.values():
		var f:=C.food_row(start,subject,r,true)
		if f.is_empty() or f.stock<=0:continue
		var p:=C.cell(r.cell)
		for d in [Vector2i(5,0),Vector2i(-5,0),Vector2i(0,5),Vector2i(0,-5)]:
			var q:Vector2i=p+d
			if C.sector(q)==C.sector(p) or not C.stage_site(ledger,subject,q):continue
			if C.sector(p)==C.sector(p+d.sign()):continue
			stock=r;origin=q;target=p;break
		if not stock.is_empty():break
	# Fallback: any actual source and legal stand across a sector edge.
	if stock.is_empty():
		for r in start.resources.values():
			var f:=C.food_row(start,subject,r,true)
			if f.is_empty() or f.stock<=0:continue
			var p:=C.cell(r.cell)
			for d in [Vector2i(5,0),Vector2i(-5,0),Vector2i(0,5),Vector2i(0,-5)]:
				var q:Vector2i=p+d
				if C.sector(q)!=C.sector(p) and C.stage_site(ledger,subject,q):stock=r;origin=q;target=p;break
			if not stock.is_empty():break
	ck(not stock.is_empty(),"existing edible source across real sector boundary")
	if stock.is_empty():quit(1);return
	subject.cell=ledger.xy(origin);subject.erase("rt_position");subject.hunger=65.0;subject.energy=90.0;subject.thirst=0.0
	var query:=C.index(start);query.pools={C.key(C.sector(target))+":":[stock.id]}
	var old_hash:=JSON.stringify(start).sha256_text()
	ck(not C.forage_neighbor(start,ledger,subject,query,2) and JSON.stringify(start).sha256_text()==old_hash,"insufficient elapsed travel time leaves all state unchanged")
	var before:=C.food_row(start,subject,stock,true);var moved:=C.forage_neighbor(start,ledger,subject,query,40)
	var after:=C.food_row(start,subject,stock,true)
	var after_stock:int=after.get("stock",0)
	print("ARRIVAL_DIAG ",JSON.stringify({"source":stock.id,"from":ledger.xy(origin),"to":subject.cell,"stock_before":before.stock,"stock_after":after_stock,"hunger":subject.hunger,"energy":subject.energy}))
	ck(moved and C.cell(subject.cell)!=origin and after_stock<int(before.stock) and subject.hunger<65 and subject.energy<90,"paid reachable arrival and finite cross-sector meal")
	ck(moved and C.stage_site(ledger,subject,C.cell(subject.cell),true),"materialized endpoint legal for original body")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(start)))!=null,"cross-sector state reloads through original native validation")
	var hazard:Dictionary=w.snapshot();var h:Dictionary=hazard.animals[subject.uid];h.hunger=97.0;h.thirst=0.0;h.energy=90.0
	var percent:=C.Vitals.percent(h);var hazard_result:=C.advance(hazard,C.clock(hazard)+480,id)
	ck(hazard_result.get("ok",false) and C.Vitals.percent(hazard_result.snapshot.animals[h.uid])<percent and hazard_result.snapshot.events.any(func(e):return e.kind=="remote_deprivation_damage" and e.uid==h.uid and e.data.ticks==1),"critical hunger applies original five-minute damage, not a skipped tick")
	h.hp=1;h.hp_residual=-0.99;var before_ko:=JSON.stringify(hazard).sha256_text();var ko:=C.advance(hazard,C.clock(hazard)+480,id)
	ck(ko.get("ok",false) and ko.snapshot.animals[h.uid].alive and ko.snapshot.animals[h.uid].hp==0 and ko.snapshot.animals[h.uid].get("ko_danger_since",-1)==5 and JSON.stringify(hazard).sha256_text()==before_ko,"true KO starts native danger timer without mutating source snapshot")
	# Actual untouched regional founders. Run 72 hours or until the first
	# unsupported native event. Report unresolved needs, never suppress them.
	w=S.create_at_epoch(id,0);var s:Dictionary=w.snapshot();var t:=Time.get_ticks_usec();var result:Dictionary={};var arrivals:=0;var unmet:=0;var max_hunger:=0.0;var max_thirst:=0.0;var restored:=true
	for i in range(108):
		var old:int=s.minute;result=C.advance(s,C.clock(s)+3840,id)
		if not result.get("ok",false):break
		s=result.snapshot
		for e in s.events:
			if e.minute<=old:continue
			if e.kind=="remote_habitat_arrival":arrivals+=1
			if e.kind=="remote_unmet_need":unmet+=1
		for a in s.animals.values():
			if a.alive and not a.is_egg:max_hunger=maxf(max_hunger,a.hunger);max_thirst=maxf(max_thirst,a.thirst)
		if s.minute%1440==0:
			restored=restored and S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null
			print("DAY ",JSON.stringify({"minute":s.minute,"births":s.totals.births,"hatches":s.totals.hatches,"deaths":s.totals.deaths,"arrivals":arrivals,"unmet":unmet,"restore":restored}))
	ck(s.minute>=1440 and restored,"at least one entire natural day and native restoration")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,"final long-run native restoration")
	print("HABITAT_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"minute":s.minute,"boundary":result.get("reason",""),"detail":result if not result.get("ok",false) else {},"births":s.totals.births,"hatches":s.totals.hatches,"deaths":s.totals.deaths,"arrivals":arrivals,"unmet":unmet,"max_hunger":max_hunger,"max_thirst":max_thirst,"wall_ms":float(Time.get_ticks_usec()-t)/1000.0}))
	quit(0 if failures.is_empty() else 1)
