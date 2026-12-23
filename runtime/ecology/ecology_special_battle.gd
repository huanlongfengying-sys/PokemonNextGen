extends RefCounted
## Native combat session owns temporary forms; no second actor or clock.
## Source: local smogon/pokemon-showdown MIT, 992df22beea6b6338e2a3f939b4e1f00c7625109,
## sim/battle-actions.ts (Terastallize and STAB). Real-time admission is NextGen-specific.
const TYPES=["NORMAL","FIRE","WATER","ELECTRIC","GRASS","ICE","FIGHTING","POISON","GROUND","FLYING","PSYCHIC","BUG","ROCK","GHOST","DRAGON","DARK","STEEL","FAIRY"]
const TERA_TYPES=TYPES+["STELLAR"]
const ORBS=["TERAORB","TERAORBS"]
const SHARD_COST:=50
const CANDIES={"DYNAMAXCANDY":1,"DYNAMAXCANDYXL":3}
const MAX_LIMIT:=3
# NextGen surface power-point radius in tiles; all land/water actors share it.
const DEN_SURFACE_REACH:=12
const MAX_NAMES={"NORMAL":"MAXSTRIKE","FIRE":"MAXFLARE","WATER":"MAXGEYSER","ELECTRIC":"MAXLIGHTNING","GRASS":"MAXOVERGROWTH","ICE":"MAXHAILSTORM","FIGHTING":"MAXKNUCKLE","POISON":"MAXOOZE","GROUND":"MAXQUAKE","FLYING":"MAXAIRSTREAM","PSYCHIC":"MAXMINDSTORM","BUG":"MAXFLUTTERBY","ROCK":"MAXROCKFALL","GHOST":"MAXPHANTASM","DRAGON":"MAXWYRMIND","DARK":"MAXDARKNESS","STEEL":"MAXSTEELSPIKE","FAIRY":"MAXSTARFALL"}
const SCALE_OPTIONS=[3.0,2.5,2.0,1.5]
const ZData=preload("res://runtime/ecology/ecology_z_data.gd")
# These base moves change only the power scalar in the existing native
# damage owner. Converted moves may replace that scalar, while combo,
# special target/category, item-consumption, and OHKO gates stay excluded.
const CONVERTIBLE_POWER_RULES=["no_item","recent_target_hit","recent_self_hit","half_hp","consecutive_side","speed_ratio","expanding_force","low_hp","unhappy","consecutive_self","target_mass","inverse_speed","target_hp","mass_ratio","status","recent_lower","recent_target_action","positive_stages","target_stages","pursuit","received_hit_count","recent_ally_ko","happiness","electric_ground","recent_ally_move","previous_failure","trump_energy","poison","user_hp"]
static func convertible_power(w,move:String)->bool:
	var rule:String=w.Realtime.Program.Registry.POWER_RULES.get(move,"")
	return rule=="" or rule in CONVERTIBLE_POWER_RULES
const Z_RINGS=["ZRING","ZRINGS","ZPOWERRING"]
const BattleForms=preload("res://runtime/ecology/ecology_battle_form_data.gd")
const MEGA_RINGS=["MEGARING","MEGARINGS"]
# Admit only forms whose ability has an actual native executor.
const MEGA_ABILITIES=["TOUGHCLAWS","SHELLARMOR","INSOMNIA","TRACE","SHADOWTAG","THICKFAT","DROUGHT","MEGALAUNCHER","ADAPTABILITY","NOGUARD","AERILATE","MOLDBREAKER","STEADFAST","STATIC","HUGEPOWER","MULTISCALE"]

static func mega_form(a:Dictionary)->String:
	for id in BattleForms.ROWS:
		var f:Dictionary=BattleForms.ROWS[id]
		if f.species==a.species_id and f.stone!="" and f.stone==a.held_item and f.ability in MEGA_ABILITIES:return id
	return ""

static func can_mega(w,s:Dictionary,a:Dictionary,owner:String)->bool:
	if owner=="" or not w.Trainer.owned(a,owner) or w.Trainer.contained(a) or not a.alive or a.hp<=0 or a.is_egg or a.has("battle_transform") or a.has("battle_trait") or a.has("body_shape") or a.has("special_form_id") or mega_form(a)=="":return false
	if s.get("phase")!="realtime" or a.uid not in s.ids or s.rt.ending!="" or s.rt.get("retired",{}).has(a.uid) or s.rt.get("special_forms",{}).has(a.uid):return false
	var m:Dictionary=s.rt.motors.get(a.uid,{})
	if m.get("phase")!="ready" or not m.get("attack",{}).is_empty() or m.get("stun",0)>0:return false
	if not max_venue(w,s,a):return false
	for row in s.rt.get("special_forms",{}).values():
		if row.get("trainer")==owner:return false
	var b=w.Trainer.bag(w,owner)
	return b!=null and MEGA_RINGS.any(func(id):return b.quantity(id)>0)

static func activate_mega(w,s:Dictionary,a:Dictionary,owner:String)->Dictionary:
	if not can_mega(w,s,a,owner):return {"ok":false,"reason":"mega_unavailable"}
	var id:=mega_form(a)
	var probe:=a.duplicate(false);probe.special_form_id=id
	var at:Vector3=w.Motor.point3(w,a)
	var geom:Array=[w.SpatialMotion.volume(probe),w.SpatialMotion.projection_body(probe),w.SpatialMotion.core_volume(probe),w.Profiles.Size.inertia(probe,w.Profiles.get_profile(probe))]
	if not w.Motor.clear3(w,probe,at,at,geom):return {"ok":false,"reason":"no_space"}
	var p:Dictionary={"kind":"mega","type":"","original":native_types(w,a).duplicate(),"trainer":owner,"tick":int(s.rt.ticks),"form":id,"stone":a.held_item}
	if not s.rt.has("special_forms"):s.rt.special_forms={}
	s.rt.special_forms[a.uid]=p
	refresh_body(w,a)
	if BattleForms.ROWS[id].ability=="INSOMNIA" and a.status=="SLEEP":a.status="NONE";a.status_turns=0
	w.event("special_form_activated",a.uid,{"session":s.id,"form":p.duplicate(true)})
	if BattleForms.ROWS[id].ability=="TRACE":w.Realtime.TransformSkill.trace_entry(w,s,a)
	if BattleForms.ROWS[id].ability=="DROUGHT":w.Realtime.Program.EnvironmentSkill.entry_weather(w,s,a)
	return {"ok":true,"uid":a.uid,"reason":"accepted"}

# Native XP stores crystals as reusable key items. Borrow one for the explicit
# ordered action only; never duplicate or permanently consume the crystal.
static func z_definition(w,a:Dictionary,p:Dictionary,crystal:String)->Dictionary:
	if p.is_empty() or not w.Realtime.Program.native_valid(w,p):return {}
	var move:String=p.base
	var c:Dictionary=ZData.CRYSTALS.get(crystal,{})
	var z:Dictionary=ZData.MOVES.get(move,{})
	if c.is_empty() or z.is_empty() or p.mix!={z.type:100}:return {}
	var row:Dictionary=w.individual.catalog.get_record("moves",move)
	if row.is_empty():return {}
	if c.has("users"):
		if a.species_id not in c.users or move!=c.base or c.power<=1:return {}
	elif c.type!=z.type:return {}
	if z.category=="Status":
		if c.has("users"):return {}
		var boost:Dictionary=z.get("boost",{})
		var effect:String=z.get("effect","")
		if boost.is_empty() and effect not in ["heal","clearnegativeboost","curse","crit2","redirect"]:return {}
		return {"move":"Z-"+move,"base":move,"type":z.type,"power":0,"crystal":crystal,"boost":boost,"effect":effect}
	# The original native multi-strike, fixed-damage and variable-power
	# executors must not be mistaken for a single Z contact.
	if int(row.get("base_damage",0))<1 or w.Realtime.Program.Registry.COMBOS.has(move) or not convertible_power(w,move):return {}
	if int(row.get("base_damage",0))<2 and int(z.get("power",0))<2 and int(c.get("power",0))<2:return {}
	var bp:int=int(z.base)
	var power:int=int(c.get("power",z.get("power",100 if bp<=55 else 120 if bp<=65 else 140 if bp<=75 else 160 if bp<=85 else 175 if bp<=95 else 180 if bp<=100 else 185 if bp<=110 else 190 if bp<=125 else 195 if bp<=130 else 200)))
	return {"move":c.move,"base":move,"type":c.type,"power":power,"crystal":crystal}

static func z_choice(w,s:Dictionary,a:Dictionary,owner:String,p:Dictionary)->Dictionary:
	if owner=="" or not w.Trainer.owned(a,owner) or not a.alive or a.hp<=0 or a.is_egg or a.species_id=="HUMAN" or a.held_item!="" or a.has("battle_transform") or a.has("battle_trait") or not state(w,a).is_empty():return {}
	if s.get("phase")!="realtime" or a.uid not in s.ids or s.rt.ending!="" or s.rt.get("retired",{}).has(a.uid) or s.rt.get("z_used",{}).has(owner) or not w.Realtime.Program.knows(w,a,p) or not w.Realtime.Program.venue_permits(s,p.get("base","")) or not w.Realtime.Stamina.COSTS.has(p.get("base","")):return {}
	var bag=w.Trainer.bag(w,owner)
	if bag==null or not Z_RINGS.any(func(id):return bag.quantity(id)>0):return {}
	var fallback:Dictionary={}
	for id in ZData.CRYSTALS:
		if bag.quantity(id)<=0:continue
		var c:=z_definition(w,a,p,id)
		if c.is_empty():continue
		if ZData.CRYSTALS[id].has("users"):return c
		fallback=c
	return fallback

static func z_active(w,a:Dictionary,move:String)->Dictionary:
	var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	var row:Dictionary=s.get("rt",{}).get("z_used",{}).get(a.get("trainer_id",""),{})
	if row.get("session","")!=s.get("id","") or row.get("uid","")!=a.uid or row.get("conversion",{}).get("base","")!=move:return {}
	var attack:Dictionary=s.get("rt",{}).get("motors",{}).get(a.uid,{}).get("attack",{})
	return row.conversion if not attack.is_empty() and int(attack.get("id",-1))==int(row.attack) else {}

static func z_released(w,s:Dictionary,a:Dictionary,order:Dictionary,cast:Dictionary)->void:
	var id:String=order.get("z_crystal","")
	if id=="":return
	var owner:String=a.get("trainer_id","")
	var definition:=z_choice(w,s,a,owner,cast)
	if definition.is_empty() or definition.crystal!=id:return
	var attack:Dictionary=s.rt.motors[a.uid].attack
	var row:Dictionary={"session":s.id,"uid":a.uid,"trainer":owner,"attack":int(attack.id),"tick":int(s.rt.ticks),"conversion":definition}
	if not s.rt.has("z_used"):s.rt.z_used={}
	s.rt.z_used[owner]=row.duplicate(true)
	var proof:=row.duplicate(true)
	proof.changes=[]
	var ability:String=w.Realtime.TransformSkill.ability(a,w)
	proof.ability=ability
	var boosts:Dictionary=definition.get("boost",{}).duplicate()
	var effect:String=definition.get("effect","")
	if effect=="curse" and "GHOST" not in w.Realtime.TransformSkill.types(w,a):boosts.attack=1
	if effect=="clearnegativeboost":
		var motor:Dictionary=s.rt.motors[a.uid]
		var reset:Dictionary=w.Realtime.Secondary.clear_negative(s,motor)
		if not reset.is_empty():proof.stage_reset=reset
	for axis in boosts:
		var delta:float=float(boosts[axis])
		if effect!="clearnegativeboost":delta*=(-1.0 if ability=="CONTRARY" else 2.0 if ability=="SIMPLE" else 1.0)
		var change:Dictionary=w.Realtime.Secondary.adjust(s,s.rt.motors[a.uid],axis,delta)
		proof.changes.append({"uid":a.uid,"axis":axis,"delta":delta,"change":change})
	if effect in ["crit2","redirect"]:
		var env=w.Realtime.Program.EnvironmentSkill
		var p:Dictionary=env.state("FOCUSENERGY" if effect=="crit2" else "FOLLOWME",a.uid,int(attack.id),int(s.rt.ticks))
		if not s.rt.has("conditions"):s.rt.conditions={}
		s.rt.conditions[env.condition_key(p)]=p
		proof.field=p.duplicate(true)
	if effect=="heal" or effect=="curse" and "GHOST" in w.Realtime.TransformSkill.types(w,a):
		proof.heal=w.Realtime.Recovery.support(a,1.0)
	w.event("z_power_released",a.uid,proof)

static func z_settle(w,s:Dictionary,a:Dictionary,attack:Dictionary,receipt:Dictionary)->void:
	var row:Dictionary=s.rt.get("z_used",{}).get(a.get("trainer_id",""),{})
	if row.get("session","")!=s.id or row.get("uid","")!=a.uid or int(row.get("attack",-1))!=int(attack.id):return
	receipt.z_conversion=row.conversion.duplicate(true)
	var proof:Dictionary={"session":s.id,"attack":int(attack.id),"serial":int(receipt.serial),"conversion":row.conversion.duplicate(true),"damage":int(receipt.get("damage",0))}
	if row.conversion.move=="GENESISSUPERNOVA" and proof.damage>0:
		var env=w.Realtime.Program.EnvironmentSkill
		var field:Dictionary=env.state("PSYCHICTERRAIN",a.uid,int(attack.id),int(receipt.rt.tick))
		if not s.rt.has("conditions"):s.rt.conditions={}
		s.rt.conditions[env.condition_key(field)]=field
		proof.field=field.duplicate(true)
	w.event("z_power_settled",a.uid,proof)

# Validate the paid Z effect, not just its name and receipt identity.
static func valid_z_release_effect(d:Dictionary,c:Dictionary)->bool:
	var sec=preload("res://runtime/ecology/ecology_skill_secondary.gd")
	if not d.get("changes") is Array or not d.get("ability") is String:return false
	var effect:String=c.get("effect","")
	var boosts:Dictionary=c.get("boost",{}).duplicate()
	if effect=="curse" and not d.has("heal"):boosts.attack=1
	var seen:Dictionary={}
	var factor:float=-1.0 if d.ability=="CONTRARY" else 2.0 if d.ability=="SIMPLE" else 1.0
	if d.has("stage_reset"):
		var p:Dictionary=d.stage_reset
		if effect!="clearnegativeboost" or not d.changes.is_empty() or p.size()!=2+int(p.has("parts")) or not p.get("before") is Dictionary or not p.get("after") is Dictionary or p.before.size()!=sec.STATS.size() or p.after.size()!=sec.STATS.size():return false
		for stat in sec.STATS:
			if not sec.stage_number(p.before.get(stat)) or not sec.stage_number(p.after.get(stat)) or p.after[stat]!=maxf(0.0,float(p.before[stat])):return false
		if p.before==p.after or p.has("parts") and sec.reset_replay(p,int(d.tick)).is_empty():return false
	for row in d.changes:
		if not row is Dictionary or row.get("uid")!=d.uid or row.get("axis","").to_upper() not in sec.STATS or seen.has(row.axis) or not sec.valid_delta(row.get("change"),float(row.get("delta",0))):return false
		seen[row.axis]=true
		# Accept old correct clear-negative receipts without the vector.
		if effect=="clearnegativeboost":
			if row.change.before<=0 or row.change.after!=0 or row.delta!=row.change.before:return false
		elif not boosts.has(row.axis) or row.delta!=float(boosts[row.axis])*factor:return false
	if effect!="clearnegativeboost" and seen.size()!=boosts.size():return false
	var needs_heal:bool=effect=="heal" or effect=="curse" and d.has("heal")
	if needs_heal!=d.has("heal"):return false
	if needs_heal and not preload("res://runtime/ecology/ecology_skill_recovery.gd").valid_support(d.heal,1.0):return false
	return true

static func z_row(d:Dictionary)->Dictionary:
	var row:Dictionary={}
	for k in ["session","uid","trainer","attack","tick","conversion"]:row[k]=d.get(k)
	return row

static func validate_z(w,duels:Dictionary,actors:Dictionary,events:Array)->bool:
	var used:Dictionary={};var released:Dictionary={};var settled:Dictionary={}
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="rt_move_released":released[d.session+"|"+e.uid+"|"+str(int(d.attack))]=d
		elif e.kind=="z_power_released":
			var row:=z_row(d)
			if row.uid!=e.uid or not actors.has(e.uid) or not row.trainer is String or row.trainer=="" or not row.conversion is Dictionary or not row.session is String or not w.Combat.integral(row.attack) or row.attack<=0 or not w.Combat.integral(row.tick) or row.tick<1:return false
			var key:String=row.session+"|"+row.trainer
			var payment:Dictionary=released.get(row.session+"|"+e.uid+"|"+str(int(row.attack)),{})
			if used.has(key) or (payment.is_empty() and events.size()<500):return false
			if not payment.is_empty() and (payment.move!=row.conversion.get("base","") or payment.tick!=row.tick):return false
			var c:Dictionary=z_definition(w,actors[e.uid],w.Realtime.Program.native_recipe(w,str(row.conversion.get("base",""))),str(row.conversion.get("crystal","")))
			if c.is_empty() or c!=row.conversion or not valid_z_release_effect(d,c):return false
			if d.has("field"):
				var field:Dictionary=d.field
				var expected:String={"crit2":"FOCUSENERGY","redirect":"FOLLOWME"}.get(c.get("effect",""),"")
				if expected=="" or field.get("move")!=expected or field.get("source")!=e.uid or field.get("attack")!=row.attack or field.get("start")!=row.tick or not w.Realtime.Program.EnvironmentSkill.valid_state(field):return false
			elif c.get("effect","") in ["crit2","redirect"]:return false
			used[key]=row
		elif e.kind=="z_power_relinked":
			var row:Dictionary=d.get("row",{})
			if row.get("trainer","")=="" or not d.get("session") is String:return false
			var key:String=d.session+"|"+row.trainer
			if used.has(key):return false
			var old:Dictionary=used.get(str(d.get("source",""))+"|"+row.trainer,{})
			if (old.is_empty() and events.size()<500) or (not old.is_empty() and old!=row):return false
			used[key]=row
		elif e.kind=="z_power_settled":
			var key:String=d.session+"|"+e.uid+"|"+str(int(d.attack))
			if settled.has(key):return false
			if d.has("field"):
				var p:Dictionary=d.field
				if d.get("conversion",{}).get("move")!="GENESISSUPERNOVA" or int(d.get("damage",0))<=0 or not w.Realtime.Program.EnvironmentSkill.valid_state(p) or p.move!="PSYCHICTERRAIN" or p.source!=e.uid or p.attack!=d.attack:return false
			settled[key]=d
		elif e.kind=="battle_action" and d.has("z_conversion"):
			var key:String=d.session+"|"+e.uid+"|"+str(int(d.rt.attack))
			var proof:Dictionary=settled.get(key,{})
			if (proof.is_empty() and events.size()<500) or (not proof.is_empty() and (proof.conversion!=d.z_conversion or proof.serial!=d.serial or proof.damage!=d.damage or proof.has("field") and proof.field.start!=d.rt.tick)):return false
	for s in duels.values():
		var rows:Variant=s.get("rt",{}).get("z_used",{})
		if not rows is Dictionary:return false
		for owner in rows:
			var key:String=s.id+"|"+owner
			if not rows[owner] is Dictionary or rows[owner].get("trainer")!=owner or (used.has(key) and rows[owner]!=used[key]) or (not used.has(key) and events.size()<500):return false
		for key in used:
			if key.begins_with(s.id+"|") and rows.get(key.trim_prefix(s.id+"|"),{})!=used[key]:return false
	return true

# Gen 8 Max effects, mapped onto the existing native field and stage owners.
const MAX_FIELDS={"GMAXVINELASH":"GMAXVINELASH","GMAXWILDFIRE":"GMAXWILDFIRE","GMAXCANNONADE":"GMAXCANNONADE","GMAXRESONANCE":"AURORAVEIL","MAXFLARE":"SUNNYDAY","MAXGEYSER":"RAINDANCE","MAXLIGHTNING":"ELECTRICTERRAIN","MAXOVERGROWTH":"GRASSYTERRAIN","MAXHAILSTORM":"HAIL","MAXMINDSTORM":"PSYCHICTERRAIN","MAXROCKFALL":"SANDSTORM","MAXSTARFALL":"MISTYTERRAIN"}
const MAX_STAGES={"GMAXFOAMBURST":["speed",-2],"MAXSTRIKE":["speed",-1],"MAXKNUCKLE":["attack",1],"MAXOOZE":["special_attack",1],"MAXQUAKE":["special_defense",1],"MAXAIRSTREAM":["speed",1],"MAXFLUTTERBY":["special_attack",-1],"MAXPHANTASM":["defense",-1],"MAXWYRMIND":["attack",-1],"MAXDARKNESS":["special_defense",-1],"MAXSTEELSPIKE":["defense",1]}

# G-Max rules share the native environment, status, trap and held-item
# authorities. Gold Rush uses the existing confusion owner; post-battle
# coin payout still requires the canonical wallet settlement owner.
# Rule reference: Pokemon Showdown (MIT), data/moves.ts gmaxgoldrush.
const GMAX_SPECIAL=["GMAXBEFUDDLE","GMAXVOLTCRASH","GMAXCHISTRIKE","GMAXTERROR","GMAXCUDDLE","GMAXREPLENISH","GMAXGOLDRUSH"]
static func gmax_supported(move:String)->bool:
	return move.begins_with("GMAX") and (MAX_FIELDS.has(move) or MAX_STAGES.has(move) or move in GMAX_SPECIAL)
static func gmax_type(move:String)->String:
	for row in BattleForms.ROWS.values():
		if row.get("gmax_move","")==move:return str(row.gmax_type)
	return ""
static func gmax_form(a:Dictionary)->String:
	var id:String=str(a.species_id)+"_900"
	return id if gmax_supported(str(BattleForms.ROWS.get(id,{}).get("gmax_move",""))) else ""
static func max_soup(w,owner:String,uid:String)->Dictionary:
	var a:Dictionary=w.animals.get(uid,{})
	var bag=w.Trainer.bag(w,owner)
	if w.biology_pending() or a.is_empty() or bag==null or not w.Trainer.owned(a,owner) or w.Trainer.stored(a) or not a.alive or a.hp<=0 or a.is_egg or w.duel_of(uid)!="" or gmax_form(a)=="":return {"ok":false,"reason":"invalid_target"}
	if not bag.remove("MAXSOUP",1):return {"ok":false,"reason":"insufficient_soup"}
	var before:bool=a.get("gigantamax_factor",false)
	if before:a.erase("gigantamax_factor")
	else:a.gigantamax_factor=true
	w.trainers[owner].bag=bag.snapshot()
	w.event("gigantamax_factor_changed",uid,{"trainer":owner,"item":"MAXSOUP","before":before,"after":not before})
	return {"ok":true,"reason":"trained","factor":not before}
static func max_stage(move:String)->Array:
	return MAX_STAGES.get(move,[])

static func max_field(move:String)->String:
	return str(MAX_FIELDS.get(move,""))

static func apply_max_effect(w,uid:String,d:Dictionary)->void:
	var conversion:Dictionary=d.get("max_conversion",{})
	var name:String=conversion.get("move","")
	var s:Dictionary=w.duels.get(d.get("session",""),{})
	if s.is_empty() or not w.animals.has(uid) or name not in MAX_NAMES.values() and not gmax_supported(name):return
	var a:Dictionary=w.animals[uid]
	# One terminal native action owns the effect even if the event is
	# delivered twice. Never replay stage/field/berry changes for its serial.
	for old in w.recent_events("dynamax_effect_applied"):
		if old.uid==uid and old.data.session==s.id and (int(old.data.attack)==int(d.rt.attack) or int(old.data.serial)==int(d.serial)):return
	var proof:Dictionary={"session":s.id,"attack":int(d.rt.attack),"serial":int(d.serial),"tick":int(d.rt.tick),"move":name,"changes":[]}
	var field:=max_field(name)
	var stage_spec:=max_stage(name)
	if field!="":
		var env=w.Realtime.Program.EnvironmentSkill
		var p:Dictionary=env.state(field,uid,int(d.rt.attack),int(d.rt.tick))
		if not s.rt.has("conditions"):s.rt.conditions={}
		s.rt.conditions[env.condition_key(p)]=p
		proof.field=p.duplicate(true)
	elif not stage_spec.is_empty():
		var axis:String=stage_spec[0];var nominal:int=stage_spec[1]
		for target in s.ids:
			if not w.Realtime.Group.available_target(w,s,target):continue
			var enemy:bool=w.Realtime.Group.opposing(s,uid,target)
			if (nominal<0)!=enemy:continue
			var b:Dictionary=w.animals[target]
			if not b.alive or b.hp<=0:continue
			var ability:String=w.Realtime.TransformSkill.ability(b,w)
			if nominal<0:
				var defender:String=w.Realtime.Program.AbilityEffects.defender_ability(w,a,b)
				if w.Realtime.Program.AbilityEffects.stage_guard(defender,{"effect":"stages","deltas":{axis:nominal}}) or not w.Realtime.Program.EnvironmentSkill.side_witness(w,s,target,"mist").is_empty():continue
			var delta:int=nominal*(-1 if ability=="CONTRARY" else 2 if ability=="SIMPLE" else 1)
			var change:Dictionary=w.Realtime.Secondary.adjust(s,s.rt.motors[target],axis,delta)
			proof.changes.append({"uid":target,"axis":axis,"delta":delta,"ability":ability,"change":change})
	elif name in GMAX_SPECIAL:
		apply_gmax_special(w,s,a,name,proof)
	w.event("dynamax_effect_applied",uid,proof)
	if name in ["GMAXBEFUDDLE","GMAXVOLTCRASH"]:
		for row in proof.get("special",[]):
			if row.applied:w.Realtime.StatusSkill.synchronize(w,s,a,w.animals[row.uid],row.status,"max",proof.serial)
	for row in proof.changes:
		if row.uid!=uid:
			w.Realtime.Program.AbilityEffects.on_secondary(w,s,a,w.animals[row.uid],{"kind":"stages","applied":true,"changes":{row.axis:row.change}},int(d.rt.attack))

static func apply_gmax_special(w,s:Dictionary,a:Dictionary,name:String,proof:Dictionary)->void:
	var env=w.Realtime.Program.EnvironmentSkill
	var sec=w.Realtime.Secondary
	var status=w.Realtime.StatusSkill
	var ally:bool=name in ["GMAXCHISTRIKE","GMAXREPLENISH"]
	var replenish_roll:int=w.rng.randi_range(1,100) if name=="GMAXREPLENISH" else 0
	if replenish_roll>0:proof.roll=replenish_roll
	var rows:Array=[]
	for uid in s.ids:
		if not w.Realtime.Group.available_target(w,s,uid) or w.Realtime.Group.opposing(s,a.uid,uid)==ally:continue
		var b:Dictionary=w.animals[uid]
		if not b.alive or b.hp<=0:continue
		match name:
			"GMAXVOLTCRASH","GMAXBEFUDDLE":
				var choice:int=w.rng.randi_range(0,2) if name=="GMAXBEFUDDLE" else 1
				var condition:String=["POISON","PARALYSIS","SLEEP"][choice]
				var types:Array=w.Realtime.TransformSkill.types(w,b)
				var ability:String=w.Realtime.TransformSkill.ability(b,w)
				var item:String=w.Realtime.Items.active_item(w,b)
				var guard:Dictionary=env.status_guard(w,b,condition,a)
				var blocked:bool=status.immune(condition,name,types,ability,item) or not guard.is_empty()
				var before:String=b.status
				var applied:bool=before=="NONE" and not blocked
				if applied:b.status=condition;b.status_turns=status.DURATIONS[condition]
				rows.append({"uid":uid,"choice":choice,"status":condition,"types":types,"ability":ability,"item":item,"guard":guard,"before":before,"applied":applied,"duration":status.DURATIONS[condition]})
			"GMAXGOLDRUSH":
				rows.append({"uid":uid,"confusion":sec.confuse(w,b,s.rt.motors[uid])})
			"GMAXTERROR":
				var types:Array=w.Realtime.TransformSkill.types(w,b)
				if "GHOST" in types or int(s.rt.motors[uid].get("native_trap",{}).get("until",0))>s.rt.ticks:continue
				var p:Dictionary=sec.trap_state("MEANLOOK",a.uid,proof.attack,proof.tick)
				s.rt.motors[uid].native_trap=p
				rows.append({"uid":uid,"trap":p.duplicate(true),"types":types})
			"GMAXCUDDLE":
				var p:Dictionary=env.target_offer(w,s,a,b,"ATTRACT",proof.attack)
				if not p.is_empty():rows.append({"uid":uid,"field":p.duplicate(true)})
			"GMAXCHISTRIKE":
				# Each living ally owns its own critical-stage condition.
				# `uid` is the recipient (the actual attacker is proof owner).
				var p:Dictionary=env.state(name,b.uid,proof.attack,proof.tick)
				if not s.rt.has("conditions"):s.rt.conditions={}
				var k:String=env.condition_key(p)
				var old:Dictionary=env.active(s,k)
				var before:int=int(old.get("support",[{"stages":0}])[0].stages)
				p.support=[{"uid":uid,"stages":mini(3,before+1)}]
				s.rt.conditions[k]=p
				rows.append({"uid":uid,"before":before,"field":p.duplicate(true)})
			"GMAXREPLENISH":
				var consumed:Dictionary=w.Realtime.Items.recycle_offer(w,s,b)
				if consumed.is_empty():continue
				var roll:int=replenish_roll
				if roll<=50:
					w.Realtime.Items.write_held(w,b,consumed.item)
					b.held_berry_memory={}
				rows.append({"uid":uid,"consumed":consumed,"roll":roll,"applied":roll<=50})
	proof.special=rows

static func valid_gmax_special(d:Dictionary)->bool:
	if not d.get("special") is Array:return false
	var seen:Dictionary={}
	var env=load("res://runtime/ecology/ecology_skill_environment.gd")
	var status=load("res://runtime/ecology/ecology_skill_status.gd")
	var items=load("res://runtime/ecology/ecology_skill_items.gd")
	if d.has("roll") and (d.move!="GMAXREPLENISH" or not d.roll in range(1,101)):return false
	for row in d.special:
		if not row is Dictionary or not row.get("uid") is String or row.uid=="" or seen.has(row.uid):return false
		seen[row.uid]=true
		match str(d.move):
			"GMAXVOLTCRASH","GMAXBEFUDDLE":
				if row.size()!=10 or not row.get("choice") in [0,1,2] or d.move=="GMAXVOLTCRASH" and row.choice!=1 or row.status!=["POISON","PARALYSIS","SLEEP"][int(row.choice)] or not row.get("types") is Array or not row.types.all(func(t):return t in TYPES) or not row.get("ability") is String or not row.get("item") is String or not row.get("guard") is Dictionary or row.get("before") not in ["NONE","BURN","POISON","TOXIC","FROZEN","PARALYSIS","SLEEP"] or not row.get("applied") is bool or row.duration!=status.DURATIONS[row.status]:return false
				if not row.guard.is_empty() and not env.valid_guard(row.guard,row.status):return false
				if row.applied!=(row.before=="NONE" and row.guard.is_empty() and not status.immune(row.status,d.move,row.types,row.ability,row.item)):return false
			"GMAXGOLDRUSH":
				if row.size()!=2 or not load("res://runtime/ecology/ecology_skill_secondary.gd").valid_confusion(row.get("confusion")):return false
			"GMAXTERROR":
				var p:Dictionary=row.get("trap",{})
				if row.size()!=3 or not row.get("types") is Array or "GHOST" in row.types or p.size()!=5 or p.get("move")!="MEANLOOK" or p.get("attack")!=d.attack or p.get("start")!=d.tick or p.get("until")!=d.tick+load("res://runtime/ecology/ecology_skill_secondary.gd").TRAP_DURATION:return false
			"GMAXCUDDLE":
				var p:Dictionary=row.get("field",{})
				if row.size()!=2 or not env.valid_target_state(p) or p.move!="ATTRACT" or p.target!=row.uid or p.attack!=d.attack or p.start!=d.tick:return false
			"GMAXCHISTRIKE":
				var p:Dictionary=row.get("field",{})
				if row.size()!=3 or row.get("before") not in [0,1,2,3] or not env.valid_state(p) or p.move!="GMAXCHISTRIKE" or p.source!=row.uid or p.attack!=d.attack or p.start!=d.tick or p.support[0].stages!=mini(3,int(row.before)+1):return false
			"GMAXREPLENISH":
				if row.size()!=4 or not row.get("consumed") is Dictionary or not items.berry(str(row.consumed.get("item",""))) or not row.get("roll") in range(1,101) or row.get("applied")!=(row.roll<=50) or d.has("roll") and row.roll!=d.roll:return false
			_:return false
	return true

static func valid_max_effect(d:Dictionary)->bool:
	var name:String=d.get("move","")
	if name not in MAX_NAMES.values() and not gmax_supported(name) or not d.get("session") is String or not d.get("changes") is Array:return false
	if name in GMAX_SPECIAL:return d.changes.is_empty() and valid_gmax_special(d)
	var stage_spec:=max_stage(name)
	var field:=max_field(name)
	if field!="":return d.get("changes").is_empty() and d.get("field",{}).get("move")==field
	if stage_spec.is_empty() or d.has("field"):return false
	var seen:Dictionary={}
	for r in d.changes:
		if not r is Dictionary or r.size()!=5 or not r.get("uid") is String or seen.has(r.uid) or r.get("axis")!=stage_spec[0] or not r.get("ability") is String:return false
		var delta:int=int(stage_spec[1])*(-1 if r.ability=="CONTRARY" else 2 if r.ability=="SIMPLE" else 1)
		if r.get("delta")!=delta or not r.get("change") is Dictionary:return false
		seen[r.uid]=true
	return true

static func validate_max_effects(events:Array)->bool:
	var actions:Dictionary={};var settled:Dictionary={};var effects:Dictionary={}
	for e in events:
		var d:Dictionary=e.data
		if e.kind=="dynamax_action_settled":
			settled[str(d.get("session",""))+"|"+e.uid+"|"+str(int(d.get("serial",0)))]=d
		elif e.kind=="battle_action" and d.has("max_conversion"):
			var key:String=d.session+"|"+e.uid+"|"+str(int(d.serial))
			var c:Dictionary=d.max_conversion
			if c.get("base")!=d.move:return false
			if c.get("move")=="MAXGUARD":
				if c.get("type")!="NORMAL" or c.get("power")!=0 or d.get("effect")!="defense" or d.get("rt",{}).get("reason")!="intercept" or not d.rt.has("guard") or not preload("res://runtime/ecology/ecology_skill_program.gd").barrier(d.move):return false
			elif (MAX_NAMES.get(c.get("type",""))!=c.get("move") and (not gmax_supported(c.get("move","")) or gmax_type(c.move)!=c.get("type",""))) or int(d.get("damage",0))<=0 and int(d.get("area_damage",0))<=0 and int(d.get("branch_damage",0))<=0:return false
			if settled.has(key):
				if settled[key].get("converted")!=c or settled[key].get("attack")!=d.rt.attack:return false
			elif events.size()<500:return false
			if c.get("move")!="MAXGUARD":actions[key]=d
		elif e.kind=="dynamax_effect_applied":
			var key:String=str(d.get("session",""))+"|"+e.uid+"|"+str(int(d.get("serial",0)))
			if effects.has(key) or not valid_max_effect(d):return false
			if actions.has(key):
				var action:Dictionary=actions[key]
				if action.max_conversion.move!=d.move or action.rt.attack!=d.attack or action.rt.tick!=d.tick:return false
			elif events.size()<500:return false
			effects[key]=true
	for key in actions:
		if not effects.has(key):return false
	return true

static func candy(w,owner:String,uid:String,item:String)->Dictionary:
	var a:Dictionary=w.animals.get(uid,{})
	var b=w.Trainer.bag(w,owner)
	if not CANDIES.has(item) or w.biology_pending() or a.is_empty() or b==null or not w.Trainer.owned(a,owner) or w.Trainer.stored(a) or not a.alive or a.is_egg or a.species_id=="HUMAN" or w.duel_of(uid)!="":return {"ok":false,"reason":"invalid_target"}
	var before:=int(a.get("dynamax_level",0))
	if before>=10 or not b.remove(item,1):return {"ok":false,"reason":"unavailable"}
	a.dynamax_level=mini(10,before+int(CANDIES[item]))
	w.trainers[owner].bag=b.snapshot()
	w.event("dynamax_level_changed",uid,{"trainer":owner,"item":item,"before":before,"after":a.dynamax_level})
	return {"ok":true,"reason":"trained"}

static func near_den(w,a:Dictionary)->bool:
	if a.has("underground"):
		return w.caves.get(a.underground.cave,{}).get("expedition",{}).get("mode","") in ["dynamax","adventure"]
	var at:Vector2i=w.pos(a.cell)
	for c in w.caves.values():
		if c.get("expedition",{}).get("mode","") not in ["dynamax","adventure"] or c.get("portals",[]).is_empty():continue
		var mouth:Vector2i=w.pos(c.portals[0].surface)
		if w.region_id(at)==w.region_id(mouth) and w.distance(at,mouth)<=DEN_SURFACE_REACH:return true
	return false

# Preserve the shared cave gate until the original Combat journal admits
# underground hostile groups. Never activate a form in an unloadable duel.
static func max_venue(w,s:Dictionary,a:Dictionary)->bool:
	if a.has("rt_air") or a.has("rt_jump"):return false
	if not s.has("cave"):
		if a.has("underground"):return false
		if s.get("airborne_combat",false):
			if not s.get("spatial_bout",false) and not s.get("water_combat",false):return false
			var at:Vector3=w.Motor.point3(w,a)
			if at.z<0.0:return w.Realtime.AirSkill.Water.ready(a)
			if at.z>0.001 or a.has("rt_space"):return false
			return w.Entities.surface_passable(w,a,w.pos(a.cell))
		return not a.has("rt_space")
	if s.get("airborne_combat",false) or a.has("rt_space"):return false
	if not w.Combat.get_script_constant_map().get("CAVE_HOSTILE_GROUP_READY",false) or not s.get("group",false) or not s.get("hostile",false) or a.get("underground",{}).get("cave","")!=s.cave or not w.caves.has(s.cave):return false
	for uid in s.ids:
		if w.animals.get(uid,{}).get("underground",{}).get("cave","")!=s.cave:return false
	return w.Caves.floor_clear(w.caves[s.cave],a,w.Motor.point(a))
static func can_dynamax(w,s:Dictionary,a:Dictionary,owner:String)->bool:
	if owner=="" or not w.Trainer.owned(a,owner) or w.Trainer.contained(a) or not a.alive or a.hp<=0 or a.species_id=="HUMAN" or a.is_egg or a.has("battle_transform") or a.has("battle_trait") or a.has("body_shape"):return false
	if s.get("phase")!="realtime" or a.uid not in s.ids or s.rt.ending!="" or s.rt.get("retired",{}).has(a.uid) or s.rt.get("special_forms",{}).has(a.uid):return false
	var m:Dictionary=s.rt.motors.get(a.uid,{})
	if m.get("phase")!="ready" or not m.get("attack",{}).is_empty() or m.get("stun",0)>0:return false
	if a.base_species in ["ZACIAN","ZAMAZENTA","ETERNATUS"] or not max_venue(w,s,a) or not near_den(w,a):return false
	for row in s.rt.get("special_forms",{}).values():
		if row.get("trainer")==owner:return false
	var b=w.Trainer.bag(w,owner)
	return b!=null and b.quantity("DYNAMAXBANDS")>0

static func max_count(s:Dictionary,uid:String)->int:
	return int(s.get("rt",{}).get("max_actions",{}).get(uid,0))

static func is_max_active(s:Dictionary,uid:String,p:Dictionary)->bool:
	return p.get("kind")=="dynamax" and (int(p.limit)==0 or max_count(s,uid)<int(p.limit))

static func projected_scale(w,a:Dictionary,form:String="")->float:
	var at:Vector3=w.Motor.point3(w,a)
	for scale in SCALE_OPTIONS:
		var probe:=a.duplicate(false)
		if form!="":probe.special_form_id=form
		probe.dynamax_scale=scale
		var geom:Array=[w.SpatialMotion.volume(probe),w.SpatialMotion.projection_body(probe),w.SpatialMotion.core_volume(probe),w.Profiles.Size.inertia(probe,w.Profiles.get_profile(probe))]
		if w.Motor.clear3(w,probe,at,at,geom):return float(scale)
	return 0.0

# Derived geometry cache: authoritative state lives in the native duel.
static func refresh_body(w,a:Dictionary)->void:
	var p:=state(w,a)
	var wanted:float=float(p.get("scale",1.0)) if p.get("kind")=="dynamax" else 1.0
	var indexed:Dictionary=w.get_meta("dynamax_projected",{})
	var form:String=str(p.get("form","")) if p.get("kind") in ["mega","dynamax"] else ""
	if wanted>1.0 or form!="":indexed[a.uid]=true
	else:indexed.erase(a.uid)
	var previous:String=str(a.get("special_form_id",""))
	if previous!=form:
		if form=="":a.erase("special_form_id")
		else:a.special_form_id=form
		w.geometry_shape_cache.erase(a.uid);w.motion_grid.clear();w.motion_index_cache={}
	if float(a.get("dynamax_scale",1.0))!=wanted:
		if wanted>1.0:a.dynamax_scale=wanted
		else:a.erase("dynamax_scale")
		w.geometry_shape_cache.erase(a.uid);w.motion_grid.clear();w.motion_index_cache={}
	if indexed.is_empty():
		if w.has_meta("dynamax_projected"):w.remove_meta("dynamax_projected")
	else:w.set_meta("dynamax_projected",indexed)
	if previous!="" and form=="" and not BattleForms.ROWS.get(previous,{}).has("gmax_move"):w.event("special_form_visual_ended",a.uid,{"form":{"kind":"mega","id":previous}})

static func refresh_all(w)->void:
	if not w.has_meta("dynamax_projected"):return
	for uid in w.get_meta("dynamax_projected",{}).keys():
		if w.animals.has(uid):refresh_body(w,w.animals[uid])
		else:
			var indexed:Dictionary=w.get_meta("dynamax_projected",{})
			indexed.erase(uid)
			w.set_meta("dynamax_projected",indexed)

static func rebuild_projection_index(w)->void:
	var indexed:Dictionary={}
	for s in w.duels.values():
		for uid in s.get("rt",{}).get("special_forms",{}):
			if (is_max_active(s,uid,s.rt.special_forms[uid]) or s.rt.special_forms[uid].get("kind")=="mega") and not s.rt.get("retired",{}).has(uid) and w.animals.get(uid,{}).get("hp",0)>0:indexed[uid]=true
	if w.has_meta("dynamax_projected"):w.remove_meta("dynamax_projected")
	if not indexed.is_empty():w.set_meta("dynamax_projected",indexed)

static func activate_dynamax(w,s:Dictionary,a:Dictionary,owner:String)->Dictionary:
	if not can_dynamax(w,s,a,owner):return {"ok":false,"reason":"dynamax_unavailable"}
	return start_max(w,s,a,owner,MAX_LIMIT,int(a.get("dynamax_level",0)))

static func start_max(w,s:Dictionary,a:Dictionary,owner:String,limit:int,level:int)->Dictionary:
	if not max_venue(w,s,a):return {"ok":false,"reason":"no_space"}
	var form:=gmax_form(a) if a.get("gigantamax_factor",false) else ""
	if a.get("gigantamax_factor",false) and form=="":return {"ok":false,"reason":"gmax_unavailable"}
	var scale:=projected_scale(w,a,form)
	if scale<=1.0:return {"ok":false,"reason":"no_space"}
	var p:Dictionary={"kind":"dynamax","type":"","original":native_types(w,a).duplicate(),"trainer":owner,"tick":int(s.rt.ticks),"scale":scale,"level":level,"limit":limit}
	if form!="":p.form=form
	if not s.rt.has("special_forms"):s.rt.special_forms={}
	s.rt.special_forms[a.uid]=p
	refresh_body(w,a)
	w.event("special_form_activated",a.uid,{"session":s.id,"form":p.duplicate(true)})
	return {"ok":true,"uid":a.uid,"reason":"accepted"}

static func hp_factor(w,a:Dictionary)->float:
	var p:=state(w,a)
	return 1.5+0.05*float(p.level) if p.get("kind")=="dynamax" else 1.0

# Keep one canonical HP balance. Normalize direct damage by enlarged capacity.
static func normalized_damage(w,a:Dictionary,amount:int)->int:
	var factor:=hp_factor(w,a)
	return maxi(1,roundi(float(amount)/factor)) if factor>1.0 and amount>0 else amount

# Gen 8 fixed base-power thresholds; variable power and status moves remain
# native until their separate conversion semantics are integrated.
static func max_move(w,a:Dictionary,program:Dictionary)->Dictionary:
	if state(w,a).get("kind")!="dynamax" or program.is_empty() or not w.Realtime.Program.native_valid(w,program):return {}
	var move:String=program.base
	var row:Dictionary=w.individual.catalog.get_record("moves",move)
	if int(row.get("category",2))==2 and w.Realtime.Program.barrier(move):return {"move":"MAXGUARD","type":"NORMAL","power":0,"base":move}
	if int(row.get("category",2))==2 or int(row.get("base_damage",0))<1 or w.Realtime.Program.Registry.COMBOS.has(move) or not convertible_power(w,move):return {}
	var source:Dictionary=ZData.MOVES.get(move,{})
	var override:int=int(source.get("max_power",0))
	if int(row.get("base_damage",0))<2 and override<2:return {}
	# The original native move selects the Max type. Aerilate and Ion
	# Deluge must not rewrite the already converted Max move.
	var mix:Dictionary=program.get("mix",{})
	if mix.size()!=1:return {}
	var typ:String=mix.keys()[0]
	if not MAX_NAMES.has(typ):return {}
	var bp:int=row.base_damage
	var i:int=0 if bp<=40 else 1 if bp<=50 else 2 if bp<=60 else 3 if bp<=70 else 4 if bp<=100 else 5 if bp<=140 else 6
	var table:Array=[70,75,80,85,90,95,100] if typ in ["FIGHTING","POISON"] else [90,100,110,120,130,140,150]
	var f:Dictionary=BattleForms.ROWS.get(state(w,a).get("form",""),{})
	var name:String=str(f.gmax_move) if f.get("gmax_type","")==typ else str(MAX_NAMES[typ])
	return {"move":name,"type":typ,"power":override if override>0 else table[i],"base":move}

# Query the real paid attack, including its terminal receipt after the third
# Max action has ended. No prediction or extra resource ledger.
static func damage_conversion(w,a:Dictionary,recipe:Dictionary)->Dictionary:
	var z:=z_active(w,a,str(recipe.get("base","")))
	if not z.is_empty():return z if int(z.get("power",0))>0 else {}
	var converted:=max_move(w,a,recipe)
	return converted if int(converted.get("power",0))>0 else {}

static func paid_conversion(w,s:Dictionary,a:Dictionary,move:String)->Dictionary:
	var attack:Dictionary=s.get("rt",{}).get("motors",{}).get(a.uid,{}).get("attack",{})
	if attack.is_empty():return {}
	var z:=z_active(w,a,move)
	if not z.is_empty():return z if int(z.get("power",0))>0 else {}
	if s.get("rt",{}).get("special_forms",{}).get(a.uid,{}).get("kind")!="dynamax":return {}
	var converted:=damage_conversion(w,a,attack.get("program",{}))
	if not converted.is_empty():return converted
	# Third Max action may have ended the form before item/ability hooks.
	for e in w.recent_events("dynamax_action_settled"):
		if e.uid==a.uid and e.data.session==s.id and e.data.attack==attack.id and int(e.data.converted.get("power",0))>0:return e.data.converted
	return {}

static func converted_attack(w,s:Dictionary,a:Dictionary,move:String)->bool:
	return not paid_conversion(w,s,a,move).is_empty()

# Showdown's actual exclusive Z flags; ordinary Z/Max are non-contact.
static func conversion_contact(c:Dictionary)->bool:
	return c.get("move","") in ["CATASTROPIKA","PULVERIZINGPANCAKE","MALICIOUSMOONSAULT","SOULSTEALING7STARSTRIKE","LETSSNUGGLEFOREVER","SEARINGSUNRAZESMASH"]

static func conversion_sound(c:Dictionary)->bool:
	return c.get("move","")=="CLANGOROUSSOULBLAZE"

static func settle_max(w,s:Dictionary,a:Dictionary,attack:Dictionary,receipt:Dictionary)->void:
	var p:=state(w,a)
	if p.get("kind")!="dynamax":return
	var recipe:Dictionary=attack.get("program",{})
	if recipe.is_empty():recipe=w.Realtime.Program.native_recipe(w,str(receipt.move))
	var converted:=max_move(w,a,recipe)
	if not s.rt.has("max_actions"):s.rt.max_actions={}
	var prior:=max_count(s,a.uid)
	if not converted.is_empty() and (int(receipt.get("damage",0))>0 or int(receipt.get("area_damage",0))>0 or int(receipt.get("branch_damage",0))>0 or converted.move=="MAXGUARD" and receipt.get("effect")=="defense" and receipt.get("rt",{}).get("reason")=="intercept"):
		receipt.max_conversion=converted.duplicate(true)
	var next:=prior+1
	s.rt.max_actions[a.uid]=next
	w.event("dynamax_action_settled",a.uid,{"session":s.id,"attack":int(attack.id),"serial":int(receipt.serial),"before":prior,"after":next,"converted":converted,"hit":int(receipt.get("damage",0))>0})
	if p.limit>0 and next>=p.limit:
		# Keep the old geometry until the final contact receipt is stamped.
		w.event("special_form_ended",a.uid,{"session":s.id,"kind":"dynamax","reason":"three_actions","attack":int(attack.id)})

# Historic contact proofs reconstruct the same geometry through the existing
# body_form witness, without adding a new collision or proof validator.
static func stamp_geometry(w,kind:String,uid:String,d:Dictionary)->void:
	var first:String=d.get("attacker","") if kind=="hit" else uid
	var second:String=uid if kind=="hit" else d.get("target","")
	var a:Dictionary=w.animals.get(first,{})
	var b:Dictionary=w.animals.get(second,{})
	if not a.has("dynamax_scale") and not b.has("dynamax_scale"):return
	var prior:Array=d.get("body_form",[100,100])
	if a.has("dynamax_scale"):prior[0]={"dynamax_scale":a.dynamax_scale}
	if b.has("dynamax_scale"):prior[1]={"dynamax_scale":b.dynamax_scale}
	d.body_form=prior

static func validate_geometry(events:Array)->bool:
	var forms:Dictionary={}
	var ends:Dictionary={}
	for e in events:
		var d:Dictionary=e.data
		var session:String=str(d.get("session",""))
		if e.kind in ["special_form_activated","special_form_relinked"] and d.get("form",{}).get("kind")=="dynamax":
			var scale:Variant=d.form.get("scale")
			if scale not in SCALE_OPTIONS:return false
			forms[session+"|"+e.uid]=scale
		elif e.kind=="special_form_ended" and d.get("kind")=="dynamax":
			ends[session+"|"+e.uid]=int(d.get("attack",0))
		elif e.kind in ["hit","battle_action","skill_area_contact"] and d.has("body_size"):
			var ids:Array=[d.get("attacker","") if e.kind=="hit" else e.uid,e.uid if e.kind=="hit" else d.get("target","")]
			var witness:Array=d.get("body_form",[100,100])
			if witness.size()!=2:return false
			for i in range(2):
				var v:Variant=witness[i]
				if not v is Dictionary or not v.has("dynamax_scale"):continue
				var key:String=session+"|"+str(ids[i])
				if v.dynamax_scale not in SCALE_OPTIONS or (forms.has(key) and forms[key]!=v.dynamax_scale) or (not forms.has(key) and events.size()<500):return false
				if ends.has(key) and (i!=0 or int(d.get("rt",{}).get("attack",-1))!=ends[key]):return false
	return true

static func trainer_body(w,owner:String)->Dictionary:
	if owner.begins_with("trainer:human:"):return w.animals.get(owner.trim_prefix("trainer:human:"),{})
	if owner!=w.Trainer.PLAYER:return {}
	var a:Dictionary=w.animals.get(w.get_meta("native_player_uid",""),{})
	if not a.is_empty() and a.get("player_avatar",false):return a
	for row in w.animals.values():
		if row.get("player_avatar",false):return row
	return {}

static func charged(w,owner:String)->bool:
	return not trainer_body(w,owner).get("tera_orb_spent",false)

static func shard_type(w,id:String)->String:
	for flag in w.individual.catalog.get_record("items",id).get("flags",[]):
		var f:String=str(flag)
		if f.begins_with("TeraShard_") and f.trim_prefix("TeraShard_") in TERA_TYPES:return f.trim_prefix("TeraShard_")
	return ""

static func change_type(w,owner:String,uid:String,id:String)->Dictionary:
	var t:=shard_type(w,id)
	var a:Dictionary=w.animals.get(uid,{})
	var b=w.Trainer.bag(w,owner)
	if w.biology_pending() or t=="" or a.is_empty() or b==null or not w.Trainer.owned(a,owner) or w.Trainer.stored(a) or not a.alive or a.is_egg or a.hp<=0 or a.species_id=="HUMAN" or w.duel_of(uid)!="":return {"ok":false,"reason":"invalid_target"}
	if tera_type(w,a)==t:return {"ok":false,"reason":"same_type"}
	if not b.remove(id,SHARD_COST):return {"ok":false,"reason":"insufficient_shards"}
	var before:=tera_type(w,a)
	a.tera_type=t
	w.trainers[owner].bag=b.snapshot()
	w.event("tera_type_changed",uid,{"trainer":owner,"from":before,"type":t,"item":id,"amount":SHARD_COST})
	return {"ok":true,"reason":"changed","type":t}

static func owner_active(w,owner:String)->bool:
	for s in w.duels.values():
		for uid in s.get("rt",{}).get("special_forms",{}):
			if not s.rt.get("retired",{}).has(uid) and s.rt.special_forms[uid].get("trainer","")==owner:return true
	return false

static func recharge(w,owner:String)->Dictionary:
	var a:=trainer_body(w,owner)
	if w.biology_pending() or a.is_empty() or not a.alive or a.hp<=0 or w.duel_of(a.uid)!="" or not has_orb(w,owner) or charged(w,owner) or owner_active(w,owner):return {"ok":false,"reason":"unavailable"}
	var at:Vector2i=w.pos(a.cell)
	var buildings=w.Entities.Buildings
	var source:=""
	if a.has("underground"):
		var u:Dictionary=a.underground
		var c:Dictionary=w.caves.get(u.get("cave",""),{})
		var e:Dictionary=c.get("expedition",{})
		# A logical tile may still be the old tile while its reserved motion
		# is leaving the crystal. Require the actual settled point, and compare
		# normalized coordinates (the canonical journal may decode numbers as floats).
		if e.get("mode")=="tera" and e.get("rewarded",false) and not e.get("goals",[]).is_empty() and not u.has("motion") and not u.has("point_goal") and w.Caves.coord(u.get("cell")) and w.Caves.coord(e.goals.back()) and w.Caves.pos(u.cell)==w.Caves.pos(e.goals.back()) and w.Motor.point(a).distance_to(Vector2(w.Caves.pos(e.goals.back()))*32.0)<0.01 and a.energy>=5.0:
			source=c.id
			w.Profiles.Size.pay_energy(a,float(a.energy)-5.0)
	else:
		for r in w.resources.values():
			if not buildings.is_building(r) or not buildings.near(w,r,at):continue
			if buildings.TYPES[buildings.type_of(r)].get("service","")=="heal" and buildings.power_active(w,r) and buildings.same_level(w,r,owner):
				source=r.id;break
	if source=="":return {"ok":false,"reason":"needs_powered_healer_or_tera_crystal"}
	a.erase("tera_orb_spent")
	w.event("tera_orb_recharged",a.uid,{"trainer":owner,"source":source})
	return {"ok":true,"reason":"charged"}

static func state(w,a:Dictionary)->Dictionary:
	var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	if s.get("phase","")!="realtime" or s.get("rt",{}).get("retired",{}).has(a.uid):return {}
	var p:Dictionary=s.rt.get("special_forms",{}).get(a.uid,{})
	if p.get("kind") in ["dynamax","mega"] and (not a.alive or a.hp<=0):return {}
	if p.get("kind")=="dynamax" and not is_max_active(s,a.uid,p):return {}
	return p

static func native_types(w,a:Dictionary)->Array:
	return w.individual.catalog.get_record("species",str(a.species_id)).get("types",[])

static func tera_type(w,a:Dictionary)->String:
	var types:=native_types(w,a)
	var t:String=str(a.get("tera_type",types[0] if not types.is_empty() else ""))
	return t if t in TERA_TYPES else ""

static func has_orb(w,owner:String)->bool:
	var b=w.Trainer.bag(w,owner)
	return b!=null and ORBS.any(func(id):return b.quantity(id)>0)

static func can_tera(w,s:Dictionary,a:Dictionary,owner:String)->bool:
	if owner=="" or not w.Trainer.owned(a,owner) or w.Trainer.contained(a) or not a.alive or a.hp<=0 or a.species_id=="HUMAN" or a.is_egg or a.has("battle_transform") or a.has("battle_trait") or a.has("body_shape"):return false
	if s.get("phase")!="realtime" or a.uid not in s.ids or s.rt.ending!="" or s.rt.get("retired",{}).has(a.uid):return false
	var m:Dictionary=s.rt.motors.get(a.uid,{})
	if m.get("phase")!="ready" or not m.get("attack",{}).is_empty() or m.get("stun",0)>0:return false
	if tera_type(w,a)=="" or not has_orb(w,owner) or not charged(w,owner):return false
	for row in s.rt.get("special_forms",{}).values():
		if row.get("trainer")==owner:return false
	return true

static func activate_tera(w,s:Dictionary,a:Dictionary,owner:String)->Dictionary:
	if not can_tera(w,s,a,owner):return {"ok":false,"reason":"tera_unavailable"}
	var body:=trainer_body(w,owner)
	if not body.is_empty():body.tera_orb_spent=true
	return activate(w,s,a,owner,tera_type(w,a))

static func activate(w,s:Dictionary,a:Dictionary,owner:String,t:String)->Dictionary:
	var p:Dictionary={"kind":"tera","type":t,"original":native_types(w,a).duplicate(),"trainer":owner,"tick":int(s.rt.ticks)}
	if not s.rt.has("special_forms"):s.rt.special_forms={}
	s.rt.special_forms[a.uid]=p
	w.event("special_form_activated",a.uid,{"session":s.id,"form":p.duplicate(true)})
	return {"ok":true,"uid":a.uid,"reason":"accepted"}

static func activate_wild(w,s:Dictionary,a:Dictionary,kind:String,t:String="")->Dictionary:
	if kind not in ["tera","dynamax"] or s.get("phase")!="realtime" or a.uid not in s.ids or s.rt.ending!="" or a.get("custody")!="wild" or not a.alive or a.hp<=0 or a.is_egg or a.species_id=="HUMAN" or a.has("battle_trait") or a.has("battle_transform") or a.has("body_shape") or s.rt.get("special_forms",{}).has(a.uid):return {"ok":false,"reason":"unavailable"}
	var guardian:=false
	for c in w.caves.values():
		var e:Dictionary=c.get("expedition",{})
		if e.get("guardian","")==a.uid and (e.get("mode")=="tera" if kind=="tera" else e.get("mode") in ["dynamax","adventure"]) and e.get("guardian_issued",false):
			guardian=true;break
	if not guardian:return {"ok":false,"reason":"not_guardian"}
	if kind=="dynamax":return start_max(w,s,a,"",0,10)
	if not a.has("tera_type") and t in TERA_TYPES:a.tera_type=t
	t=tera_type(w,a)
	if t=="":return {"ok":false,"reason":"invalid_type"}
	return activate(w,s,a,"",t)

static func used_types(w,a:Dictionary)->Dictionary:
	var s:Dictionary=w.duels.get(w.duel_of(a.uid),{})
	return s.get("rt",{}).get("stellar_used",{}).get(a.uid,{})

static func stab(p:Dictionary,t:String,adaptability:bool,used:Dictionary={})->float:
	var original:bool=t in p.get("original",[])
	if p.get("type")=="STELLAR":
		if not used.has(t):return 2.0 if original else 1.2
		return 1.5 if original else 1.0
	if t==p.get("type",""):return (2.25 if original else 2.0) if adaptability else (2.0 if original else 1.5)
	return 1.5 if original else 1.0

# Resolve once per paid, terminal damaging action, not per prediction or
# visual frame. Multiple impacts belonging to one action share the boost.
static func settle_stellar(w,s:Dictionary,a:Dictionary,attack:Dictionary,receipt:Dictionary)->void:
	var p:=state(w,a)
	if p.get("type")!="STELLAR" or not a.alive or a.hp<=0:return
	var damage:bool=int(receipt.get("damage",0))>0 or int(receipt.get("area_damage",0))>0 or int(receipt.get("combo_damage",0))>0 or int(receipt.get("branch_damage",0))>0 or w.Realtime.Program.demonstrated_damage(receipt)
	if not damage:return
	var recipe:Dictionary=attack.get("program",{})
	if recipe.is_empty():recipe=w.Realtime.Program.native_recipe(w,str(receipt.get("move","")))
	if recipe.is_empty():return
	# The Stellar attack's terminal receipt owns both element consumption
	# and the self-stage change, including the case of a second Tera Blast
	# whose element has already been spent. Never replay the same attack.
	if recipe.base=="TERABLAST":
		for previous in w.recent_events("stellar_action_settled"):
			if previous.uid==a.uid and previous.data.session==s.id and (int(previous.data.attack)==int(attack.id) or int(previous.data.serial)==int(receipt.serial)):return
	if not s.rt.has("stellar_used"):s.rt.stellar_used={}
	if not s.rt.stellar_used.has(a.uid):s.rt.stellar_used[a.uid]={}
	var used:Dictionary=s.rt.stellar_used[a.uid]
	var newly:Array=[]
	for t in w.Realtime.Program.damage_mix(w,a,recipe):
		if t not in TERA_TYPES or used.has(t):continue
		used[t]=int(attack.id);newly.append(t)
	var drops:Dictionary={}
	if recipe.base=="TERABLAST":
		var m:Dictionary=s.rt.motors[a.uid]
		var ability:String=w.Realtime.TransformSkill.ability(a,w)
		var delta:float=1.0 if ability=="CONTRARY" else -2.0 if ability=="SIMPLE" else -1.0
		for axis in ["attack","special_attack"]:drops[axis]=w.Realtime.Secondary.adjust(s,m,axis,delta)
	if not newly.is_empty() or not drops.is_empty():w.event("stellar_action_settled",a.uid,{"session":s.id,"attack":int(attack.id),"serial":int(receipt.serial),"tick":int(receipt.rt.tick),"types":newly,"drops":drops,"move":str(recipe.base),"ability":w.Realtime.TransformSkill.ability(a,w)})

static func base_power(w,a:Dictionary,value:float,move:String,program:Dictionary)->float:
	var z:=z_active(w,a,move)
	if int(z.get("power",0))>0:return float(z.power)
	var p:=state(w,a)
	if p.is_empty():return value
	if program.is_empty() and move=="TACKLE":program=w.Realtime.Program.native_recipe(w,move)
	if p.get("kind")=="dynamax":
		var converted:=max_move(w,a,program)
		return float(converted.get("power",value))
	if p.get("kind")!="tera":return value
	if program.is_empty() or not w.Realtime.Program.native_valid(w,program):return value
	if move=="TERABLAST" and p.type=="STELLAR":return 100.0
	var mix:Dictionary=w.Realtime.Program.damage_mix(w,a,program)
	if mix.size()!=1:return value
	var t:String=mix.keys()[0]
	var eligible:bool=t==p.type if p.type!="STELLAR" else not used_types(w,a).has(t)
	if not eligible or value>=60.0 or value<=0.0:return value
	var row:Dictionary=w.individual.catalog.get_record("moves",move)
	# Native fixed-power moves only: variable-power and priority/multi-hit
	# moves keep their existing exact executors until individually ported.
	if int(row.get("category",2))==2 or int(row.get("priority",0))>0 or int(row.get("base_damage",0))<2 or w.Realtime.Program.Registry.COMBOS.has(move) or str(row.get("function_code","")).begins_with("HitTwo") or str(row.get("function_code","")).begins_with("HitThree") or w.Realtime.Program.Registry.POWER_RULES.has(move):return value
	return maxf(60.0,value)

# Group topology is allowed to change without a new activation or resource
# charge. Carry only forms of members still present, not retired actors.
static func carry(s:Dictionary,out:Dictionary)->void:
	for owner in s.get("rt",{}).get("z_used",{}):out["@z:"+owner]={"z":s.rt.z_used[owner].duplicate(true),"source":s.id}
	for uid in s.get("rt",{}).get("special_forms",{}):
		if s.rt.get("retired",{}).has(uid):continue
		out[uid]={"form":s.rt.special_forms[uid].duplicate(true),"used":s.rt.get("stellar_used",{}).get(uid,{}).keys(),"max_count":max_count(s,uid),"source":s.id}

static func relink(w,s:Dictionary,prior:Dictionary)->void:
	for owner in prior:
		if not str(owner).begins_with("@z:"):continue
		var row:Dictionary=prior[owner]
		if not s.ids.any(func(uid):return w.animals[uid].get("trainer_id","")==row.z.trainer):continue
		if not s.rt.has("z_used"):s.rt.z_used={}
		s.rt.z_used[row.z.trainer]=row.z.duplicate(true)
		w.event("z_power_relinked",row.z.uid,{"session":s.id,"source":row.source,"row":row.z.duplicate(true)})
	for uid in s.ids:
		if not prior.has(uid) or not w.animals.has(uid):continue
		var a:Dictionary=w.animals[uid]
		if not a.alive or a.hp<=0:continue
		var row:Dictionary=prior[uid]
		var p:Dictionary=row.form.duplicate(true)
		p.tick=int(s.rt.ticks)
		if not s.rt.has("special_forms"):s.rt.special_forms={}
		s.rt.special_forms[uid]=p
		if not row.used.is_empty():
			if not s.rt.has("stellar_used"):s.rt.stellar_used={}
			s.rt.stellar_used[uid]={}
			for t in row.used:s.rt.stellar_used[uid][t]=0
		if p.kind=="dynamax":
			if not s.rt.has("max_actions"):s.rt.max_actions={}
			s.rt.max_actions[uid]=int(row.max_count)
			refresh_body(w,a)
		elif p.kind=="mega":refresh_body(w,a)
		w.event("special_form_relinked",uid,{"session":s.id,"source":row.source,"form":p.duplicate(true),"used":row.used.duplicate(),"max_count":int(row.max_count)})
		if p.kind=="mega" and BattleForms.ROWS[p.form].ability=="TRACE":w.Realtime.TransformSkill.trace_entry(w,s,a)

# New Stellar receipts carry a base move. Match them to the actual paid
# terminal attack, not a visual burst, a prediction or a crafted repeat.
# Legacy saves did not record the move and retain their prior validation.
static func validate_stellar(w,events:Array)->bool:
	var actions:Dictionary={}
	var seen:Dictionary={}
	var serials:Dictionary={}
	for e in events:
		if e.kind!="battle_action":continue
		var d:Dictionary=e.data
		var rt:Dictionary=d.get("rt",{})
		if not rt.has("attack"):continue
		actions[str(d.get("session",""))+"|"+e.uid+"|"+str(int(rt.attack))]=d
	for e in events:
		if e.kind!="stellar_action_settled":continue
		var d:Dictionary=e.data
		if not d.get("move") is String:continue
		if not d.get("session") is String or not w.Combat.integral(d.get("attack")) or not w.Combat.integral(d.get("serial")) or not w.Combat.integral(d.get("tick")) or d.attack<=0 or d.serial<=0:return false
		var key:String=d.session+"|"+e.uid+"|"+str(int(d.attack))
		var serial_key:String=d.session+"|"+e.uid+"|"+str(int(d.serial))
		if seen.has(key) or serials.has(serial_key) or not d.get("types") is Array or not d.get("drops") is Dictionary:return false
		seen[key]=true;serials[serial_key]=true
		var types:Dictionary={}
		for t in d.types:
			if t not in TERA_TYPES or types.has(t):return false
			types[t]=true
		if d.move=="TERABLAST":
			if d.drops.size()!=2:return false
		elif not d.drops.is_empty() or d.types.is_empty():return false
		var hit:Dictionary=actions.get(key,{})
		if hit.is_empty():
			if events.size()<500:return false
		elif hit.get("move")!=d.move or int(hit.get("serial",-1))!=int(d.serial) or int(hit.get("rt",{}).get("tick",-1))!=int(d.tick) or not (int(hit.get("damage",0))>0 or int(hit.get("area_damage",0))>0 or int(hit.get("combo_damage",0))>0 or int(hit.get("branch_damage",0))>0 or w.Realtime.Program.demonstrated_damage(hit)):return false
	return true

static func valid_history(w,duels:Dictionary,actors:Dictionary,events:Array)->bool:
	if not validate_geometry(events) or not validate_max_effects(events) or not validate_z(w,duels,actors,events) or not validate_stellar(w,events):return false
	var active:Dictionary={}
	for e in events:
		if e.kind not in ["special_form_activated","special_form_relinked"] or not duels.has(e.data.get("session","")):continue
		var sid:String=e.data.session
		var key:String=sid+"|"+str(e.uid)
		if active.has(key):return false
		active[key]=e.data.get("form",{})
	for s in duels.values():
		var rows:Variant=s.get("rt",{}).get("special_forms",{})
		if not rows is Dictionary:return false
		var owners:Dictionary={}
		for uid in rows:
			if s.get("phase")!="realtime" or uid not in s.ids or not actors.has(uid):return false
			var a:Dictionary=actors[uid]
			var p:Variant=rows[uid]
			if not p is Dictionary or p.get("kind") not in ["tera","dynamax","mega"] or p.get("original")!=native_types(w,a) or p.get("trainer")!=a.get("trainer_id","") or (p.trainer!="" and owners.has(p.trainer)) or not w.Combat.integral(p.get("tick")) or p.tick<0 or p.tick>s.rt.ticks:return false
			if p.kind=="tera" and (p.size()!=5 or p.get("type")!=tera_type(w,a) or p.type not in TERA_TYPES):return false
			if p.kind=="mega":
				var f:Dictionary=BattleForms.ROWS.get(p.get("form",""),{})
				if p.size()!=7 or p.type!="" or f.get("species")!=a.species_id or f.get("stone")!=p.get("stone") or f.get("ability") not in MEGA_ABILITIES or p.trainer=="" or a.held_item!=p.stone:return false
				var projected:String=str(p.form) if a.alive and a.hp>0 and not s.rt.get("retired",{}).has(uid) else ""
				if a.get("special_form_id","")!=projected:return false
			if p.kind=="dynamax":
				if p.size()!=8+int(p.has("form")) or p.type!="" or p.get("scale") not in SCALE_OPTIONS or p.get("limit")!=(0 if p.trainer=="" else MAX_LIMIT) or not w.Combat.integral(p.get("level")) or p.level!=(10 if p.trainer=="" else int(a.get("dynamax_level",0))):return false
				var projected:float=float(p.scale) if is_max_active(s,uid,p) and a.alive and a.hp>0 and not s.rt.get("retired",{}).has(uid) else 1.0
				if float(a.get("dynamax_scale",1.0))!=projected:return false
				if p.has("form") and (not a.get("gigantamax_factor",false) or p.form!=gmax_form(a)):return false
				if a.get("special_form_id","")!=(str(p.get("form","")) if projected>1.0 else ""):return false
			if a.has("battle_transform") or a.has("battle_trait") and (p.kind!="mega" or BattleForms.ROWS.get(p.get("form",""),{}).get("ability")!="TRACE" or a.battle_trait.get("move")!="TRACE"):return false
			var witness:Dictionary=active.get(s.id+"|"+uid,{})
			if (not witness.is_empty() and witness!=p) or (witness.is_empty() and events.size()<500):return false
			if p.trainer!="":owners[p.trainer]=true
		for uid in s.ids:
			if active.has(s.id+"|"+uid) and rows.get(uid,{})!=active[s.id+"|"+uid]:return false
		var counts:Variant=s.get("rt",{}).get("max_actions",{})
		if not counts is Dictionary:return false
		for uid in counts:
			var n:Variant=counts[uid]
			var form:Dictionary=rows.get(uid,{})
			if form.get("kind")!="dynamax" or not w.Combat.integral(n) or n<0 or (form.limit>0 and n>form.limit):return false
			if events.size()<500 and n>0 and not events.any(func(e):return e.uid==uid and e.data.get("session")==s.id and ((e.kind=="dynamax_action_settled" and e.data.get("after")==n) or (e.kind=="special_form_relinked" and e.data.get("max_count")==n))):return false
		var spent:Variant=s.get("rt",{}).get("stellar_used",{})
		if not spent is Dictionary:return false
		for uid in spent:
			if rows.get(uid,{}).get("type")!="STELLAR" or not spent[uid] is Dictionary:return false
			for t in spent[uid]:
				var n:Variant=spent[uid][t]
				if t not in TERA_TYPES or not w.Combat.integral(n) or n<0 or n>s.rt.launched:return false
				if events.size()<500 and not events.any(func(e):return e.uid==uid and e.data.get("session")==s.id and ((n==0 and e.kind=="special_form_relinked" and t in e.data.get("used",[])) or (n>0 and e.kind=="stellar_action_settled" and e.data.get("attack")==n and t in e.data.get("types",[])))):return false
	for uid in actors:
		if actors[uid].has("special_form_id") and not duels.values().any(func(s):return uid in s.ids and s.rt.get("special_forms",{}).get(uid,{}).get("form","")==actors[uid].special_form_id and s.rt.get("special_forms",{}).get(uid,{}).get("kind") in ["mega","dynamax"] and not s.rt.get("retired",{}).has(uid)):return false
		if not actors[uid].has("dynamax_scale"):continue
		if not duels.values().any(func(s):return uid in s.ids and is_max_active(s,uid,s.rt.get("special_forms",{}).get(uid,{})) and not s.rt.get("retired",{}).has(uid)):return false
	return true
