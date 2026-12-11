extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Store=preload("res://runtime/realtime_save.gd")
const C=preload("res://runtime/ecology/ecology_water_channels.gd")
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
const T=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
const R=preload("res://runtime/ecology/ecology_local_reach.gd")
var failures:Array=[]
var checks:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures.append(label)
	print("CROSS_RIVER ","PASS " if ok else "FAIL ",label)
func state_at(s:Dictionary,id:String)->Dictionary:
	return s.ecology if s.regional_world.active==id else S.decode(s.regional_world.dormant[id])
func mouth(w,d:Vector2i)->Vector2i:
	return C.boundary(w,d,C.border_fraction(str(w.get_meta("region_id")),d))
func run()->void:
	var rows:=Store.new(Store.FORMAL_PATH).candidates()
	if rows.is_empty():quit(2);return
	var s:Dictionary=rows[0].state;var ids:Array=s.regional_world.dormant.keys();ids.append(s.regional_world.active)
	var known:=S.known_ids(s.ecology,s.regional_world.dormant)
	var external:Array=[]
	for id in ids:
		var w:=S.model(id)
		for d in w.DIRS:
			var peer:=S.Atlas.neighbor(id,d)
			if C.border_fraction(id,d)>=0 and not peer in ids:external.append({"id":id,"peer":peer,"d":d})
	for e in external:
		var dest:=S.create(e.peer,480,0)
		ck(dest!=null,"normal on-demand creation "+e.peer)
		if dest==null:continue
		var p:=mouth(dest,-e.d)
		var fresh:=dest.Entities.Basins.rows(dest).filter(func(r):return r.environment.water_medium=="fresh").size()
		ck(fresh==1 and dest.Entities.liquid_at(dest,p) and dest.Entities.Basins.medium(dest,p)=="fresh","generated matching connected freshwater "+e.peer+" from "+e.id)
		ck(dest.Entities.Basins.conserved(dest,dest.resources,dest.animals,dest.caves,dest.totals,dest.water_cells),"generated water conserved "+e.peer)
		for d in dest.DIRS:
			if C.border_fraction(e.peer,d)<0:continue
			ck(dest.Entities.liquid_at(dest,mouth(dest,d)) and dest.Entities.Basins.medium(dest,mouth(dest,d))=="fresh","all planned generated outlets "+e.peer+" "+str(d))
		dest=null;await process_frame
	# Use the actual newly repaired scarce-water connection, not a toy map.
	var from:="2,0";var to:="3,0";var d:=Vector2i.RIGHT
	var source:=S.restore_native(from,state_at(s,from),known)
	var dest:=S.restore_native(to,state_at(s,to),known)
	if source==null or dest==null:quit(2);return
	# Align an isolated fixture to a shared clock by actual native steps;
	# no live journal writes. Do not advance unrelated regions.
	while S.clock(dest)<S.clock(source):
		var steps:=mini(240,S.clock(source)-S.clock(dest))
		dest.advance_realtime(float(steps)*dest.Motor.DT,0,steps)
		await process_frame
	var initial_source:=source.snapshot();var initial_dest:=dest.snapshot()
	var species:Array=[]
	for id in source.Profiles.FAMILY:
		var profile:Dictionary=source.Profiles.FAMILY[id]
		if profile.get("body")=="aquatic" and "fresh" in profile.get("water_tolerance",[]) and profile.get("life_stage")=="adult" and not id in source.KantoTrialMap.RETIRED_SPECIES:species.append(id)
	for id in species:
		for size in [0.0,1.0]:
			var label:String=id+" size="+str(size)
			source=S.restore_native(from,initial_source,known);dest=S.restore_native(to,initial_dest,known)
			var probe:Dictionary={"uid":"qa_cross","species_id":id,"is_egg":false,"size_value":size,"attached":""}
			var boundary:=mouth(source,d);var goal:=M.edge_cell(source,probe,d,boundary.y);var start:=goal-d
			var uid:String=source.spawn(id,start,"MALE",false,[],false) if source.Entities.liquid_at(source,start) else ""
			if uid=="":ck(false,"legal physical departure fixture "+label+" start="+str(start)+" goal="+str(goal));continue
			var a:Dictionary=source.animals[uid];a.size_value=size;source.motion_grid.clear();a.hunger=50.0;a.energy=95.0;a.thirst=10.0
			var chosen:=M.choose(source,a)
			if chosen.get("to")!=to:ck(false,"native planner finds matching river mouth "+label+" "+str(chosen));continue
			a.region_journey=chosen
			var before:float=a.energy
			var ok:bool=M.tick(source,a)
			for i in range(360):
				if M.ready(source,a):break
				source.advance_realtime(source.Motor.DT)
				dest.advance_realtime(dest.Motor.DT)
				if not source.FoodSearch.pending(a) and a.has("region_journey") and not M.ready(source,a):M.tick(source,a)
			if not ok or not M.ready(source,a) or a.energy>=before:ck(false,"native paid swim reaches departure "+label+" at="+str(a.cell)+" job="+str(a.get("region_journey",{})));continue
			var result:=T.prepare(source,dest,from,to,"wild",uid,Vector2i.ZERO,Vector2i.ZERO,known)
			ck(result.get("ok",false),"native transaction across physical river "+label+" "+str(result.get("reason","")))
			if result.get("ok",false):
				var arrived:Dictionary=result.destination.animals[uid]
				ck(not result.source.animals.has(uid) and arrived.personal_id==a.personal_id and arrived.size_value==size and result.destination.Entities.liquid_at(result.destination,result.destination.pos(arrived.cell)),"single owner and actual freshwater arrival "+label)
			await process_frame
	print("CROSS_RIVER_RESULT ",JSON.stringify({"checks":checks,"failed":failures,"external":external.size(),"species":species}))
	quit(0 if failures.is_empty() else 1)
