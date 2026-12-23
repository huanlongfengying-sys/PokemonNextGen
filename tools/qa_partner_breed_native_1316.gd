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
	var old:=first.duplicate(true);var new:=first.duplicate(true)
	var ox:=C.Ledger.new(old,id);var nx:=C.Ledger.new(new,id)
	ox.set_meta("exact_breed_reach_reuse",false);nx.set_meta("exact_breed_reach_reuse",true)
	var n0:=C.breed(old,ox,id,C.index(old),40);var n1:=C.breed(new,nx,id,C.index(new),40)
	ck(JSON.stringify(old,"",true)==JSON.stringify(new,"",true) and ox.rng.state==nx.rng.state and n0==n1,"same actual reproductive transaction and RNG")
	print("BREED_NATIVE_AB ",JSON.stringify({"checks":checks,"failures":fails,"births":births,"old":n0,"new":n1}))
	quit(0 if fails.is_empty() else 1)
