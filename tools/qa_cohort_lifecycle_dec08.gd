extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
var checks:=0
var fails:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:fails.append(label)
	print("LIFECYCLE ","PASS " if ok else "FAIL ",label)
func parent(w,species:String,q:Vector2i,gender:String)->Dictionary:
	var uid:String=w.spawn(species,q,gender,false,[],true)
	if uid=="":return {}
	var a:Dictionary=w.animals[uid];a.age=28800;a.stage_age=28800;a.energy=98.0;a.hunger=2.0;a.thirst=2.0;a.sleep_pressure=0.0;a.stress=0.0;a.nectar_eaten=1000;a.activity="rest"
	return a
func run():
	var id:="7,5";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	# Use an actual stocked habitat and native admission. Only the two
	# parents' condition/familiarity is arranged in this memory fixture.
	var q:=Vector2i(-1,-1);var species:=""
	for sp in ["BUTTERFREE","ODDISH","BULBASAUR","TANGELA"]:
		var child:String=w.KantoRules.offspring_supported(w.kanto_catalog,{"species_id":sp,"gender":"FEMALE","is_egg":false},{"species_id":sp,"gender":"MALE","is_egg":false})
		if child=="" or not w.RegionalGeneration.capacity_report(w,child).room:continue
		for r in w.resources.values():
			if r.kind!="grass" or r.stock<=0:continue
			var p:=w.pos(r.cell)
			if C.sector(p)!=C.sector(p+Vector2i.RIGHT):continue
			if [p,p+Vector2i.RIGHT,p+Vector2i.DOWN,p+Vector2i.ONE].all(func(t):return w.walkable(t) and w.SpatialMotion.player_clear(w,t,t)):
				q=p;species=sp;break
		if species!="":break
	ck(species!="","native stock admits candidate species and stocked venue")
	if species=="":quit(1);return
	var a:=parent(w,species,q,"FEMALE");var b:=parent(w,species,q+Vector2i.RIGHT,"MALE")
	ck(not a.is_empty() and not b.is_empty(),"two legal native parents")
	if a.is_empty() or b.is_empty():quit(1);return
	a.relationships[b.uid]={"affinity":100,"trust":100,"contact_minutes":300,"last_contact":0};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	var s:Dictionary=w.snapshot();s.minute=360;var births:=0
	var first:Dictionary=s.duplicate(true)
	for j in range(5):
		s=first.duplicate(true);var ledger:=C.Ledger.new(s,id)
		for k in range(j):ledger.rng.randf()
		births=C.breed(s,ledger,id,C.index(s),40);s.rng_state=str(ledger.rng.state)
		if births>0:break
	var eggs:Array=s.animals.values().filter(func(e):return e.is_egg and a.uid in e.parents and b.uid in e.parents)
	print("BIRTH_DIAG ",JSON.stringify({"species":species,"parents":[a.uid,b.uid],"births":births,"eggs":eggs.size(),"events":s.events.filter(func(e):return e.kind in ["breeding_attempt","clutch_laid","egg_laid"]).slice(-12)}))
	ck(eggs.size()>0 and births>=eggs.size(),"cohort conception produces actual eggs")
	if eggs.is_empty():quit(1);return
	ck(eggs.all(func(e):return e.birth_aptitude.size()==4 and e.moves.is_empty() and e.ev.values().all(func(v):return v==0)),"native inherited aptitudes, no acquired EV")
	ck(S.Atlas.valid_namespace(id,s) and S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,"birth snapshot native namespace and restore")
	var egg:Dictionary=eggs[0];var uid:String=egg.uid;var identity:int=egg.personal_id
	var ledger:=C.Ledger.new(s,id);egg.stage_age=C.Reproduction.incubation(egg)-5;egg.age=egg.stage_age
	ck(not C.hatch(ledger,egg) and egg.is_egg,"no premature hatch")
	egg.stage_age+=5;egg.age+=5;ledger.minute+=5;s.minute=ledger.minute
	ck(C.hatch(ledger,egg) and not egg.is_egg and egg.uid==uid and egg.personal_id==identity,"native timed hatch preserves identity")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,"hatched snapshot native restore")
	# Real cave portal and seep source; no mineral or water injection.
	id="8,3";w=S.create_at_epoch(id,0)
	var cave:Dictionary={};var actor:Dictionary={}
	for c in w.caves.values():
		if c.kind!="mountain" or not c.get("mountain_expansion_v2",false):continue
		w.Caves.seep(w,c)
		if int(c.get("seep_stock",0))<=0:continue
		var at:=w.pos(c.portals[0].surface);var aid:String=w.spawn("GEODUDE",at,"MALE",false,[],true)
		if aid!="" and w.Caves.enter(w,w.animals[aid],c.id,0):cave=c;actor=w.animals[aid];break
	ck(not actor.is_empty(),"native underground resident and finite seep")
	if actor.is_empty():quit(1);return
	actor.hunger=30.0;actor.thirst=45.0;actor.energy=90.0
	s=w.snapshot();var old:int=cave.seep_stock;var old_water:int=s.totals.water_drunk
	var r:=C.advance(s,C.clock(s)+3840,id)
	print("CAVE_DIAG ",JSON.stringify({"ok":r.get("ok",false),"reason":r.get("reason",""),"old_stock":old,"drinks":r.get("drinks",0)}))
	ck(r.get("ok",false),"stationary cave resident no longer forces native world restoration")
	if r.get("ok",false):
		var out:Dictionary=r.snapshot;var after:Dictionary=out.animals[actor.uid]
		ck(after.underground.cave==cave.id and after.thirst<45.0 and out.totals.water_drunk>old_water and int(out.caves[cave.id].seep_stock)<old,"actual cave seep intake and location conserved")
		ck(S.restore_native(id,JSON.parse_string(JSON.stringify(out)))!=null,"cave snapshot native restore")
		var miner:Dictionary=out.animals[actor.uid];miner.hunger=45.0;miner.thirst=0.0;miner.energy=95.0
		var initial_mineral:int=out.caves[cave.id].mineral_consumed;var mined:=false
		for j in range(5):
			var next:=C.advance(out,C.clock(out)+3840,id)
			if not next.get("ok",false):print("MINE_BOUNDARY ",next.reason);break
			out=next.snapshot
			if int(out.caves[cave.id].mineral_consumed)>initial_mineral:mined=true;break
		ck(mined,"independent cave mining produces and consumes finite mineral")
		var mc:Dictionary=out.caves[cave.id];var left:=0
		for t in mc.tiles.values():left+=int(t.get("mineral",0))
		ck(int(mc.mineral_generated)==left+int(mc.mineral_consumed) and S.restore_native(id,JSON.parse_string(JSON.stringify(out)))!=null,"excavation mineral mass conserved and reloads")
		print("MINE_RESULT ",JSON.stringify({"generated":mc.mineral_generated,"consumed":mc.mineral_consumed,"left":left,"minute":out.minute}))
	# Unmodified native founders, not the deliberately conditioned breeding pair.
	id="7,5";w=S.create_at_epoch(id,0);s=w.snapshot();var wall:=Time.get_ticks_usec()
	var boundary:="";var n:=0
	for j in range(36):
		var next:=C.advance(s,C.clock(s)+3840,id)
		if not next.get("ok",false):boundary=next.reason;print("NATURAL_REMOTE_BOUNDARY ",JSON.stringify(next));break
		s=next.snapshot;n+=1
		print("NATURAL_REMOTE_STEP ",s.minute," births=",s.totals.births," hatches=",s.totals.hatches," deaths=",s.totals.deaths)
	ck(n>=9 and S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,"unmodified founders progress beyond original breeding boundary and reload")
	print("NATURAL_REMOTE_RESULT ",JSON.stringify({"minutes":s.minute,"boundary":boundary,"births":s.totals.births,"hatches":s.totals.hatches,"deaths":s.totals.deaths,"wall_ms":float(Time.get_ticks_usec()-wall)/1000.0}))
	# Exercise the native due-date owners at midnight on a valid fresh snapshot.
	var daily:Dictionary=w.snapshot();daily.minute=1435
	var day:=C.advance(daily,C.clock(daily)+480,id)
	ck(day.get("ok",false) and day.snapshot.minute==1440 and int(day.snapshot.totals.get("soil_rain",0))>int(daily.totals.get("soil_rain",0)),"daily structural events and rainfall use native resources")
	if day.get("ok",false):ck(S.restore_native(id,JSON.parse_string(JSON.stringify(day.snapshot)))!=null,"midnight resource and cave snapshot restores")
	print("LIFECYCLE_RESULT ",JSON.stringify({"checks":checks,"failures":fails,"births":births}))
	quit(0 if fails.is_empty() else 1)
