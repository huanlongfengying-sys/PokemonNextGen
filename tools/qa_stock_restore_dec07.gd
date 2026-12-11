extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
const Reach=preload("res://runtime/ecology/ecology_local_reach.gd")
var failures:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	if not ok:failures.append(label)
	print("STOCK_RESTORE ","PASS " if ok else "FAIL ",label)
func count_species(w,id:String)->int:
	return w.animals.values().filter(func(a):return a.alive and a.species_id==id).size()
func habitats(w,species:String)->Array:
	var wet:bool=w.Profiles.aquatic_resident({"species_id":species});var sites:Array=[]
	for r in w.resources.values():
		if r.stock<=0:continue
		var p:Vector2i=w.pos(r.cell)
		if wet:
			if r.kind!="aquatic" or not w.Entities.More.water_food_compatible(w,{"species_id":species},r):continue
			if not w.Entities.liquid_at(w,p):continue
			sites.append(p)
		elif r.kind=="tree":
			for q in w.available_cells(r,false):
				if w.walkable(q):sites.append(q);break
	return sites
func stock(w,species:String,n:int)->Array:
	var sites:=habitats(w,species);var added:Array=[];var occupied:Array=[]
	for a in w.animals.values():
		if a.alive and a.species_id==species:occupied.append(w.pos(a.cell))
	for i in range(n):
		# Farthest-first allocation across actual food patches, no stock grant.
		var ranked:Array=[]
		for p in sites:
			var d:=99999
			for q in occupied:d=mini(d,w.distance(p,q))
			ranked.append({"p":p,"score":d})
		ranked.sort_custom(func(a,b):return a.score>b.score if a.score!=b.score else w.key(a.p)<w.key(b.p))
		var uid:=""
		for site in ranked.slice(0,60):
			uid=w.spawn(species,site.p,"FEMALE" if i%2==0 else "MALE",false,[],true)
			if uid!="":break
		if uid=="":break
		var a:Dictionary=w.animals[uid];w.Reproduction.initialize_founder(a)
		occupied.append(w.pos(a.cell));added.append(uid)
		w.event("founder_stocked",uid,{"species":species,"reason":"authorized_food_web_restock_20261207"})
	return added
func restore_partners(w)->Dictionary:
	var groups:Dictionary={};var archive:Dictionary={}
	for a in w.animals.values():
		if not w.PopulationLimit.wild(a) or a.is_egg:continue
		var k:String=w.PopulationLimit.family(w,a)
		if not groups.has(k):groups[k]=[]
		groups[k].append(a)
	for a in w.population_retired.values():
		if not w.PopulationLimit.wild(a) or a.is_egg or a.species_id in w.KantoTrialMap.RETIRED_SPECIES:continue
		var k:String=w.PopulationLimit.family(w,a)
		if not archive.has(k):archive[k]=[]
		archive[k].append(a)
	var chosen:Array=[];var missing:Array=[];var compatible:=0
	for k in groups:
		if groups[k].size()!=1:continue
		var a:Dictionary=groups[k][0];var candidates:Array=archive.get(k,[])
		candidates.sort_custom(func(x,y):
			var sx:float=1000000.0*int(w.KantoRules.pair_supported(w.kanto_catalog,a,x))-float(w.distance(w.pos(a.cell),w.pos(x.cell)))+w.Vitals.percent(x)*0.01
			var sy:float=1000000.0*int(w.KantoRules.pair_supported(w.kanto_catalog,a,y))-float(w.distance(w.pos(a.cell),w.pos(y.cell)))+w.Vitals.percent(y)*0.01
			return sx>sy if sx!=sy else x.uid<y.uid)
		if candidates.is_empty():missing.append(k);continue
		chosen.append(candidates[0].uid);compatible+=int(w.KantoRules.pair_supported(w.kanto_catalog,a,candidates[0]))
	var result:Dictionary=w.PopulationLimit.reactivate(w,chosen,false)
	result.merge({"chosen":chosen,"missing":missing,"compatible":compatible},true);return result
func run()->void:
	var store:=Store.new(Store.FORMAL_PATH);var rows:=store.candidates()
	if rows.is_empty():quit(2);return
	var src:Dictionary=rows[0];var old:Dictionary=src.state;var meta:Dictionary=old.regional_world;var id:String=meta.active
	if "--commit-stock-dec07" in OS.get_cmdline_user_args() and (src.revision!=915 or id!="3,3"):
		print("STOCK_RESTORE expected revision 915 / region 3,3; refusing duplicate or stale commit");quit(3);return
	var derived:Dictionary={}
	if not S.validate_envelope(meta,old.ecology,derived):print("STOCK_RESTORE source invalid");quit(2);return
	var w=derived.model;var before:Dictionary=w.snapshot();var old_count:int=w.animals.values().filter(func(a):return a.alive).size()
	var orig_c:=count_species(w,"CATERPIE");var orig_m:=count_species(w,"MAGIKARP")
	var archive_before:int=w.population_retired.size()
	var components:Array=w.Entities.Basins.components(w,w.water_cells)
	var sizes:Array=components.map(func(c):return c.size())
	var dormant_audit:Array=[]
	for rid in meta.dormant:
		var saved:Variant=S.decode(meta.dormant[rid]);var probe:=S.model(rid)
		if not saved is Dictionary:continue
		var groups:Array=probe.Entities.Basins.components(probe,saved.water_cells)
		dormant_audit.append({"id":rid,"components":groups.size(),"area":saved.water_cells.size(),"fresh":saved.resources.values().filter(func(r):return r.kind=="water" and r.environment.get("water_medium")=="fresh").size(),"marine":saved.resources.values().filter(func(r):return r.kind=="water" and r.environment.get("water_medium")=="marine").size()})
	print("STOCK_BASE ",JSON.stringify({"revision":src.revision,"region":id,"minute":w.minute,"alive":old_count,"archived":archive_before,"caterpie":orig_c,"magikarp":orig_m,"water_sizes":sizes,"dormant":dormant_audit}))
	# All edits are detached. Preserve old body locations and progress.
	var rest:=restore_partners(w)
	ck(rest.ok,"native archival reactivation");if not rest.ok:print(rest);quit(1);return
	var after_restore_c:=count_species(w,"CATERPIE");var after_restore_m:=count_species(w,"MAGIKARP")
	var worms:=stock(w,"CATERPIE",30);var fish:=stock(w,"MAGIKARP",30)
	ck(worms.size()==30 and fish.size()==30,"exactly thirty extra Caterpie and thirty extra Magikarp")
	ck(count_species(w,"CATERPIE")==after_restore_c+30 and count_species(w,"MAGIKARP")==after_restore_m+30,"actual living species counts")
	ck(w.population_retired.size()==archive_before-int(rest.restored),"archived identities moved, not copied or deleted")
	ck(w.animals.values().filter(func(a):return a.alive).size()==old_count+int(rest.restored)+60,"exact active population change")
	var keep:=true
	for uid in before.animals:
		if not w.animals.has(uid) or JSON.stringify(w.animals[uid])!=JSON.stringify(before.animals[uid]):keep=false;break
	ck(keep,"every original active individual unchanged")
	ck(JSON.stringify(before.resources)==JSON.stringify(w.resources) and before.water_cells==w.water_cells and before.minute==w.minute,"no resource grants or clock advancement")
	ck(w.Entities.Basins.valid(w,w.resources,w.water_cells,true) and w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"canonical water ownership and conserved water")
	var total_routes:=0;var widest:=0;var unreachable:=0
	for uid in fish:
		var a:Dictionary=w.animals[uid];var here:Vector2i=w.pos(a.cell)
		var routes:=Reach.water_routes(w,here,{},w.water_cells.size(),a)
		widest=maxi(widest,routes.size());total_routes+=routes.size()
		if routes.size()!=w.water_cells.size():unreachable+=1
	ck(components.size()==1 and unreachable==0,"all thirty stocked fish share the actual liquid-connected lake network")
	var candidate:Dictionary=old.duplicate();candidate.ecology=w.snapshot()
	var valid:=S.validate_envelope(meta,candidate.ecology)
	ck(valid,"full native regional envelope restores with new owners")
	print("STOCK_CANDIDATE ",JSON.stringify({"failures":failures,"restore":rest,"caterpie":count_species(w,"CATERPIE"),"magikarp":count_species(w,"MAGIKARP"),"living":w.animals.values().filter(func(a):return a.alive).size(),"archive":w.population_retired.size(),"route_cells":widest,"mean_reachable":float(total_routes)/30.0,"unreachable":unreachable,"minute":w.minute}))
	if not failures.is_empty():quit(1);return
	if "--commit-stock-dec07" not in OS.get_cmdline_user_args():quit(0);return
	# Compare the real revision immediately before commit. Never overwrite a
	# concurrent session. Preserve both original byte streams before writing.
	var current:=store.candidates()
	if current.is_empty() or current[0].revision!=src.revision:print("STOCK_RESTORE revision changed; no commit");quit(3);return
	var backups:=store.preserve_originals()
	if not backups.ok:print("STOCK_RESTORE backup failed");quit(3);return
	store.adopt(src)
	if not store.commit(candidate):print("STOCK_RESTORE commit failed");quit(3);return
	var reread:=store.candidates()
	ck(reread[0].revision==src.revision+1 and S.validate_envelope(reread[0].state.regional_world,reread[0].state.ecology),"committed journal reread and fully validated")
	print("STOCK_COMMIT revision=",reread[0].revision," backups=",backups.files.size())
	quit(0 if failures.is_empty() else 1)
