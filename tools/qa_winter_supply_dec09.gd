extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const M=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
var checks:=0
var fails:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:fails.append(label)
	print("SUPPLY ","PASS " if ok else "FAIL ",label)
func run():
	var w:=S.create_at_epoch("8,5",360*96)
	if w==null:quit(2);return
	var s:Dictionary=w.snapshot()
	var l:=M.Ledger.new(s,"8,5")
	var a:Dictionary={}
	for b in s.animals.values():
		if b.alive and not b.is_egg and M.Profiles.get_profile(b).get("diet","")=="tree":a=b;break
	var tree:Dictionary={}
	var berry:Dictionary={}
	for r in s.resources.values():
		if r.kind=="tree" and r.stock>0 and M.food_row(s,a,r,false,true).get("kind","")=="tree" :tree=r
		if M.Berries.is_plant(r) and M.Berries.wild_food(M.Berries.id_of(r)) and r.environment.health>0:berry=r
		if not tree.is_empty() and not berry.is_empty():break
	ck(not a.is_empty() and not tree.is_empty() and not berry.is_empty(),"real leaf eater, tree and berry shrub fixtures")
	if not tree.is_empty() and not berry.is_empty() and not a.is_empty():
		a.hunger=85.0
		# Controlled stock fixture, not an unforced growth assertion.
		tree.environment.products.fruit=3
		berry.environment.products.fruit=3
		var idx:Dictionary={"pools":{"probe":[berry.id,tree.id]}}
		ck(O.supply_order(s,{"pool":"probe"},idx,a)[0]==tree.id,"primary leaves before ripe berry")
		var n:int=tree.stock;var fruit:int=tree.environment.products.fruit
		ck(M.eat(s,a,{"pool":"probe"},idx,l,"",true) and a.hunger<85 and tree.stock<n and tree.environment.products.fruit==fruit,"finite leaf debit preserves fruit")
		a.hunger=85.0
		var ripe:int=berry.environment.products.fruit
		ck(M.eat(s,a,{},idx,l,berry.id,true) and a.hunger<85 and berry.environment.products.fruit<ripe,"actual ripe berry remains fallback food")
	var ice:=S.create_at_epoch("-5,-4",78*1440*96)
	var uid:=""
	var basin:Dictionary={}
	for r in ice.Entities.Basins.rows(ice):
		if r.environment.water_medium!="fresh" or r.environment.basin_cells.size()<60:continue
		for k in r.environment.basin_cells:
			var p:=ice.pos(ice.water_cells[k])
			if ice.Entities.water_depth(ice,p)<2:continue
			uid=ice.spawn("POLIWAG",p,"MALE",false,[],true)
			if uid!="":basin=r;break
		if uid!="":break
	ice.Climate.freeze_hourly(ice)
	ck(uid!="" and not basin.environment.get("frozen",{}).is_empty(),"natural partially frozen occupied basin")
	if uid!="":
		var ss:Dictionary=ice.snapshot()
		var ll:=M.Ledger.new(ss,"-5,-4")
		var fish:Dictionary=ss.animals[uid]
		fish.thirst=85.0
		var stock:int=ss.resources[basin.id].stock
		ck(M.drink(ss,fish,{"basin":basin.id}, {},ll) and fish.thirst<85 and ss.resources[basin.id].stock<stock,"aquatic resident drinks remaining liquid")
	print("SUPPLY_RESULT ",JSON.stringify({"checks":checks,"fails":fails}))
	quit(0 if fails.is_empty() else 1)
