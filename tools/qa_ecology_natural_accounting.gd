extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
## Independent per-tick audit of a genuine long-run journal checkpoint.
## No edits to the journal or ecological owner; no injected needs or success.
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Store=preload("res://runtime/realtime_save.gd")
const Space=preload("res://runtime/ecology/ecology_spatial_motion.gd")
const Injury=preload("res://runtime/ecology/ecology_injury.gd")
var bad:Dictionary={}
var counts:Dictionary={}
func _initialize()->void: call_deferred("run")
func count(key:String,n:int=1)->void: counts[key]=int(counts.get(key,0))+n
func require(ok:bool,key:String,detail:Variant="")->void:
	if ok: return
	bad[key]=int(bad.get(key,0))+1
	if int(bad[key])<=3: print("AUDIT_FAIL ",key," ",detail)
func immutable(a:Dictionary)->String:
	return JSON.stringify([a.uid,a.personal_id,a.parents,a.iv,a.nature,a.stat_nature,a.gender,a.shiny], "", true)
func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2 or not args[0].begins_with("qa_long_009_") or not args[0].is_valid_filename(): quit(2); return
	var journal:=Store.new("res://"+args[0]+".json")
	var entries:=journal.candidates()
	if entries.is_empty(): quit(2); return
	var s:Dictionary=entries[0].state; var w:=Model.new(); w.spatial_motion_enabled=true
	if not w.restore(s.world): quit(2); return
	var start:int=w.minute; var before_ids:=w.animals.size()
	var days:=clampi(int(args[1]),1,5)
	for step in range(days*288):
		var previous:Dictionary={}
		var stock:Dictionary={}
		var next_minute:int=w.minute+5
		for r in w.resources.values():
			if r.kind not in ["water","tree","flower"]: continue
			var refill:=mini(int(r.capacity)-int(r.stock),8 if r.kind=="water" else 5 if r.kind=="tree" else 2) if next_minute%60==0 else 0
			stock[r.id]=int(r.stock)+refill
			if r.kind=="water": count("water_refill",refill)
		var water_before:int=w.totals.water_drunk
		for a in w.animals.values():
			previous[a.uid]={"immutable":immutable(a),"alive":a.alive,"species":a.species_id,"egg":a.is_egg,"contest":a.contest.duplicate(true),"health":Vitals.percent(a),"wound":a.get("wound",0.0),"bleeding":a.get("bleeding",0.0),"infection":Injury.infected(a)}
		w.tick()
		var now_receipts:Array=[]; var water_drunk:=0; var injured:Dictionary={}; var deaths:Dictionary={}; var laid:Dictionary={}
		for i in range(w.events.size()-1,-1,-1):
			var e:Dictionary=w.events[i]
			if int(e.minute)!=w.minute: break
			now_receipts.push_front(e)
		for e in now_receipts:
			var d:Dictionary=e.data
			if e.kind in ["drink","eat_leaf","nectar"]:
				require(stock.has(d.resource) and int(d.amount)>0,"legitimate_resource_receipt",e)
				if stock.has(d.resource): stock[d.resource]-=int(d.amount)
				count(e.kind,int(d.amount))
				if e.kind=="drink":
					water_drunk+=int(d.amount)
					var a:Dictionary=w.animals[e.uid]
					require(not Space.airborne(a) and a.attached=="" and w.pos(a.cell) in w.banks,"actual_grounded_drink",e)
			elif e.kind=="nest_material":
				count("nest_material",int(d.amount))
				if not d.has("source"): stock[d.tree]-=int(d.amount)
			elif e.kind=="egg_laid": laid[e.uid]=true; count("birth")
			elif e.kind=="death": deaths[e.uid]=true; count("death")
			elif e.kind=="wound_received": injured[e.uid]=true; count("wound")
			elif e.kind in ["infection_started","infection_resolved","bleeding_stopped","wound_healed","hatch","evolution","pollinate","battle_action","hit","game_completed","leisure_completed"]: count(e.kind)
		require(int(w.totals.water_drunk)-water_before==water_drunk,"water_counter_exact")
		for id in stock:
			require(int(w.resources[id].stock)==int(stock[id]),"per_resource_conservation",{"id":id,"expected":stock[id],"actual":w.resources[id].stock,"minute":w.minute})
			require(w.resources[id].stock>=0 and w.resources[id].stock<=w.resources[id].capacity,"resource_bounds",id)
		for id in previous:
			require(w.animals.has(id),"registry_never_deletes_identity",id)
		for a in w.animals.values():
			if previous.has(a.uid):
				var old:Dictionary=previous[a.uid]
				require(immutable(a)==old.immutable,"immutable_genetics_and_parentage",a.uid)
				if old.species!=a.species_id or old.egg!=a.is_egg:
					require(a.contest==old.contest,"contest_inherited_across_stage",a.uid)
					count("stage_change")
				if float(a.get("wound",0))>float(old.wound): require(injured.has(a.uid),"wounds_only_from_actual_event",a.uid)
				if old.alive and not a.alive:
					require(deaths.has(a.uid) and a.hp==0 and Vitals.percent(a)==0 and a.corpse_until==w.minute+720,"actual_death_and_corpse",a.uid)
				if not old.alive: require(not a.alive,"no_resurrection",a.uid)
			else:
				require(laid.has(a.uid) and a.is_egg and a.parents.size()==2,"new_identity_only_from_egg",a.uid)
				if a.parents.size()==2:
					var inherited:=0
					for key in a.iv:
						if a.iv[key]==w.animals[a.parents[0]].iv[key] or a.iv[key]==w.animals[a.parents[1]].iv[key]: inherited+=1
					require(inherited>=3,"real_parental_iv_inheritance",a.uid)
			if a.alive and not a.is_egg and a.hp==0: count("live_ko_ticks")
			if not a.alive:
				require(w.visible_body(a)==(int(a.get("corpse_until",-1))>w.minute),"corpse_visibility_exact",a.uid)
			if Injury.infected(a) and a.alive: count("infected_actor_ticks")
		if step%288==287:
			print("ACCOUNTING_DAY ",(step+1)/288," registry=",w.animals.size()," counts=",JSON.stringify(counts)," errors=",JSON.stringify(bad))
	var reloaded:=Model.new(); reloaded.spatial_motion_enabled=true
	require(reloaded.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"whole_registry_reloads")
	require(int(counts.get("drink",0))>0 and int(counts.get("nectar",0))>0,"real_resource_usage_observed")
	print("NATURAL_ACCOUNTING seed=",s.seed," checkpoint_tick=",s.tick," minute=",start," elapsed=",w.minute-start," initial_ids=",before_ids," final_ids=",w.animals.size()," counts=",JSON.stringify(counts)," failures=",JSON.stringify(bad))
	quit(0 if bad.is_empty() else 1)
