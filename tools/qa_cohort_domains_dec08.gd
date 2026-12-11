extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("DOMAIN ","PASS " if ok else "FAIL ",label)
func nearby(w,sp:String,p:Vector2i,gender:String)->Dictionary:
	for d in [Vector2i.ZERO]+Array(w.DIRS):
		var q:Vector2i=p+d
		if not w.walkable(q):continue
		var uid:String=w.spawn(sp,q,gender,false,[],true)
		if uid!="":return w.animals[uid]
	return {}
func condition(a:Dictionary):
	a.hunger=80.0;a.energy=95.0;a.thirst=5.0;a.activity="rest"
func run():
	var id:="8,3";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	var miner:Dictionary={}
	for r in w.resources.values():
		if r.kind not in ["ore","rock"] or w.Materials.source_stock(w,r,"stone")<=0:continue
		miner=nearby(w,"GEODUDE",w.pos(r.cell),"MALE")
		if not miner.is_empty():break
	ck(not miner.is_empty(),"native finite mineral source and real miner")
	if not miner.is_empty():
		condition(miner);var s:Dictionary=w.snapshot();var l:=C.Ledger.new(s,id);var a:Dictionary=s.animals[miner.uid];var old:int=s.totals.get("mineral_eaten",0)
		ck(C.special_supply(s,l,a,40) and a.hunger<80 and int(s.totals.get("mineral_eaten",0))>old,"coarse mineral debit and nutrition")
		var hash:=JSON.stringify(s).sha256_text()
		ck(not C.special_supply(s,l,a,40) and JSON.stringify(s).sha256_text()==hash,"same minute duplicate denied")
		ck(S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,"mineral transaction restores natively")
	# Native scheduled storm creates the only charge source.
	w=S.create_at_epoch(id,0);w.minute=preload("res://runtime/ecology/ecology_climate.gd").storm_minute(w);w.AmbientTransport.storm(w)
	var actor:Dictionary={}
	for k in w.ambient_energy:
		if w.AmbientTransport.node_amount(w,k,"charge")<8:continue
		actor=nearby(w,"MAGNEMITE",w.AmbientTransport.point(k),"GENDERLESS")
		if not actor.is_empty():break
	ck(not actor.is_empty(),"actual storm charge and electric feeder")
	if not actor.is_empty():
		condition(actor);var s:Dictionary=w.snapshot();var l:=C.Ledger.new(s,id);var a:Dictionary=s.animals[actor.uid];var sink:int=s.totals.get("ambient_charge_sink",0)
		ck(C.special_supply(s,l,a,40) and a.hunger<80 and int(s.totals.get("ambient_charge_sink",0))>sink,"charge consumed through native sink")
		ck(S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,"charge and energy mastery restore")
	# Sleep-energy transfer: an actual sleeping body and finite reserve.
	id="7,5";w=S.create_at_epoch(id,0);var prey:Dictionary={};var ghost:Dictionary={}
	for b in w.animals.values().duplicate():
		if b.is_egg or not b.alive or b.hp<=0 or b.attached!="" or C.Profiles.aquatic_resident(b) or C.Profiles.get_profile(b).diet=="life_energy" or float(C.Space.volume(b).x)>10:continue
		ghost=nearby(w,"GASTLY",w.pos(b.cell),"FEMALE")
		if not ghost.is_empty():prey=b;break
	ck(not ghost.is_empty(),"native ghost and sleeping prey placement")
	if not ghost.is_empty():
		condition(ghost);prey.activity="sleep";prey.energy=90.0
		var s:Dictionary=w.snapshot();var l:=C.Ledger.new(s,id);var a:Dictionary=s.animals[ghost.uid];var b:Dictionary=s.animals[prey.uid]
		var ok:=C.special_supply(s,l,a,40)
		print("GHOST_DIAG ",JSON.stringify({"ok":ok,"predator":a.cell,"prey":b.cell,"diet":C.Profiles.get_profile(a).diet,"hunger":a.hunger,"energy":b.energy,"activity":b.activity,"ready":C.Special.ready(l,a),"events":s.events.slice(-3)}))
		ck(ok and b.energy==82.0 and b.activity=="wake" and a.hunger<80,"ghost actual finite eight-unit transfer")
		ck(S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,"ghost transaction restores")
	# Existing native burrow. Arrange only mature parent state and their
	# valid positions inside its nursery for an isolated reproduction test.
	w=S.create_at_epoch(id,0);var cave:Dictionary={}
	for c in w.caves.values():
		if c.kind=="burrow":cave=c;break
	var parents:Array=[]
	if not cave.is_empty():
		for gender in ["FEMALE","MALE"]:
			var a:=nearby(w,"RATTATA",w.pos(cave.portals[0].surface),gender)
			if a.is_empty():break
			a.age=28800;a.stage_age=28800;a.hunger=2.0;a.thirst=2.0;a.energy=98.0;a.sleep_pressure=0.0;a.stress=0.0;a.activity="rest"
			parents.append(a)
	ck(parents.size()==2,"actual burrow and native parents")
	if parents.size()==2:
		var s:Dictionary=w.snapshot();var l:=C.Ledger.new(s,id);var places:Array=[]
		for k in cave.tiles:
			var q:=C.Caves.point(k)
			if cave.tiles[k].room!="nursery":continue
			for d in l.DIRS:
				var p:Vector2i=q+d
				if C.Caves.tile(cave,p).get("room","")!="nursery":continue
				if C.Caves.floor_clear(cave,parents[0],Vector2(q)*32.0) and C.Caves.floor_clear(cave,parents[1],Vector2(p)*32.0):places=[q,p];break
			if not places.is_empty():break
		ck(places.size()==2,"adjacent nursery sites fit real bodies")
		if places.size()==2:
			for i in range(2):
				var a:Dictionary=s.animals[parents[i].uid];a.cell=cave.portals[0].surface.duplicate();a.erase("rt_position");a.underground={"cave":cave.id,"cell":l.xy(places[i]),"entry":0,"since":0,"intent":"shelter"};a.burrow_home=cave.id
				var b:Dictionary=parents[1-i];a.relationships[b.uid]={"affinity":100,"trust":100,"contact_minutes":300,"last_contact":0}
			s.minute=360;l.minute=360
			var source:=s.duplicate(true);var born:=0
			for roll in range(8):
				s=source.duplicate(true);l=C.Ledger.new(s,id)
				for skip in range(roll):l.rng.randf()
				born=C.breed_special(s,l,id,C.index(s),{},40);s.rng_state=str(l.rng.state)
				if born>0:break
			ck(born>0,"special rodent courtship and genuine nursery clutch")
			ck(born>0 and S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,"rodent clutch native restore")
			print("RODENT_DIAG ",JSON.stringify({"born":born,"cave":cave.id,"events":s.events.slice(-5)}))
	# Real ingested plant stock becomes residue via the original owner.
	# Both feeders compete for separate copies of the same finite source.
	for sp in ["GRIMER","KOFFING"]:
		w=S.create_at_epoch(id,0);var donor:Dictionary={};var consumer:Dictionary={};var source_id:=""
		for a in w.animals.values().duplicate():
			if a.is_egg or not a.alive or C.Profiles.aquatic_resident(a) or a.attached!="" or a.has("underground"):continue
			for r in w.resources.values():
				if w.distance(w.pos(a.cell),w.pos(r.cell))>12:continue
				var f:=C.food_row({"rng_seed":w.rng.seed},a,r)
				if f.get("stock",0)<20 or f.get("kind","") not in ["tree","grass","seed","fruit"]:continue
				consumer=nearby(w,sp,w.pos(a.cell),"FEMALE")
				if not consumer.is_empty():donor=a;source_id=r.id;break
			if not donor.is_empty():break
		ck(not consumer.is_empty(),sp+" original food source and donor")
		if consumer.is_empty():continue
		condition(consumer);donor.hunger=95.0;donor.activity="rest"
		var s:Dictionary=w.snapshot();var l:=C.Ledger.new(s,id);var a:Dictionary=s.animals[donor.uid];var b:Dictionary=s.animals[consumer.uid]
		var fed:=C.eat(s,a,{},C.index(s),l,source_id)
		var deposited:=C.Waste.deposit(l,a,true);var old:int=s.totals.get("residue_ingested",0)
		var stock:int=0
		for soil in s.soil.values():stock+=int(soil.get("waste_units",0))
		ck(fed and deposited and stock>=1000,sp+" actual finite food-derived residue")
		var taken:=C.special_supply(s,l,b,40);var left:=0
		for soil in s.soil.values():left+=int(soil.get("waste_units",0))
		ck(taken and b.hunger<80 and stock-left==int(s.totals.get("residue_ingested",0))-old and stock>left,sp+" exact residue-to-nutrition debit")
		ck(S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,sp+" residue ledger native restore")
	print("DOMAIN_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
