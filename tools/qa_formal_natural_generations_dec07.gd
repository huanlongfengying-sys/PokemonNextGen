extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var counts:Dictionary={}
var laid:Dictionary={}
var hatched:Dictionary={}
var second_generation:=0
var deaths:Dictionary={}
var model:Variant
var loss_details:Array=[]
var hunt_ends:Dictionary={}
var hunter_samples:Dictionary={}
var offspring_samples:Dictionary={}
func audit_hunters(w)->void:
	for a in w.animals.values():
		if not a.alive or a.is_egg:continue
		if hatched.has(a.uid):
			offspring_samples[a.uid]={"species":a.species_id,"age":a.age,"stage_age":a.stage_age,"adult":w.Profiles.stage(a,"adult"),"maturity":w.Reproduction.ready_age(a),"ready":w.Courtship.ready(w,a),"hunger":a.hunger}
		if not w.Profiles.hunts(a):continue
		var seen:=0;var near:=0;var eligible:=0;var mass:=0;var accessible:=0
		for b in w.animals.values():
			if b.alive and not b.is_egg and w.Profiles.prey_for(a,b):
				eligible+=1
				if w.distance(w.pos(a.cell),w.pos(b.cell))<=10:near+=1
				if w.Birds.Life.seen(w,a,b,320.0) and b.attached=="" and not w.Defense.concealed(w,b):seen+=1
			elif b.has("meat") and w.Meat.edible(a,b) and w.Meat.freshness(w,b.meat)>0:
				for lot in b.meat.lots:
					if lot.holder!="" or lot.anchor and b.has("corpse_height"):continue
					if w.Meat.accessible(w,a,b,lot):accessible+=int(lot.g)
					var loc:Dictionary=w.Meat.lot_location(b,lot)
					if loc.cave=="" and w.distance(w.pos(a.cell),w.pos(loc.cell))<=20:mass+=int(lot.g)
		var row:Dictionary=hunter_samples.get(a.uid,{"species":a.species_id,"hungry_ticks":0,"no_visible":0,"ready":0,"near_meat":0,"available_meat":0,"activities":{}})
		if a.hunger>=45:
			row.hungry_ticks+=1
			if seen==0:row.no_visible+=1
			if w.Birds.hunt_ready(w,a):row.ready+=1
			if mass>0:row.near_meat+=1
			if accessible>0:row.available_meat+=1
			row.activities[a.activity]=int(row.activities.get(a.activity,0))+1
		row.last={"minute":w.minute,"hunger":a.hunger,"thirst":a.thirst,"energy":a.energy,"hp":w.Vitals.percent(a),"near_prey":near,"seen":seen,"edible":eligible,"meat_g":mass,"accessible_g":accessible,"activity":a.activity,"cell":a.cell}
		hunter_samples[a.uid]=row

func _initialize()->void:call_deferred("run")
func receipt(e:Dictionary)->void:
	var k:String=e.kind
	if k in ["courtship_started","courtship_completed","breeding_attempt","clutch_laid","egg_laid","hatch","evolution","drink","death","meat_eaten","hunt_started","hunt_ended","hunt_contact_started","hunt_kill","forage_search_started","eat_seed","eat_leaf","nectar","tribe_conflict_ended"]:
		counts[k]=int(counts.get(k,0))+1
	if k=="hunt_ended":
		var reason:String=str(e.data.get("reason","unknown"));hunt_ends[reason]=int(hunt_ends.get(reason,0))+1
	if k=="egg_laid":
		laid[e.uid]=e.data.parents.duplicate()
		if e.data.parents.any(func(uid):return hatched.has(uid)):second_generation+=1
	if k=="hatch":hatched[e.uid]=e.minute
	if k=="death":
		var cause:String=str(e.data.get("cause","unknown"));deaths[cause]=int(deaths.get(cause,0))+1
		var a:Dictionary=model.animals.get(e.uid,{})
		loss_details.append({"uid":e.uid,"species":e.data.get("species",""),"cause":cause,"minute":e.minute,"age":a.get("age",0),"parents":a.get("parents",[]),"hunger":a.get("hunger",0),"thirst":a.get("thirst",0),"energy":a.get("energy",0),"cell":a.get("cell",[]),"target":a.get("target","")})
func run()->void:
	var id:="4,3";var seconds:=180;var tier:=0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("region="):id=arg.trim_prefix("region=")
		if arg.begins_with("seconds="):seconds=int(arg.trim_prefix("seconds="))
		if arg.begins_with("tier="):tier=clampi(int(arg.trim_prefix("tier=")),0,2)
	var w=S.create(id,0,0)
	if w==null:print("NATURAL_GENERATIONS_SETUP_FAILED");quit(2);return
	var initial:int=w.animals.size();var start:=Time.get_ticks_msec();var last:=0;var last_sample:=0
	model=w
	w.set_meta("remote_event_span",0 if tier==0 else 4 if tier==1 else 8)
	w.ecology_receipt.connect(receipt)
	print("NATURAL_GENERATIONS_START ",id," pop=",initial," mature=",w.animals.values().filter(func(a):return w.Profiles.stage(a,"adult") and a.age>=w.Reproduction.ready_age(a)).size())
	while w.minute<1440*12 and Time.get_ticks_msec()-start<seconds*1000:
		w.advance_realtime(maxf(w.Motor.DT,4.0-w.rt_fraction),0,240)
		if w.minute>=last_sample+60:
			last_sample=w.minute;audit_hunters(w)
		if w.minute>=last+720:
			last=w.minute
			var ready:=0;var near_pairs:=0;var by_species:Dictionary={}
			for a in w.animals.values():
				if a.alive:
					by_species[a.species_id]=int(by_species.get(a.species_id,0))+1
					if w.Courtship.ready(w,a):
						ready+=1
						for b in w.animals.values():
							if a.uid<b.uid and w.Courtship.ready(w,b) and w.distance(w.pos(a.cell),w.pos(b.cell))<=12 and w.KantoRules.pair_supported(w.kanto_catalog,a,b):near_pairs+=1
			print("NATURAL_GENERATIONS_PROGRESS ",last," ",JSON.stringify({"counts":counts,"live_by_species":by_species,"ready":ready,"compatible_near":near_pairs,"deaths":deaths}))
	var live:int=w.animals.values().filter(func(a):return a.alive).size()
	var living_children:int=w.animals.values().filter(func(a):return a.alive and not a.is_egg and hatched.has(a.uid)).size()
	var overdue:Array=[]
	for a in w.animals.values():
		if a.alive and a.is_egg and a.stage_age>w.Reproduction.incubation(a)+60:overdue.append({"uid":a.uid,"species":a.species_id,"minutes":a.stage_age-w.Reproduction.incubation(a)})
	print("NATURAL_GENERATIONS_DIAGNOSTIC ",JSON.stringify({"losses":loss_details,"living_children":living_children,"overdue_eggs":overdue,"hunt_ends":hunt_ends,"courtship_end":w.totals.get("courtship_end_reasons",{})}))
	print("NATURAL_GENERATIONS_HUNTERS ",JSON.stringify(hunter_samples))
	print("NATURAL_GENERATIONS_OFFSPRING ",JSON.stringify(offspring_samples))
	model=null
	var copy=S.restore_native(id,JSON.parse_string(JSON.stringify(w.snapshot())))
	print("NATURAL_GENERATIONS_RESULT ",JSON.stringify({"minutes":w.minute,"initial":initial,"live":live,"counts":counts,"laid":laid.size(),"hatched":hatched.size(),"second_generation":second_generation,"deaths":deaths,"restore":copy!=null,"tier":tier,"wall_ms":Time.get_ticks_msec()-start}))
	quit(0 if copy!=null and laid.size()>0 and hatched.size()>0 and second_generation>0 else 1)
