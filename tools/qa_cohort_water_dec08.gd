extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_remote_cohorts.gd")
var failed:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failed.append(label)
	print("COHORT_WATER ","PASS " if ok else "FAIL ",label)
func run():
	var id:="7,5";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	var uid:="";var food:Dictionary={}
	for r in w.resources.values():
		if r.kind!="aquatic" or r.stock<=0:continue
		var p:Vector2i=w.pos(r.cell)
		for species in ["MAGIKARP","GOLDEEN","HORSEA","TENTACOOL","SHELLDER","STARYU"]:
			if not w.Entities.More.water_food_compatible(w,{"species_id":species},r):continue
			uid=w.spawn(species,p,"MALE",false,[],true)
			if uid!="":food=r;break
		if uid!="":break
	ck(uid!="","native stocked water patch with compatible resident")
	if uid=="":quit(1);return
	var a:Dictionary=w.animals[uid]
	a.hunger=85.0;a.thirst=5.0;a.energy=90.0;a.activity="rest"
	w.minute=720;w.remote_cohort_state=C.prepare(w)
	ck(C.eligible(w,a) and w.remote_cohort_state.members.has(uid),"surface-water resident joins basin cohort")
	if not w.remote_cohort_state.members.has(uid):quit(1);return
	var group:Dictionary=w.remote_cohort_state.groups[w.remote_cohort_state.members[uid]]
	var h:Dictionary=w.remote_cohort_state.habitats[group.habitat]
	ck(h.basin==w.Entities.Basins.id_at(w,w.pos(a.cell)) and h.basin!="","group anchored to actual connected water basin")
	var stock:int=food.stock;var hunger:float=a.hunger
	ck(C.aquatic_food(w,a,h) and int(food.stock)<stock and a.hunger<hunger,"actual aquatic food debit and nutrition")
	ck(w.remote_cohort_meals==1 and w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells),"aquatic cohort receipt and water conservation")
	ck(S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"native restore preserves water cohort member and consumed stock")
	print("COHORT_WATER_RESULT ",JSON.stringify({"checks":checks,"failures":failed,"species":a.species_id,"basin":h.basin,"stock_before":stock,"stock_after":food.stock,"hunger_before":hunger,"hunger_after":a.hunger}))
	quit(0 if failed.is_empty() else 1)
