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
func group_supply(s:Dictionary,l:C.Ledger,a:Dictionary,minutes:int)->bool:
	var idx:=C.index(s);var sector:=C.key(C.sector(C.cell(a.cell)))
	var pool:=C.specialist_pool(s,l,a,idx,{"sector":sector})
	return C.specialist_allocate(s,l,a,pool,minutes)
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
		ck(group_supply(s,l,a,40) and a.hunger<80 and int(s.totals.get("mineral_eaten",0))>old,"coarse mineral debit and nutrition")
		var hash:=JSON.stringify(s).sha256_text()
		ck(not group_supply(s,l,a,40) and JSON.stringify(s).sha256_text()==hash,"same minute duplicate denied")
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
		ck(group_supply(s,l,a,40) and a.hunger<80 and int(s.totals.get("ambient_charge_sink",0))>sink,"charge consumed through native sink")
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
		var ok:=group_supply(s,l,a,40)
		print("GHOST_DIAG ",JSON.stringify({"ok":ok,"predator":a.cell,"prey":b.cell,"diet":C.Profiles.get_profile(a).diet,"hunger":a.hunger,"energy":b.energy,"activity":b.activity,"ready":C.Special.ready(l,a),"events":s.events.slice(-3)}))
		ck(ok and b.energy==82.0 and b.activity=="wake" and a.hunger<80,"ghost actual finite eight-unit transfer")
		ck(S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,"ghost transaction restores")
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
		var taken:=group_supply(s,l,b,40);var left:=0
		for soil in s.soil.values():left+=int(soil.get("waste_units",0))
		ck(taken and b.hunger<80 and stock-left==int(s.totals.get("residue_ingested",0))-old and stock>left,sp+" exact residue-to-nutrition debit")
		ck(S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,sp+" residue ledger native restore")
	w=S.create_at_epoch(id,720*96)
	var root:Dictionary={}
	for k in w.soil:
		var q:=C.Caves.point(k)
		if int(w.soil[k].fertility)<2 or int(w.soil[k].moisture)<2 or not w.walkable(q) or w.resources.get(w.resource_at(q),{}).get("kind","")=="tree":continue
		var uid:=w.spawn("EXEGGCUTE",q,"MALE",false,[],true)
		if uid!="":root=w.animals[uid];break
	ck(not root.is_empty(),"real rooted cluster on fertile existing soil")
	if not root.is_empty():
		condition(root);root.thirst=55.0
		var o=load("res://runtime/ecology/ecology_habitat_owner.gd")
		w.set_meta("habitat_owner_enabled",true);w.set_meta("lod_motion_focus",Vector2i(-1,-1));o.admit(w)
		var before:int=w.totals.get("root_nutrients",0)
		for i in range(4):w.tick()
		ck(w.habitat_records.has(root.uid) and int(w.totals.get("root_nutrients",0))>before and root.hunger<80,"formal live habitat clock owns finite root intake")
		ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"root intake restores")
	print("DOMAIN_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
