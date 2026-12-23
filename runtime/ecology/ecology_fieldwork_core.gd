extends RefCounted
const Tracks=preload("res://runtime/ecology/ecology_thermal_tracks.gd")
const Items=preload("res://runtime/pokemon_item_use.gd")
const Size=preload("res://runtime/ecology/ecology_size.gd")
const Partner=preload("res://runtime/ecology/ecology_partner.gd")
const BRANCH=["追踪","救护","周旋"]
# branch, name, and optional native action description share one registry.
const TOPICS={
	"trail":{"branch":0,"name":"痕迹与迁徙","domain":"resource","run":"observe_trace","energy":3,"reach":1,"cooldown":180},
	"scout":{"branch":0,"name":"习性与接触","domain":"actor","run":"observe_actor","energy":3,"reach":8,"vertical":true,"observe":true},
	"aid":{"branch":1,"name":"伤病与体征","domain":"actor","run":"treat_actor","energy":6,"reach":1,"medicine":true},
	"nest":{"branch":1,"name":"繁殖与筑巢","domain":"resource","run":"work_nest","energy":6,"reach":1},
	"hunt":{"branch":2,"name":"捕食与周旋","domain":"actor","run":"hunt_actor","energy":12,"reach":3,"cooldown":180,"energy_rank":2,"reach_rank":1,"claim":true,"vertical":true},
	"den":{"branch":0,"name":"地下栖息","domain":"portal","run":"observe_portal","energy":3,"reach":1},
	"watch":{"branch":2,"name":"猎手与猎物","domain":"actor","run":"hunt_actor","energy":3,"reach":8,"cooldown":180,"reach_rank":1,"combat":true,"vertical":true,"observe":true},
	"trade":{"branch":2,"name":"交易与交往"},
	"command":{"branch":2,"name":"实战指挥"},
	"camp":{"branch":0,"name":"野外生存"},
	"bond":{"branch":1,"name":"伙伴照料"},
}
const ENCOUNTERS={
	"evolution":{"label":"刚刚进化的宝可梦","event":"evolution","life":30,"branch":0},
	"hatch":{"label":"刚出生的幼体","event":"hatch","life":60,"branch":1},
	"courtship":{"label":"刚完成求偶的个体","event":"courtship_completed","life":30,"branch":0},
	"rivalry":{"label":"刚发生领地或资源争夺","event":"competition_warning","life":30,"branch":2},
	"migration":{"label":"正在迁徙的宝可梦","event":"regional_migration_started","life":60,"branch":0},
	"colony":{"label":"刚完成族群集体活动","event":"tribe_mission_finished","life":30,"branch":0},
	"reunion":{"label":"曾经帮助过的个体","life":4320,"branch":1},
	"salvage":{"label":"遗落的物资与残骸","life":0,"branch":0},
	"intrusion":{"label":"领地警戒","life":0,"branch":2},
	"fruit":{"label":"成熟野生果源","life":0,"branch":0},
	"raid":{"label":"集体围猎出征","event":"bird_raid_departure","life":360,"branch":2},
	"pack":{"label":"协同捕猎","event":"pack_hunt_started","life":120,"branch":2},
	"stray":{"label":"离群幼体","life":0,"branch":1},
	"weather_escape":{"label":"寒冷或恶劣天气中的避险行动","event":"weather_escape_started","life":60,"branch":0},
	"overlord":{"label":"地区霸主","life":0,"branch":2},
	"war":{"label":"族群冲突","event":"tribe_conflict_intent","life":120,"branch":2},
	"awakening":{"label":"原创技能掌握","event":"skill_mastered","life":120,"branch":2},
	"fallen":{"label":"失势的旧霸主","event":"overlord_fallen","life":1440,"branch":2},
	"ascended":{"label":"新晋霸主","event":"overlord_ascended","life":1440,"branch":2},
	"prodigy":{"label":"以弱胜强的个体","event":"underdog_victory","life":1440,"branch":2},
	"shiny":{"label":"罕见异色个体","life":0,"branch":0},
	"talented":{"label":"与众不同的野生个体","life":0,"branch":0},
	"revenge":{"label":"宿敌追踪","life":0,"branch":2},
	"breach":{"label":"新开掘的地下入口","event":"burrow_escape_opened","life":1440,"branch":0,"site":true},
	"waterway":{"label":"新贯通的地下水道","event":"cave_waterway_opened","life":1440,"branch":0,"site":true},
	"ruin":{"label":"坍塌后的废墟","event":"building_roof_collapsed","life":1440,"branch":0,"site":true},
	"flood":{"label":"漫水现场","event":"surface_spill","life":120,"branch":0,"site":true},
	"exposed_egg":{"label":"失去亲代保护的蛋","life":0,"branch":1},
	"rare_hatch":{"label":"罕见异色幼体刚孵化","event":"hatch","life":180,"branch":1},
	"pursuit_crossing":{"label":"宿敌追至本区","event":"regional_transfer_in","life":360,"branch":2},
	"fire":{"label":"蔓延中的植被火情","event":"vegetation_burned","life":60,"branch":0,"site":true},
	"evacuation":{"label":"灾后迁徙中的宝可梦","event":"hazard_relocation_started","life":360,"branch":0},
	"erosion":{"label":"水流冲蚀后的地形断面","event":"surface_eroded","life":1440,"branch":0,"site":true},
	"forced_landing":{"label":"被迫降落的伤鸟","event":"bird_emergency_landed","life":90,"branch":1},
	"first_flight":{"label":"幼鸟第一次离巢试飞","event":"chick_first_flight","life":120,"branch":0},
	"fission":{"label":"族群分裂与领地重组","event":"tribe_split","life":720,"branch":2},
	"storm_nursery":{"label":"暴风雨损伤的蛋巢","life":0,"branch":1},
	"last_stand":{"label":"濒危猎物的最后抵抗","event":"hunt_contact_started","also":"pack_hunt_started","life":120,"branch":2},
	"rare_hunted":{"label":"异色宝可梦遭到捕猎","event":"hunt_contact_started","also":"pack_hunt_started","life":120,"branch":2},
	"kill_site":{"label":"捕猎后的遗留现场","event":"hunt_kill","life":180,"branch":0,"site":true},
	"succession":{"label":"族群首领争夺战","event":"tribe_challenge","life":180,"branch":2},
}
# Named encounter variants share existing insight subjects.
const EXTRA_ACTIONS={
	"evolution":{"topic":"scout","domain":"actor","run":"witness","energy":3,"reach":8,"observe":true,"vertical":true},
	"hatch":{"topic":"nest","domain":"actor","run":"witness","energy":3,"reach":8,"observe":true,"vertical":true},
	"courtship":{"topic":"scout","domain":"actor","run":"witness","energy":3,"reach":8,"observe":true,"vertical":true},
	"rivalry":{"topic":"watch","domain":"actor","run":"witness","energy":3,"reach":8,"observe":true,"combat":true,"vertical":true},
	"migration":{"topic":"trail","domain":"actor","run":"witness","energy":3,"reach":8,"observe":true,"vertical":true},
	"colony":{"topic":"scout","domain":"actor","run":"witness","energy":3,"reach":8,"observe":true,"vertical":true},
	"reunion":{"topic":"scout","domain":"actor","run":"reunite","energy":3,"reach":3},
	"salvage":{"topic":"camp","domain":"corpse","run":"salvage","energy":3,"reach":1},
	"intrusion":{"topic":"watch","domain":"actor","run":"observe_intrusion","energy":3,"reach":8,"vertical":true,"observe":true},
	"offering":{"topic":"bond","domain":"actor","run":"offer_food","energy":2,"reach":8,"vertical":true,"deferred":true},
	"fruit":{"topic":"camp","domain":"resource","run":"harvest_fruit","energy":3,"reach":1,"deferred":true},
	"raid":{"topic":"watch","domain":"actor","run":"witness","energy":3,"reach":10,"observe":true,"vertical":true,"combat":true},
	"pack":{"topic":"watch","domain":"actor","run":"witness","energy":3,"reach":10,"observe":true,"vertical":true,"combat":true},
	"stray":{"topic":"nest","domain":"actor","run":"observe_live","energy":3,"reach":8,"observe":true,"vertical":true},
	"weather_escape":{"topic":"trail","domain":"actor","run":"witness","energy":3,"reach":8,"observe":true,"vertical":true},
	"overlord":{"topic":"watch","domain":"actor","run":"observe_live","energy":3,"reach":10,"observe":true,"vertical":true},
	"war":{"topic":"watch","domain":"actor","run":"witness","energy":3,"reach":10,"observe":true,"vertical":true,"combat":true},
	"awakening":{"topic":"command","domain":"actor","run":"witness","energy":3,"reach":8,"observe":true,"vertical":true,"combat":true},
	"challenge":{"topic":"command","domain":"actor","run":"challenge_actor","energy":3,"reach":3,"combat":true,"deferred":true},
	"truce":{"topic":"watch","domain":"actor","run":"mediate_conflict","energy":8,"reach":5,"combat":true,"vertical":true},
	"support":{"topic":"command","domain":"actor","run":"support_conflict","energy":3,"reach":5,"combat":true,"deferred":true},
	"fallen":{"topic":"watch","domain":"actor","run":"witness","energy":3,"reach":8,"observe":true,"vertical":true},
	"ascended":{"topic":"watch","domain":"actor","run":"witness","energy":3,"reach":10,"observe":true,"vertical":true},
	"prodigy":{"topic":"command","domain":"actor","run":"witness","energy":3,"reach":8,"observe":true,"vertical":true},
	"shiny":{"topic":"scout","domain":"actor","run":"observe_live","energy":3,"reach":8,"observe":true,"vertical":true},
	"talented":{"topic":"scout","domain":"actor","run":"observe_live","energy":3,"reach":8,"observe":true,"vertical":true},
	"revenge":{"topic":"watch","domain":"actor","run":"observe_live","energy":3,"reach":8,"observe":true,"vertical":true},
	"breach":{"topic":"den","domain":"site","run":"observe_site","energy":3,"reach":1},
	"waterway":{"topic":"den","domain":"site","run":"observe_site","energy":3,"reach":1},
	"ruin":{"topic":"camp","domain":"site","run":"observe_site","energy":3,"reach":1},
	"flood":{"topic":"camp","domain":"site","run":"observe_site","energy":3,"reach":1},
	"exposed_egg":{"topic":"nest","domain":"egg","run":"protect_egg","energy":5,"reach":2,"vertical":true},
	"adopt_egg":{"topic":"nest","domain":"egg","run":"protect_egg","energy":5,"reach":2,"vertical":true},
	"rare_hatch":{"topic":"scout","domain":"actor","run":"witness","energy":3,"reach":8,"observe":true,"vertical":true},
	"pursuit_crossing":{"topic":"watch","domain":"actor","run":"witness","energy":3,"reach":8,"observe":true,"vertical":true},
	"fire":{"topic":"camp","domain":"site","run":"observe_site","energy":3,"reach":1},
	"evacuation":{"topic":"trail","domain":"actor","run":"witness","energy":3,"reach":8,"observe":true,"vertical":true},
	"erosion":{"topic":"camp","domain":"site","run":"observe_site","energy":3,"reach":1},
	"forced_landing":{"topic":"aid","domain":"actor","run":"witness","energy":3,"reach":8,"observe":true,"vertical":true},
	"first_flight":{"topic":"scout","domain":"actor","run":"witness","energy":3,"reach":8,"observe":true,"vertical":true},
	"fission":{"topic":"watch","domain":"actor","run":"witness","energy":3,"reach":8,"observe":true,"vertical":true},
	"storm_nursery":{"topic":"nest","domain":"resource","run":"work_nest","energy":6,"reach":1,"cooldown":180},
	"last_stand":{"topic":"watch","domain":"actor","run":"witness","energy":3,"reach":10,"observe":true,"vertical":true,"combat":true},
	"rare_hunted":{"topic":"watch","domain":"actor","run":"witness","energy":3,"reach":10,"observe":true,"vertical":true,"combat":true},
	"kill_site":{"topic":"trail","domain":"site","run":"observe_site","energy":3,"reach":1},
	"succession":{"topic":"watch","domain":"actor","run":"witness","energy":3,"reach":10,"observe":true,"vertical":true,"combat":true},
	"break_hunt":{"topic":"hunt","domain":"actor","run":"break_hunt","energy":12,"reach":5,"combat":true,"vertical":true,"cooldown":180},
}
func rule_for(k:String)->Dictionary:return TOPICS.get(k,EXTRA_ACTIONS.get(k,{}))
func action_topic(k:String)->String:return str(rule_for(k).get("topic",k))
func actor_domain(k:String)->bool:return rule_for(k).get("domain","") in ["actor","corpse"]
var exact_scan_pruning:=true
var scan_contacts:=0
var exact_contact_memo:=true
var scan_contact_rows:Dictionary={}
var exact_scan_context:=true
var scan_context_active:=false
var scan_origin_region:Variant=null
var scan_cell_scores:Dictionary={}
func begin_scan_context(w,at:Vector2i)->void:
	scan_contacts=0;scan_contact_rows.clear();scan_cell_scores.clear()
	scan_context_active=exact_scan_context
	if scan_context_active:scan_origin_region=w.region_id(at)
func end_scan_context()->void:
	scan_context_active=false;scan_cell_scores.clear();scan_contact_rows.clear()
func scan_contact(w,at:Vector2i,a:Dictionary,radius:int)->bool:
	if exact_contact_memo and scan_contact_rows.has(a.uid):return scan_contact_rows[a.uid]
	scan_contacts+=1
	var visible:bool=w.Trainer.physical_contact(w,at,a,radius)
	if exact_contact_memo:scan_contact_rows[a.uid]=visible
	return visible
const REGIONAL_LIMIT:=512
var state:Dictionary={"practice":[0,0,0],"repute":0,"known":{},"recent":{},"insights":{},"regional":{},"sites":{}}
func normalize()->void:
	if not state.has("insights"):
		state.insights={}
		for k in state.known:state.insights[k]=1
	if not state.has("regional"):state.regional={}
	if not state.has("sites"):state.sites={}
func region_key(w)->String:return str(w.get_meta("region_id","local"))
func local_repute(w)->int:
	normalize();return int(state.regional.get(region_key(w),0))
func insight(k:String)->int:
	normalize();return int(state.insights.get(k,0))
func knowledge_rank(k:String)->int:
	var n:=insight(k)
	return int(n>=1)+int(n>=3)+int(n>=8)
func credit(w,k:String,rep:int)->void:
	normalize()
	var i:int=TOPICS[k].branch
	state.practice[i]=mini(99999,int(state.practice[i])+1)
	state.known[k]=true
	state.insights[k]=mini(99999,insight(k)+1)
	if rep>0:
		state.repute=mini(99999,int(state.repute)+rep)
		var id:=region_key(w)
		if state.regional.has(id) or state.regional.size()<REGIONAL_LIMIT:
			state.regional[id]=mini(99999,local_repute(w)+rep)
# The same credit path serves explicit fieldwork and organic completed
# actions. The mailbox is consumed exactly once at a model boundary.
func mark_credit(w,kind:String,token:String,rep:int=0,duration:int=1440)->bool:
	var k:=kind+"|"+token
	if int(state.recent.get(k,-1))>w.minute or not reserve_credit(w):return false
	commit_credit(w,kind,k,rep,duration);return true
func consume_rows(w,events:Array)->int:
	var earned:=0
	for e in events:
		if TOPICS.has(e.kind) and mark_credit(w,e.kind,e.token,e.rep):earned+=1
	return earned
func reserve_credit(w)->bool:
	for old in state.recent.keys():
		if state.recent[old]<=w.minute:state.recent.erase(old)
	return state.recent.size()<128
func commit_credit(w,kind:String,k:String,rep:int,duration:int)->void:
	state.recent[k]=w.minute+duration
	credit(w,kind,rep)
func site_key(w,tree:Dictionary,nest:Dictionary)->String:return region_key(w)+"|"+str(tree.id)+"|"+str(nest.id)
func nest_signature(w,tree:Dictionary,nest:Dictionary)->Array:
	return [int(nest.materials),str(nest.egg),(nest.egg!="" or not tree.get("occupants",[]).is_empty() and w.Nests.occupied_by_child(w,tree,nest))]
func site_previous(w,tree:Dictionary,nest:Dictionary)->Array:
	normalize();return state.sites.get(site_key(w,tree,nest),[])
func remember_observation(id:String,value:Array)->void:
	normalize()
	if not state.sites.has(id) and state.sites.size()>=128:state.sites.erase(state.sites.keys()[0])
	state.sites[id]=value.duplicate(true)
func remember_site(w,tree:Dictionary,nest:Dictionary)->void:
	remember_observation(site_key(w,tree,nest),nest_signature(w,tree,nest))
func nest_notice(w,tree:Dictionary,nest:Dictionary)->String:
	var prior:=site_previous(w,tree,nest)
	var current:=nest_signature(w,tree,nest)
	if prior.is_empty():return "初次发现的巢"
	if prior==current:return "上次来访后没有明显变化"
	if current[1]!="" and current[1]!=prior[1]:return "巢里出现了新蛋"
	if current[1]=="" and prior[1]!="" and current[2]:return "蛋已不见，巢内有幼体"
	if current[1]=="" and prior[1]!="":return "蛋已不在巢中，去向未明"
	if current[2] and not prior[2]:return "巢中有了新住客"
	if not current[2] and prior[2]:return "巢中住客已离开"
	return "巢材有变化：%d → %d"%[prior[0],current[0]]
func pressure(w,a:Dictionary)->float:
	var st:Dictionary=w.individual.stats(a)
	return (float(st.ATTACK)+float(st.DEFENSE)+float(st.SPEED)*0.5)*sqrt(maxf(0.01,w.Vitals.percent(a)/100.0))*lerpf(0.4,1.0,clampf(float(a.energy)/100.0,0.0,1.0))
func party_pressure(w,hero:Dictionary,trainer:String)->float:
	# Only physically present allies contribute; contained or distant
	# party members cannot frighten an opponent from inside a ball.
	var total:=pressure(w,hero)
	for uid in w.Trainer.team(w,trainer):
		var a:Dictionary=w.animals.get(uid,{})
		if a.is_empty() or not a.alive or a.hp<=0 or w.Trainer.contained(a) or a.has("underground") or w.duel_of(uid)!="" or not w.Trainer.physical_contact(w,w.pos(hero.cell),a,3):continue
		total+=pressure(w,a)*0.45*Partner.field_pressure(a,trainer)
	return total*(1.0+0.15*rank(2))
func hunting_party(w,hunter:Dictionary)->Array:
	var ids:Array=[hunter]
	var prey:String=hunter.get("bird_hunt",{}).get("prey","")
	if prey=="":return ids
	for mate in w.Birds.claimants(w,prey):
		if mate.uid!=hunter.uid and mate.alive and mate.hp>0 and not mate.bird_hunt.get("caught",false):ids.append(mate)
	return ids
func intervention_ratio(w,hero:Dictionary,hunter:Dictionary,trainer:String="trainer:player")->float:
	var resistance:=0.0
	for member in hunting_party(w,hunter):
		# Unknown/distant hunters do not give the observer their position.
		if member.uid!=hunter.uid and not w.Trainer.physical_contact(w,w.pos(hero.cell),member,8):continue
		resistance+=pressure(w,member)*(1.0+float(member.hunger)*0.006)
	return party_pressure(w,hero,trainer)/maxf(1.0,resistance)
# A trace may suggest another trace, or a body only when the observer
# can really perceive it. Never expose a hidden or remote source UID.
func visible_trace_end(w,at:Vector2i,t:Dictionary)->Dictionary:
	if not t.has("source"):return {}
	var a:Dictionary=w.animals.get(t.source,{})
	if not wild(a) or not w.Trainer.physical_contact(w,at,a,6+rank(0)*2):return {}
	var injured:bool=w.Vitals.percent(a)<75.0 or float(a.get("bleeding",0))>0
	var row:Dictionary={"kind":"aid" if injured else "scout","id":a.uid,"p":w.pos(a.cell),"token":"","label":"发现受伤的个体" if injured else "发现可能留下足迹的个体"}
	if a.shiny or Partner.visible_clue(a)!="":
		row.kind="shiny" if a.shiny else "talented";row.label="发现罕见外观 · "+w.Profiles.name_of(a.species_id)
		if cooling(w,row):row.observed=true
		return row
	return {} if cooling(w,row) else row
func trail_successor(w,r:Dictionary,t:Dictionary)->Dictionary:
	var origin:Vector2i=r.p
	var heading:Vector2i={2:Vector2i.DOWN,4:Vector2i.LEFT,6:Vector2i.RIGHT,8:Vector2i.UP}.get(int(t.direction),Vector2i.ZERO)
	var out:Dictionary={};var best:=INF
	for kind in ["mud","sand","litter"]:
		for id in w.indexed_resource_ids(kind,origin,8+rank(0)*4):
			if id==r.id:continue
			var row:Dictionary=w.resources.get(id,{})
			var q:Vector2i=w.pos(row.cell)
			var next:Dictionary=row.get("environment",{}).get("track",{})
			if not Tracks.fresh(row,w.minute) or not Tracks.matches(t,next) or int(next.minute)<int(t.minute):continue
			var offset:=q-origin
			if offset.x*heading.x+offset.y*heading.y<=0:continue
			if w.distance(origin,q)>8+rank(0)*4 or cooling(w,{"kind":"trail","id":id,"token":Tracks.token(next)}):continue
			var certain:=Tracks.confirmed(t,next)
			var score:float=w.distance(origin,q)+float(w.minute-int(next.minute))*0.1+(0.0 if certain else 20.0)
			if score<best:
				best=score;out={"kind":"trail","id":id,"p":q,"token":Tracks.token(next),"label":("延续的痕迹" if certain else "疑似同类痕迹"),"certain":certain}
	return out
var focus:Dictionary={}
var owner:=0
# A single selected sighting, not a live actor locator. Only a fresh
# witnessed body or a locally visible physical trace can move this point.
var pursuit:Dictionary={}
var pursuit_world:=0
func remember_sighting(w,r:Dictionary)->void:
	if r.kind not in ["shiny","talented"] or r.get("stale",false):return
	pursuit_world=w.get_instance_id()
	pursuit={"kind":r.kind,"id":r.id,"p":r.p,"label":r.label,"minute":w.minute,"until":w.minute+30,"trace_minute":w.minute}
func pursuit_row(w,at:Vector2i,trainer:String)->Dictionary:
	if pursuit_world!=w.get_instance_id() or pursuit.is_empty():pursuit={};return {}
	if w.minute>=int(pursuit.until):pursuit={};return {}
	var a:Dictionary=w.animals.get(pursuit.id,{})
	var radius:=18+rank(0)*6
	# Never update from the hidden actor's coordinates. The contact test
	# is the same admission used by the regular F scan.
	if wild(a) and w.Trainer.physical_contact(w,at,a,radius) and (a.shiny if pursuit.kind=="shiny" else Partner.visible_clue(a)!=""):
		var live:Dictionary={"kind":pursuit.kind,"id":a.uid,"p":w.pos(a.cell),"label":pursuit.label,"token":"","distance":w.distance(at,w.pos(a.cell)),"score":-1}
		remember_sighting(w,live)
		if cooling(w,live):live.observed=true
		return live
	var latest:Dictionary={}
	var origin:Vector2i=pursuit.p
	for kind in ["mud","sand","litter"]:
		for id in w.indexed_resource_ids(kind,at,8+rank(0)*2):
			var resource:Dictionary=w.resources.get(id,{})
			var t:Dictionary=resource.get("environment",{}).get("track",{})
			if not Tracks.fresh(resource,w.minute) or t.get("source","")!=pursuit.id or int(t.minute)<=int(pursuit.trace_minute):continue
			var p:Vector2i=w.pos(resource.cell)
			if w.distance(at,p)>8+rank(0)*2 or w.distance(origin,p)>12+rank(0)*4:continue
			if not w.Habitat.sight_clear(w,Vector3(at.x*32,at.y*32,16),Vector3(p.x*32,p.y*32,8)):continue
			if latest.is_empty() or int(t.minute)>int(latest.minute):latest={"minute":int(t.minute),"p":p,"until":int(t.minute)+Tracks.track_lifetime(resource)}
	if not latest.is_empty():
		pursuit.p=latest.p;pursuit.trace_minute=latest.minute
		pursuit.until=mini(int(latest.until),w.minute+30)
	var p:Vector2i=pursuit.p
	return {"kind":pursuit.kind,"id":pursuit.id,"p":p,"label":("同一目标的可见足迹" if int(pursuit.trace_minute)>int(pursuit.minute) else "最后目击地点")+" · "+str(maxi(0,w.minute-int(pursuit.trace_minute)))+"分钟前","token":"","distance":w.distance(at,p),"score":-1,"stale":true}
func valid(v:Variant)->bool:
	if not v is Dictionary or not v.keys().all(func(k):return k in ["practice","repute","known","recent","insights","regional","sites"]) or not v.get("practice") is Array or v.practice.size()!=3 or not v.get("known") is Dictionary or not v.get("recent") is Dictionary or v.recent.size()>128:return false
	for n in v.practice+[v.get("repute")]:
		if not (n is int or n is float) or n<0 or n>99999 or float(n)!=floorf(n):return false
	for k in v.known:
		if not TOPICS.has(k) or v.known[k]!=true:return false
	for k in v.recent:
		var n=v.recent[k]
		if not k is String or k.length()>256 or not (n is float or n is int) or not is_finite(n) or n<0:return false
	for field in ["insights","regional"]:
		var ledger:Variant=v.get(field,{})
		if not ledger is Dictionary or ledger.size()>(TOPICS.size() if field=="insights" else REGIONAL_LIMIT):return false
		for k in ledger:
			var n:Variant=ledger[k]
			if not k is String or k.is_empty() or k.length()>96 or (field=="insights" and not TOPICS.has(k)) or not (n is float or n is int) or not is_finite(n) or n<1 or n>99999 or float(n)!=floorf(n):return false
			if field=="insights" and not v.known.has(k):return false
	var sites:Variant=v.get("sites",{})
	if not sites is Dictionary or sites.size()>128:return false
	for k in sites:
		var row:Variant=sites[k]
		if not k is String or k.length()>256 or not row is Array or row.size()!=3 or not (row[0] is int or row[0] is float) or row[0]<0 or row[0]>11 or float(row[0])!=floorf(row[0]) or not row[1] is String or row[1].length()>96 or not row[2] is bool:return false
	return true
func rank(i:int)->int:
	var n:=int(state.practice[i])
	return int(n>=2)+int(n>=6)+int(n>=15)
func bearing(d:Vector2i)->String:
	if d==Vector2i.ZERO:return "脚下"
	return ("北" if d.y<0 else "南" if d.y>0 else "")+("西" if d.x<0 else "东" if d.x>0 else "")+" %d 格"%(absi(d.x)+absi(d.y))
func key(r:Dictionary,w=null)->String:
	if r.kind=="reunion":return "scout|"+r.id
	if r.kind=="rare_hatch":return "shiny|"+r.id
	var scope:String=region_key(w)+"|" if w!=null and r.kind in ["nest","storm_nursery","trail","den","breach","waterway","ruin","flood","fire","erosion","kill_site"] else ""
	return r.kind+"|"+scope+r.id+("|"+str(r.get("token","")) if r.kind in ["storm_nursery","trail","watch","hunt","den","truce"] or ENCOUNTERS.get(r.kind,{}).has("event") else "")
func cooling(w,r:Dictionary)->bool:
	if exact_scan_context and state.recent.is_empty():return false
	return int(state.recent.get(key(r,w),-1))>w.minute or int(state.recent.get(key(r),-1))>w.minute or int(state.recent.get(r.kind+"|"+r.id,-1))>w.minute
func candidate_score(w,kind:String,id:String,p:Vector2i,at:Vector2i,token:String)->int:
	if not focus.is_empty() and owner==w.get_instance_id() and id==focus.id and kind==focus.kind:return -1
	if scan_context_active:
		if not scan_cell_scores.has(p):scan_cell_scores[p]=w.distance(at,p)+(0 if scan_origin_region==w.region_id(p) else 12)
		return int(scan_cell_scores[p])+(10 if token=="build" else 0)
	return w.distance(at,p)+(0 if w.region_id(at)==w.region_id(p) else 12)+(10 if token=="build" else 0)
func promising(w,best:Dictionary,kind:String,id:String,p:Vector2i,at:Vector2i,radius:int,token:String="")->bool:
	return w.distance(at,p)<=radius and (not best.has(kind) or best[kind].score>candidate_score(w,kind,id,p,at,token)) and (kind in ["shiny","talented"] or not cooling(w,{"kind":kind,"id":id,"token":token}))
func offer(w,best:Dictionary,kind:String,id:String,p:Vector2i,at:Vector2i,radius:int,label:String,token:String="")->void:
	var d:int=w.distance(at,p)
	var score:=candidate_score(w,kind,id,p,at,token)
	if d>radius:return
	if best.has(kind) and best[kind].score<=score:return
	var r:Dictionary={"kind":kind,"id":id,"p":p,"score":score,"distance":d,"label":label,"token":token}
	if cooling(w,r):
		if kind not in ["shiny","talented"]:return
		# Discovery reward cooldown is not a ban on pursuing the same
		# living individual. Capture keeps its own native admission.
		r.observed=true
	best[kind]=r
# Use the live motor grid only when it is owned by the current phase.
# Otherwise a cheap cell-only pass is safer than rebuilding collision data.
func local_ids(w,at:Vector2i,radius:int)->Array:
	var grid:Dictionary=w.motion_grid
	if grid.has("physical") and grid.has("rows"):
		var origin:=Vector2(at)*32.0
		var span:=float(radius*32+32)
		var ids:Dictionary=w.SpatialMotion.grid_members(grid.physical,Rect2(origin-Vector2.ONE*span,Vector2.ONE*span*2))
		# Preserve the original model insertion tie-break.
		return w.animals.keys().filter(func(id):return ids.has(id))
	return w.animals.keys()
func event_token(e:Dictionary)->String:
	return str(int(e.minute))+"|"+str(e.data.get("serial",e.data.get("session",""))) if e.kind in ["skill_mastered","tribe_conflict_intent","hunt_contact_started","hunt_kill","tribe_challenge"] else str(int(e.minute))
func event_history(w,spec:Dictionary)->Array:
	var rows:Array=w.recent_events(spec.event)
	if not spec.has("also"):return rows
	var extra:Array=w.recent_events(spec.also)
	if extra.is_empty():return rows
	if rows.is_empty():return extra
	var merged:Array=rows+extra
	merged.sort_custom(func(a,b):return int(a.minute)<int(b.minute))
	return merged
func visible_stray(w,a:Dictionary,at:Vector2i)->bool:
	if not wild(a) or not w.Profiles.mobile(a) or a.parents.is_empty() or (w.Profiles.stage(a,"adult") and int(a.age)>=w.Reproduction.ready_age(a)) or w.Birds.dependent(a) or w.Rodents.dependent(a):return false
	# Absence in the local view is not proof of death. Parents may be in
	# another map; never expose their remote positions to the observer.
	for uid in a.parents:
		var parent:Dictionary=w.animals.get(uid,{})
		if not parent.is_empty() and parent.alive and w.distance(w.pos(a.cell),w.pos(parent.cell))<=6:return false
	return w.distance(at,w.pos(a.cell))<=18+rank(0)*6
func live_kind(w,k:String,a:Dictionary,at:Vector2i,trainer:String="trainer:player")->bool:
	match k:
		"stray":return visible_stray(w,a,at)
		"shiny":return wild(a) and a.shiny
		"talented":return wild(a) and Partner.visible_clue(a)!=""
		"revenge":return wild(a) and w.Defense.vengeance(w,a,trainer)
		"overlord":return a.has("strategic_self") and w.Tribes.Strategy.influence(w,a).active
	return false
# Never expose hidden genetic traits or the location of absent parents.
# Missing/migrated parents are not proof of death.
func exposed_egg(w,a:Dictionary)->bool:
	return w.Trainer.orphan_egg(w,a)
func protect_egg(c:Dictionary)->Dictionary:
	var w=c.w;var a:Dictionary=c.target
	if not exposed_egg(w,a):return fail("无法确认亲代已失去照护能力")
	if guarded_work(c):return fail("附近有警戒个体，无法安全照护")
	if c.row.kind=="adopt_egg":
		if not w.Trainer.adopt_egg(w,c.hero,a):return fail("需要空闲队位、普通精灵球及实际可接触的蛋")
		return success("已收养原来的蛋 · 保留遗传与孵化进度，孵化后使用预留精灵球")
	var tree:Dictionary=w.resources.get(a.attached,{})
	if tree.get("kind")!="tree":return success("发现失去双亲的蛋 · 尚不能判断孵化后的资质，记住位置等待孵化")
	var nest:Dictionary=w.Nests.for_child(w,tree,a)
	if nest.get("egg","")!=a.uid:return fail("原巢已经变化")
	var missing:int=w.Nests.required(a)-int(nest.materials)
	if missing<=0:return success("蛋仍在完整的巢中 · 保持原地，等待自然孵化")
	var branches:int=mini(missing,int(tree.get("environment",{}).get("products",{}).get("branch",0)))
	var leaves:int=mini(missing-branches,int(tree.stock))
	if leaves+branches<=0:return fail("缺乏可用巢材")
	if not w.Nests.contribute(w,tree,nest,leaves,branches,true):return fail("巢穴当前无法修补")
	w.event("nest_material",c.hero.uid,{"tree":tree.id,"nest":nest.id,"amount":leaves+branches,"branch":branches})
	# Record the actual helper using the same relationship memory. The
	# hatch owner will interpret this only after the child becomes mobile.
	return success("真实修补蛋巢 · 材料 +%d，原有孵化进度保留"%(leaves+branches),1,{},[[a,1,"egg_shelter"]],[[site_key(w,tree,nest),nest_signature(w,tree,nest)]])
func event_live(w,k:String,a:Dictionary,e:Dictionary,at:Vector2i)->bool:
	match k:
		"last_stand","rare_hunted":
			var s:=hunt_session(w,a,e.data.get("session",""))
			var prey:Dictionary=w.animals.get(e.data.get("prey",""),{})
			return not s.is_empty() and hunt_prey(s)==prey.get("uid","") and wild(prey) and (prey.shiny if k=="rare_hunted" else w.Vitals.percent(prey)<=35) and w.Trainer.physical_contact(w,at,prey,18+rank(0)*6)
		"succession":
			var g:Dictionary=w.tribes.get(e.data.get("tribe",""),{})
			var s:Dictionary=w.duels.get(e.data.get("session",""),{})
			var other:Dictionary=w.animals.get(e.data.get("leader",""),{})
			return not s.is_empty() and g.get("challenge",{}).get("session")==e.data.get("session") and a.uid in s.ids and wild(other) and other.uid in s.ids and w.Trainer.physical_contact(w,at,other,18+rank(0)*6)
		"forced_landing":return w.Defense.grounded(a) and (w.Vitals.percent(a)<75 or a.get("bleeding",0)>0)
		"first_flight":return not a.get("bird_fledge",{}).is_empty() and a.bird_fledge.get("phase","") in ["follow","forage"] and a.get("bird_home","")==e.data.get("tree","")
		"fission":
			var old:Dictionary=w.tribes.get(e.data.get("tribe",""),{})
			var group:Dictionary=w.tribes.get(e.data.get("new_tribe",""),{})
			return not old.is_empty() and not group.is_empty() and group.members.has(a.uid) and group.members.size()>=2 and old.members.size()>=2
		"rare_hatch":return a.shiny and not a.is_egg and a.stage_age<=180
		"pursuit_crossing":
			for m in a.memories:
				if m.kind=="revenge_departure" and m.data.to==e.data.get("to") and m.data.from==e.data.get("from") and int(m.minute)<=int(e.minute) and int(e.minute)-int(m.minute)<=360:return true
			return false
		"migration":return not a.get("region_journey",{}).is_empty()
		"evacuation":return a.get("region_journey",{})==e.data
		"fallen":return not w.Tribes.Strategy.influence(w,a).active and e.data.get("cave","")==""
		"ascended":return w.Tribes.Strategy.influence(w,a).active and e.data.get("cave","")==""
		"prodigy":return e.data.get("cave","")=="" and int(e.data.get("opponent_level",0))>=maxi(int(e.data.get("level",0))+5,ceili(float(e.data.get("level",0))*1.5)) and a.has("strategic_self") and a.strategic_self.rivals.get(e.data.get("opponent",""),{}).get("won",false)
		"raid":
			var plan:Dictionary=a.get("bird_survey",{})
			var leader:String=e.data.get("leader","")
			if plan.get("kind")!="raid" or int(plan.get("until",0))<=w.minute or leader=="" or leader==a.uid:return false
			var mate:Dictionary=w.animals.get(leader,{})
			var other:Dictionary=mate.get("bird_survey",{})
			return wild(mate) and other.get("kind")=="raid" and int(other.get("until",0))>w.minute and other.center==plan.center and w.HomeRanges.family(w,a)==w.HomeRanges.family(w,mate) and w.distance(w.pos(a.cell),w.pos(mate.cell))<=12 and w.Trainer.physical_contact(w,at,mate,18+rank(0)*6)
		"pack":
			var s:Dictionary=w.duels.get(e.data.get("session",""),{})
			return not s.is_empty() and s.ids.size()>2 and s.get("pack_prey")==e.data.get("prey") and a.uid in s.ids
		"weather_escape":
			if e.data.has("to"):return a.get("region_journey",{}).get("to")==e.data.to
			if e.data.has("refuge"):
				var search:Dictionary=a.get("forage_search",{})
				return search.get("refuge",{})==e.data.refuge and search.get("goal",[])==e.data.goal or e.data.refuge.kind=="ground" and a.cell==e.data.goal and a.activity=="rest"
			var id:String=e.data.get("resource","")
			return id!="" and w.resources.has(id) and (a.attached==id or a.target==id and (a.has("rt_walk") or a.has("rt_space")))
		"war":
			var sid:String=e.data.get("session","")
			var session:Dictionary=w.duels.get(sid,{})
			if not session.is_empty():return w.Realtime.Group.ecological_contest(session) and a.uid in session.ids
			# Post-war scene is real only if the original side settlement exists.
			for ended in w.recent_events("tribe_conflict_ended"):
				if ended.data.get("session")==sid and w.minute-int(ended.minute)<=60:return true
			return false
		"awakening":
			var P=w.Realtime.Program
			var recipe:Dictionary=e.data.get("recipe",{})
			if recipe.is_empty():return false
			var r:Dictionary=P.records(a).get(P.recipe_key(recipe),{})
			return int(r.get("hits",0))>=P.MASTERY_HITS and r.get("origin","")=="grammar"
	return true
func observe_live(c:Dictionary)->Dictionary:
	var w=c.w;var r:Dictionary=c.row;var a:Dictionary=c.target
	if not live_kind(w,r.kind,a,c.at,c.trainer):return fail("现场状态已经变化")
	if not w.Defense.human_reaction(w,a,c.hero).is_empty():
		w.Defense.human_notice(w,a,c.hero);return fail("先退出警戒范围")
	var detail:=""
	var next:Dictionary={}
	if r.kind=="stray":
		detail=" · 附近未见亲代，可尝试救护、投喂或捕捉"
		var best:=999
		var family:String=w.HomeRanges.family(w,a)
		for kind in ["mud","sand","litter"]:
			for id in w.indexed_resource_ids(kind,c.at,8):
				var resource:Dictionary=w.resources.get(id,{})
				if not Tracks.fresh(resource,w.minute):continue
				var t:Dictionary=resource.environment.track
				var p:Vector2i=w.pos(resource.cell);var d:int=w.distance(c.at,p)
				if d>8 or d>=best or w.HomeRanges.family(w,{"species_id":t.species})!=family:continue
				if not w.Habitat.sight_clear(w,Vector3(c.at.x*32,c.at.y*32,16),Vector3(p.x*32,p.y*32,8)):continue
				var lead:Dictionary={"kind":"trail","id":id,"p":p,"token":Tracks.token(t),"label":"可能相关的同族足迹"}
				if cooling(w,lead):continue
				next=lead;best=d
		if not next.is_empty():detail+=" · 附近有可能相关的同族痕迹："+bearing(next.p-c.at)
	elif r.kind=="shiny":detail=" · 真实异色外观，捕捉仍遵循原生条件"
	elif r.kind=="talented":
		detail=" · "+Partner.visible_clue(a)
		if knowledge_rank("scout")>=1:
			var appraisal:=Partner.appraisal(w,a)
			if not appraisal.is_empty():detail+=" · "+ "、".join(appraisal)
		else:detail+=" · 提升观察知识可进一步评估"
	elif r.kind=="revenge":detail=" · 记得曾经受到的伤害，接近可能引发追击"
	elif r.kind=="overlord":
		var influence:Dictionary=w.Tribes.Strategy.influence(w,a)
		detail=" · 近期胜场 %d / 失利 %d"%[influence.wins,influence.losses] if knowledge_rank("watch")>=1 else " · 注意领地警戒"
	return success(ENCOUNTERS[r.kind].label+" · "+w.Profiles.name_of(a.species_id)+detail,0,next)
# A mediation requires both visible sides to accept. The existing finish
# transaction preserves all settled actions, stock and body state.
func mediate_conflict(c:Dictionary)->Dictionary:
	var w=c.w;var hero:Dictionary=c.hero;var a:Dictionary=c.target;var row:Dictionary=c.row
	var sid:String=w.duel_of(a.uid)
	var s:Dictionary=w.duels.get(sid,{})
	var e:=live_event(w,"war",row.id,row.token)
	if s.is_empty() or e.is_empty() or e.data.get("session")!=sid or not w.Realtime.Group.ecological_contest(s) or s.rt.ending!="":return fail("冲突已经结束")
	var declaration:Dictionary=w.Competition.group_claim(w,s)
	if declaration.is_empty():return fail("没有可核实的冲突双方")
	var force:=party_pressure(w,hero,c.trainer)
	for side in w.Competition.contest_sides(w,s):
		var resistance:=0.0;var willing:=true;var seen:=0
		for uid in side:
			var b:Dictionary=w.animals[uid]
			if not b.alive or b.hp<=0 or s.rt.get("retired",{}).has(uid):continue
			if not w.Trainer.physical_contact(w,c.at,b,5):return fail("双方尚未全部处于可见交涉范围")
			var trust:Dictionary=w.Trainer.relation(b,c.trainer)
			willing=willing and int(trust.trust)>=8 and w.Relations.interaction_attitude(b,c.trainer,w.minute)>0
			resistance+=pressure(w,b)*(0.8+float(b.hunger)*0.006);seen+=1
		if seen==0:return fail("一方已经退出战斗")
		if not willing and force<resistance*1.20:return fail("至少一方不愿停战，现有实力无法震慑")
	if not w.Realtime.Group.quiet(s):return fail("招式正在释放，等待实际动作结算后再交涉")
	w.Combat.finish(w,sid,"interrupted")
	if w.duels.has(sid):return fail("暂时无法结束争斗")
	w.event("field_truce",hero.uid,{"session":sid,"sides":declaration.sides,"claim":declaration.claim})
	return success("双方停止争斗 · 未判定胜者，原有资源和伤势保留",1)
func support_conflict(c:Dictionary)->Dictionary:
	var w=c.w;var hero:Dictionary=c.hero;var r:Dictionary=c.row
	var e:=live_event(w,"war",r.id,r.token)
	var sid:String=w.duel_of(r.id);var s:Dictionary=w.duels.get(sid,{})
	if e.is_empty() or s.is_empty() or e.data.get("session")!=sid or not w.Realtime.Group.ecological_contest(s):return fail("战争现场已变化")
	var side:int=int(c.options.get("side",-1))
	var edges:Array=w.Competition.support_edges(w,s,hero,side)
	if edges.is_empty():return fail("这一方尚不信任训练家，或无法实际接敌")
	var edge:Dictionary=edges[0]
	if w.field_requests.any(func(q):return q.edge.source==hero.uid):return fail("已有待结算的参战请求")
	w.event("actor_engagement_intent",hero.uid,{"edge":edge,"reason":"tribe_support"})
	if not w.Realtime.Group.queue_admitted(w,edge):return fail("无法接入原有战斗")
	return success("已请求援助 · 原有招式结算后进入同一场战斗")
func challenge_actor(c:Dictionary)->Dictionary:
	var w=c.w;var hero:Dictionary=c.hero;var a:Dictionary=c.target
	# The existing hostile field graph remains the sole battle authority.
	# Ecological contest sessions cannot be grafted into an unrelated duel.
	if w.duel_of(a.uid)!="" and not w.Realtime.Group.mergeable(w.duels[w.duel_of(a.uid)]):return fail("原有战斗尚未结束，不能强行插入")
	if not w.Realtime.Group.live_member(w,hero) or not w.Realtime.Group.live_member(w,a) or not w.Realtime.connected_pair(w,hero,a):return fail("双方暂时无法交战")
	var edge={"source":hero.uid,"target":a.uid,"self_intent":true}
	w.event("actor_engagement_intent",hero.uid,{"edge":edge,"reason":"field_challenge"})
	var ok:bool=w.Realtime.Group.request(w,hero,a,edge) if w.duel_of(a.uid)!="" else w.Realtime.Group.start(w,[hero.uid,a.uid],true,[edge])
	return success("已发起真实战斗，胜负由原生战斗结算") if ok else fail("无法进入战斗")

# Resolve actual hunt ownership, never infer it from a historical label.
func hunt_prey(s:Dictionary)->String:
	return str(s.get("pack_prey",s.ids[1] if s.has("predator") and s.ids.size()==2 else ""))
func hunt_session(w,hunter:Dictionary,sid:String)->Dictionary:
	if sid=="" or w.duel_of(hunter.uid)!=sid:return {}
	var s:Dictionary=w.duels.get(sid,{})
	if s.is_empty() or s.get("phase")!="realtime" or s.get("rt",{}).get("ending","")!="":return {}
	var prey:=hunt_prey(s)
	if prey=="" or prey==hunter.uid or hunter.uid not in s.ids or prey not in s.ids:return {}
	if not s.has("pack_prey") and s.get("predator")!=hunter.uid:return {}
	return s
func visible_remains(w,at:Vector2i,a:Dictionary)->bool:
	if a.is_empty() or a.alive or a.has("corpse_height") or a.has("underground") or a.get("attached","")!="" or a.has("containment"):return false
	if w.distance(at,w.pos(a.cell))>18+rank(0)*6:return false
	if w.visible_body(a) and a.get("held_item","")!="" and w.Trainer.physical_contact(w,at,a,18+rank(0)*6):return true
	# Predation hides the original sprite; actual rendered ground material
	# and anchored meat still exist through the original physical ledger.
	if int(a.get("body_remains",{}).get("stock_g",0))<=0 and not a.get("meat",{}).get("lots",[]).any(func(l):return l.get("holder","")=="" and l.get("anchor",false) and int(l.get("g",0))>0):return false
	var loc:Dictionary=w.Meat.location(a)
	return loc.cave=="" and w.Habitat.sight_clear(w,Vector3(at.x*32,at.y*32,16),Vector3(float(loc.point[0]),float(loc.point[1]),8))
func break_hunt(c:Dictionary)->Dictionary:
	var w=c.w;var r:Dictionary=c.row;var hero:Dictionary=c.hero
	var sid:String=w.duel_of(c.target.uid)
	var s:=hunt_session(w,c.target,sid)
	if s.is_empty():return fail("捕猎战斗已经结束")
	var prey_id:=hunt_prey(s)
	var prey:Dictionary=w.animals.get(prey_id,{})
	var source:String=r.get("source","")
	if source=="hunt":
		if r.token!=prey_id:return fail("原猎物已经变化")
	elif source in ["pack","last_stand","rare_hunted"]:
		var e:=live_event(w,source,r.id,r.token)
		if e.is_empty() or e.data.get("session")!=sid or e.data.get("prey")!=prey_id:return fail("原捕猎事件已经变化")
	else:return fail("未知捕猎线索")
	if not wild(prey) or not w.Trainer.physical_contact(w,c.at,prey,5):return fail("猎物已倒下或无法接近")
	var hunters:Array=[];var resistance:=0.0
	for uid in s.ids:
		if uid==prey_id or s.rt.get("retired",{}).has(uid):continue
		var a:Dictionary=w.animals.get(uid,{})
		if not wild(a):continue
		if not w.Trainer.physical_contact(w,c.at,a,5):return fail("并非所有猎手都在可交涉范围")
		hunters.append(a)
		resistance+=pressure(w,a)*(1.0+float(a.hunger)*0.006)
	if hunters.is_empty() or party_pressure(w,hero,c.trainer)<resistance*1.25:return fail("猎手占优，无法迫使其退让")
	if not w.Realtime.Group.quiet(s) or not s.rt.get("switch_request",{}).is_empty():return fail("招式尚在释放，无法安全介入")
	w.Combat.finish(w,sid,"interrupted")
	if w.duels.has(sid) or not wild(prey):return fail("战斗已变化，未能救出猎物")
	var contacts:Array=[]
	for a in hunters:
		if a.get("bird_hunt",{}).get("prey")==prey_id:w.Birds.end_hunt(w,a,"interrupted")
		w.Defense.alert(w,a,hero.uid,c.at,"intruder")
		contacts.append([a,-1,"interrupted_hunt"])
	contacts.append([prey,1,"rescued"])
	for uid in w.Trainer.team(w,c.trainer):
		var partner:Dictionary=w.animals.get(uid,{})
		if partner.is_empty() or not partner.alive or partner.hp<=0 or w.Trainer.contained(partner) or partner.has("underground") or w.duel_of(uid)!="" or not w.Trainer.physical_contact(w,w.pos(hero.cell),partner,3):continue
		Partner.note(w,partner,c.trainer,"rescue",w.Profiles.name_of(prey.species_id))
	return success("捕猎战斗已中断 · 伤势保留，猎物仍需自行逃离",2,{},contacts)

func live_event(w,k:String,id:String,token:String)->Dictionary:
	var spec:Dictionary=ENCOUNTERS[k]
	for e in event_history(w,spec):
		if e.uid==id and event_token(e)==token and w.minute-int(e.minute)<int(spec.life):return e
	return {}
func site_cell(w,k:String,e:Dictionary)->Variant:
	if k=="kill_site":return w.animals.get(e.data.get("prey",""),{}).get("cell",[])
	return e.data.get("surface",e.data.get("to",e.data.get("cell",[])))
func site_row(w,k:String,e:Dictionary)->Dictionary:
	var d:Dictionary=e.data
	var cell:Variant=site_cell(w,k,e)
	if not cell is Array or cell.size()!=2:return {}
	var p:Vector2i=w.pos(cell)
	if not w.inside(p):return {}
	var id:String=""
	match k:
		"kill_site":
			id=str(d.get("prey",""))
			if not visible_remains(w,p,w.animals.get(id,{})):return {}
		"breach","waterway":
			id=str(d.get("cave",""))
			var cave:Dictionary=w.caves.get(id,{})
			if cave.is_empty() or not cave.portals.any(func(portal):return portal.open and w.pos(portal.surface)==p and portal.get("aquatic",false)==(k=="waterway")):return {}
		"ruin":
			id=str(d.get("id",""))
			if id=="" or w.resources.has(id):return {}
		"fire":
			id=str(d.get("resource",""))
			if w.resources.get(id,{}).get("cell")!=w.xy(p) or w.AmbientTransport.amount(w,p,"heat")<w.AmbientTransport.IGNITION_HEAT:return {}
		"erosion":
			id=w.key(p)
			if int(d.get("before",0))-int(d.get("after",0))!=w.Entities.Heightfield.STEP or w.Entities.Heightfield.height(w,p)>int(d.get("after",-1)):return {}
		"flood":
			# A real substantial spill onto a still wet site. No fictional
			# disaster declaration for ordinary flowing water.
			var puddle:Dictionary=w.resources.get(w.resource_at(p),{})
			if puddle.get("kind")!="puddle" or int(puddle.stock)<8 or w.Entities.Next.frozen_puddle(w,puddle):return {}
			id=w.key(p)
		_:return {}
	return {"kind":k,"id":id,"p":p,"token":str(int(e.minute))+"|"+w.key(p)}
func site_event(w,r:Dictionary)->Dictionary:
	var spec:Dictionary=ENCOUNTERS[r.kind]
	var rows:Array=w.recent_events(spec.event)
	for i in range(rows.size()-1,-1,-1):
		var e:Dictionary=rows[i]
		if w.minute-int(e.minute)>=int(spec.life):break
		var site:=site_row(w,r.kind,e)
		if not site.is_empty() and site.id==r.id and site.token==r.token and site.p==r.p:return site
	return {}
func observe_site(c:Dictionary)->Dictionary:
	var w=c.w;var r:Dictionary=c.row
	if site_event(w,r).is_empty():return fail("地形现场已经变化")
	if not w.Habitat.sight_clear(w,Vector3(c.at.x*32,c.at.y*32,16),Vector3(r.p.x*32,r.p.y*32,8)):return fail("现场被遮挡")
	if r.kind=="kill_site":
		var corpse:Dictionary=w.animals[r.id]
		var next:Dictionary={}
		if corpse.get("held_item","")!="" or w.Meat.material_stock(corpse)>0:
			next={"kind":"salvage","id":corpse.uid,"p":w.pos(corpse.cell),"token":"","label":"捕猎后遗留的残骸"}
			if cooling(w,next):next={}
		return success("捕猎后的遗留现场 · 猎物已经死亡，不能救回；仍有真实遗留物",0,next)
	var detail:String={"breach":" · 实际入口，可用 E 尝试进入","waterway":" · 水下入口，需要适合水域的身体能力","ruin":" · 原有屋顶确实坍塌，未凭空生成宝物","flood":" · 实际水流溢出，注意通行条件","fire":" · 植被真实消耗，热量可能向附近干燥区域传播","erosion":" · 水流已冲走实际地形高度，原路径可能发生变化"}.get(r.kind,"")
	return success(ENCOUNTERS[r.kind].label+detail)
func scan_events(w,at:Vector2i,radius:int,best:Dictionary,shared_scan:bool=false)->void:
	if not shared_scan:begin_scan_context(w,at)
	var histories:Dictionary={}
	for k in ENCOUNTERS:
		var spec:Dictionary=ENCOUNTERS[k]
		if not spec.has("event"):continue
		var history_key:String=spec.event+"|"+str(spec.get("also",""))
		if not histories.has(history_key):histories[history_key]=event_history(w,spec)
		var history:Array=histories[history_key]
		for i in range(history.size()-1,-1,-1):
			var e:Dictionary=history[i]
			if w.minute-int(e.minute)>=int(spec.life):break
			if spec.get("site",false):
				var location:Variant=site_cell(w,k,e)
				if not location is Array or location.size()!=2 or w.distance(at,w.pos(location))>radius:continue
				var site:=site_row(w,k,e)
				if site.is_empty() or not promising(w,best,k,site.id,site.p,at,radius,site.token):continue
				if w.Habitat.sight_clear(w,Vector3(at.x*32,at.y*32,16),Vector3(site.p.x*32,site.p.y*32,8)):offer(w,best,k,site.id,site.p,at,radius,spec.label,site.token)
				continue
			var a:Dictionary=w.animals.get(e.uid,{})
			if not wild(a):continue
			var p:Vector2i=w.pos(a.cell);var token:=event_token(e)
			if not promising(w,best,k,e.uid,p,at,radius,token) or not event_live(w,k,a,e,at):continue
			if scan_contact(w,at,a,radius):
				var label:String=spec.label
				if k=="war" and not w.duels.has(e.data.get("session","")):label="族群战争余波"
				offer(w,best,k,e.uid,p,at,radius,label,token)
	if not shared_scan:end_scan_context()
func scan(w,at:Vector2i,trainer:String="trainer:player")->Array:
	var best:Dictionary={}
	var radius:=18+rank(0)*6
	begin_scan_context(w,at)
	var scouts:=Partner.available_scouts(w,trainer,at)
	for id in local_ids(w,at,radius):
		var a:Dictionary=w.animals[id]
		var p:Vector2i=w.pos(a.cell)
		if w.distance(at,p)>radius:continue
		if not a.alive:
			if a.get("custody","")=="wild" and (a.get("held_item","")!="" or w.Meat.material_stock(a)>0) and promising(w,best,"salvage",id,p,at,radius):
				if visible_remains(w,at,a):offer(w,best,"salvage",id,p,at,radius,ENCOUNTERS.salvage.label)
			continue
		if a.is_egg:
			var kind:="adopt_egg" if cooling(w,{"kind":"exposed_egg","id":id}) else "exposed_egg"
			if promising(w,best,kind,id,p,at,radius) and exposed_egg(w,a):
				if scan_contact(w,at,a,radius):offer(w,best,kind,id,p,at,radius,ENCOUNTERS.exposed_egg.label)
			continue
		if not wild(a):continue
		var prey:String=a.get("bird_hunt",{}).get("prey","")
		var hunting:bool=prey!="" and wild(w.animals.get(prey,{})) and not a.bird_hunt.get("caught",false)
		var injured:bool=w.Vitals.percent(a)<75 or a.get("bleeding",0)>0
		var normal:bool=not injured and w.duel_of(id)=="" and not a.has("bird_hunt")
		var known:bool=(not exact_scan_context or a.get("relationships",{}).has(trainer)) and w.Trainer.relation(a,trainer).trust>=2 and w.Relations.interaction_attitude(a,trainer,w.minute)>0
		var territory:=false
		if w.Profiles.territoriality(a)>=0.50 and promising(w,best,"intrusion",id,p,at,radius):
			var home:Variant=w.Competition.center(w,a)
			territory=home!=null and w.distance(p,home)<=clampi(int(w.Profiles.get_profile(a).get("range_radius",5)),3,w.HomeRanges.RADIUS)
		var stray:bool=not a.parents.is_empty() and promising(w,best,"stray",id,p,at,radius) and visible_stray(w,a,at)
		var overlord:bool=a.has("strategic_self") and promising(w,best,"overlord",id,p,at,radius) and live_kind(w,"overlord",a,at)
		var shiny:bool=a.shiny and promising(w,best,"shiny",id,p,at,radius)
		var clue:String=Partner.visible_clue(a) if promising(w,best,"talented",id,p,at,radius) else ""
		var revenge:bool=a.get("relationships",{}).has(trainer) and promising(w,best,"revenge",id,p,at,radius) and live_kind(w,"revenge",a,at,trainer)
		if exact_scan_pruning and not ((hunting and promising(w,best,"hunt",id,p,at,radius,prey)) or (injured and promising(w,best,"aid",id,p,at,radius)) or (normal and promising(w,best,"scout",id,p,at,radius)) or (known and promising(w,best,"reunion",id,p,at,radius)) or territory or stray or overlord or shiny or revenge or clue!=""):continue
		if not scan_contact(w,at,a,radius):
			if not scouts.is_empty() and (shiny or clue!=""):
				var witness:=Partner.scout_witness(w,a,scouts)
				if witness!="":
					var kind:="shiny" if shiny else "talented"
					var label:String=w.Profiles.name_of(w.animals[witness].species_id)+"发现罕见外观 · "+w.Profiles.name_of(a.species_id)
					offer(w,best,kind,id,p,at,radius,label)
					if best.get(kind,{}).get("id")==id:best[kind].scout_by=witness
			continue
		var title:String=w.Profiles.name_of(a.species_id)
		var policy:Dictionary=w.Defense.human_policy(w,a,trainer,at)
		if not policy.is_empty():
			title+=" · 警戒"
		if stray:offer(w,best,"stray",id,p,at,radius,"离群幼体 · "+title)
		if overlord:offer(w,best,"overlord",id,p,at,radius,"地区霸主 · "+title)
		if shiny:offer(w,best,"shiny",id,p,at,radius,ENCOUNTERS.shiny.label+" · "+title)
		if clue!="":offer(w,best,"talented",id,p,at,radius,clue+" · "+title)
		if revenge:offer(w,best,"revenge",id,p,at,radius,ENCOUNTERS.revenge.label+" · "+title)
		if territory:offer(w,best,"intrusion",id,p,at,radius,("领地警戒 · " if policy.get("guard",false) else "领地边缘 · ")+title)
		if hunting:
			var label:String=title+"正在追猎"+w.Profiles.name_of(w.animals[prey].species_id) if knowledge_rank("hunt")>0 else "草木间传来追逐声"
			offer(w,best,"hunt",id,p,at,radius,label,prey)
		if injured:offer(w,best,"aid",id,p,at,radius,"受伤的"+title+(" · 生命 %d%%"%w.Vitals.percent(a) if state.known.has("aid") else ""))
		elif normal:offer(w,best,"scout",id,p,at,radius,"草木间有动静" if not state.known.has("scout") else title+" · Lv.%d"%a.level)
		if known:offer(w,best,"reunion",id,p,at,radius,ENCOUNTERS.reunion.label+" · "+title)
	scan_events(w,at,radius,best,true)
	for k in ["mud","sand","litter","tree","shrub","berry"]:
		for id in w.indexed_resource_ids(k,at,radius):
			var r:Dictionary=w.resources.get(id,{})
			if r.get("kind")!=k:continue
			if exact_scan_context and w.distance(at,w.pos(r.cell))>radius:continue
			if k in ["shrub","berry"]:
				var B=w.Entities.Berries
				var n:int=int(r.stock) if k=="berry" else int(r.get("environment",{}).get("products",{}).get("fruit",0))
				if n>0 and (k=="berry" or B.is_plant(r)) and B.wild_food(B.id_of(r)):
					var p:Vector2i=w.pos(r.cell)
					if promising(w,best,"fruit",id,p,at,radius) and w.Habitat.sight_clear(w,Vector3(at.x*32,at.y*32,16),Vector3(p.x*32,p.y*32,12)):
						offer(w,best,"fruit",id,p,at,radius,"成熟果源 · "+("树上" if k=="shrub" else "地面")+" ×%d"%n)
				continue
			if k=="tree":
				if not r.has("nest") and r.get("extra_nests",{}).is_empty():
					if int(r.get("stock",0))>=4 and promising(w,best,"nest",id,w.pos(r.cell),at,radius,"build") and w.Nests.can_accept(w,r):
						offer(w,best,"nest",id,w.pos(r.cell),at,radius,"适合搭巢的树 · 取材 4", "build")
					continue
				for n in w.Nests.entries(r):
					var label:String="有蛋的巢" if n.egg!="" else "林间巢穴"
					if n.egg!="" and int(n.get("weather_damage",0))>0:
						var p:Vector2i=w.pos(r.cell)
						if promising(w,best,"storm_nursery",id,p,at,radius,n.id) and w.Habitat.sight_clear(w,Vector3(at.x*32,at.y*32,16),Vector3(p.x*32,p.y*32,12)):
							offer(w,best,"storm_nursery",id,p,at,radius,ENCOUNTERS.storm_nursery.label,n.id)
						continue
					if knowledge_rank("nest")>0 and not site_previous(w,r,n).is_empty():label+=" · "+nest_notice(w,r,n)
					offer(w,best,"nest",id,w.pos(r.cell),at,radius,label,n.id)
			else:
				var t:Dictionary=r.get("environment",{}).get("track",{})
				if not Tracks.fresh(r,w.minute):continue
				var p:Vector2i=w.pos(r.cell)
				var rare_mark:bool=t.has("size_mark") and w.distance(at,p)<=8+rank(0)*2 and w.Habitat.sight_clear(w,Vector3(at.x*32,at.y*32,16),Vector3(p.x*32,p.y*32,8))
				if rare_mark and best.has("trail") and not best.trail.get("rare_mark",false):best.erase("trail")
				if not rare_mark and best.get("trail",{}).get("rare_mark",false):continue
				offer(w,best,"trail",id,p,at,radius,("异常细小的足迹" if t.size_mark=="small" else "异常宽大的足迹") if rare_mark else ("带血的足迹" if t.get("blood",false) else "新鲜足迹"),Tracks.token(t))
				if rare_mark and best.get("trail",{}).get("id","")==id:best.trail.rare_mark=true
	# No omniscient distant actor lookup: only real local entrance
	# geometry and observed bodies/tracks become leads.
	for id in w.caves:
		var cave:Dictionary=w.caves[id]
		for i in range(cave.portals.size()):
			var portal:Dictionary=cave.portals[i]
			if not portal.get("open",false) or portal.get("aquatic",false):continue
			offer(w,best,"den",id,w.pos(portal.surface),at,radius,"岩缝间的洞口" if knowledge_rank("den")==0 else ("兽穴入口" if cave.kind=="burrow" else "山洞入口"),str(i))
	var result:Array=[]
	var priority:Array=["rare_hunted","last_stand","succession","revenge","pursuit_crossing","fallen","ascended","prodigy","rare_hatch","shiny","talented","exposed_egg","adopt_egg","forced_landing","storm_nursery","fission","first_flight","fire","evacuation","erosion","breach","waterway","ruin","flood","pack","war","awakening","kill_site","hunt","aid","trail","nest","den","scout"]
	for k in priority+ENCOUNTERS.keys().filter(func(k):return not priority.has(k)):
		if best.has(k):result.append(best[k])
	var lead:=pursuit_row(w,at,trainer)
	if not lead.is_empty():
		result=result.filter(func(r):return r.id!=lead.id or r.kind!=lead.kind)
		result.push_front(lead)
	end_scan_context()
	return result
func wild(a:Dictionary)->bool:
	return a.get("alive",false) and a.hp>0 and not a.is_egg and a.species_id!="HUMAN" and a.get("custody","wild")=="wild" and not a.has("underground") and not a.has("containment")
func nearby(w,at:Vector2i,r:Dictionary)->bool:
	if w.region_id(at)!=w.region_id(r.p):return false
	if r.has("scout_by"):
		var a:Dictionary=w.animals.get(r.id,{})
		if a.is_empty() or not w.Trainer.physical_contact(w,at,a,reach(r.kind)):return false
	if not actor_domain(r.kind):
		var d:Vector2i=(r.p-at).abs()
		return maxi(d.x,d.y)<=1
	return w.distance(at,r.p)<=reach(r.kind)
func reach(k:String)->int:return int(rule_for(k).reach)+int(rule_for(k).get("reach_rank",0))*rank(2)
func cost(k:String)->int:return int(rule_for(k).energy)-int(rule_for(k).get("energy_rank",0))*rank(2)
func fail(message:String)->Dictionary:return {"ok":false,"message":message}
func success(message:String,rep:int=0,next:Dictionary={},contacts:Array=[],observations:Array=[])->Dictionary:return {"ok":true,"message":message,"rep":rep,"next":next,"contacts":contacts,"observations":observations}
func observe_actor(c:Dictionary)->Dictionary:
	var w=c.w;var a:Dictionary=c.target;var at:Vector2i=c.at;var trainer:String=c.trainer
	var msg:=""
	var safe:bool=w.Defense.human_reaction(w,a,c.hero).is_empty()
	if not safe:
		w.Defense.human_notice(w,a,c.hero)
		return fail("已被警戒，先退到安全距离")
	var close:bool=w.distance(at,w.pos(a.cell))<=2 and absf(w.Motor.point3(w,a).z-w.Motor.point3(w,c.hero).z)<=36
	if close and w.Defense.human_contact_allowed(w,a,trainer,at) and w.Trainer.greet(w,trainer,at,a.uid):
		msg=w.Profiles.name_of(a.species_id)+" · Lv.%d · 饥饿 %d · 口渴 %d"%[a.level,a.hunger,a.thirst]
	else:msg="远距离观察 "+w.Profiles.name_of(a.species_id)+" · 没有直接接触"
	if close and knowledge_rank("scout")>=1:
		var appraisal:=Partner.appraisal(w,a)
		if not appraisal.is_empty():msg+=" · "+"、".join(appraisal)
	return success(msg)
func treat_actor(c:Dictionary)->Dictionary:
	var w=c.w;var a:Dictionary=c.target;var hero:Dictionary=c.hero;var trainer:String=c.trainer;var medicine:bool=c.options.get("medicine",false)
	var msg:="";var rep:=0
	var bleeding:bool=a.get("bleeding",0)>0
	if w.Vitals.percent(a)>=75 and not bleeding:return fail("它已不需要包扎")
	var healed:float=0.0
	if medicine:
		var bag=w.Trainer.bag(w,trainer)
		var step:=Items.effect_step("POTION","heal")
		if bag==null or step.is_empty() or bag.quantity("POTION")<=0:return fail("没有可用伤药")
		if w.Vitals.percent(a)>=100.0:return fail("无需消耗伤药")
		# Use the canonical item rule and debit the existing bag,
		# never create a parallel medicine inventory.
		var cap:int=w.Vitals.maximum(a)
		var amount:int=Items.heal_amount(step,cap)
		if amount<=0 or not bag.remove("POTION"):return fail("没有可用伤药")
		healed=w.Vitals.change(a,100.0*amount/maxi(1,cap))
		if healed<=0:return fail("未能恢复")
		w.trainers[trainer].bag=bag.snapshot()
		w.event("fieldwork_medicine",hero.uid,{"patient":a.uid,"item":"POTION","hp_percent":healed})
	else:healed=w.Vitals.change(a,16+6*rank(1))
	if healed<=0 and not bleeding:return fail("未能恢复")
	if bleeding:w.Injury.stop_bleeding(w,a)
	rep=1;msg=("伤药 ×1 · " if medicine else "")+("止血 · " if bleeding else "")+"恢复 %.0f%% 生命，建立信任"%healed
	return success(msg,rep,{},[[a,2 if local_repute(w)>=3 else 1,"aid"]])
func hunt_actor(c:Dictionary)->Dictionary:
	var w=c.w;var a:Dictionary=c.target;var hero:Dictionary=c.hero;var at:Vector2i=c.at;var trainer:String=c.trainer;var r:Dictionary=c.row
	var claim:bool=c.options.get("claim",false);var msg:="";var rep:=0;var contacts:Array=[]
	var prey:Dictionary=w.animals.get(r.token,{})
	if not wild(prey) or a.get("bird_hunt",{}).get("prey","")!=r.token or a.bird_hunt.get("caught",false):return fail("猎物已经脱离")
	var ratio:=intervention_ratio(w,hero,a,trainer)
	if c.rule.get("observe",false):
		if not w.Defense.human_reaction(w,a,hero).is_empty():
			w.Defense.human_notice(w,a,hero)
			return fail("猎手已经察觉人类，先退远观察")
		msg="%s追逐%s · %s"%[w.Profiles.name_of(a.species_id),w.Profiles.name_of(prey.species_id),"现有实力可尝试干预" if ratio>=1.0 else "猎手占优，贸然干预可能失败"]
	else:
		if ratio<1.0:return fail("猎手没有退让 · 先观察、带出伙伴或亲自战斗")
		var hunters:=hunting_party(w,a)
		for member in hunters:
			if w.duel_of(member.uid)!="" or not w.Trainer.physical_contact(w,at,member,reach("hunt")):return fail("暂时无法确保猎物脱离所有猎手")
		for member in hunters:
			w.Birds.end_hunt(w,member,"interrupted")
			w.Defense.alert(w,member,hero.uid,at,"intruder")
			contacts.append([member,-1,"interrupted_hunt"])
		if not claim:
			contacts.append([prey,1,"rescued"])
			rep=2;msg="追猎中断，猎物有机会逃走了"
		else:msg="猎手退开，尝试收服"
	return success(msg,rep,{},contacts)
func observe_portal(c:Dictionary)->Dictionary:
	var w=c.w;var r:Dictionary=c.row;var at:Vector2i=c.at
	var msg:=""
	var cave:Dictionary=w.caves.get(r.id,{})
	var i:=int(r.token)
	if cave.is_empty() or i<0 or i>=cave.portals.size() or not cave.portals[i].get("open",false) or cave.portals[i].get("aquatic",false) or w.pos(cave.portals[i].surface)!=r.p or not nearby(w,at,r):return fail("入口已经变化")
	msg=("兽穴" if cave.kind=="burrow" else "山洞")+" · 发现实际入口，靠近后用 E 进入"
	if knowledge_rank("den")>0:msg+=" · 洞内地形需要亲自探索"
	return success(msg)
func observe_trace(c:Dictionary)->Dictionary:
	var w=c.w;var r:Dictionary=c.row;var tree:Dictionary=c.target
	var msg:="";var next_focus:Dictionary={}
	var t:Dictionary=tree.get("environment",{}).get("track",{})
	if not Tracks.fresh(tree,w.minute) or Tracks.token(t)!=r.token:return fail("足迹已被覆盖")
	var knowledge:=knowledge_rank("trail")
	var age:int=w.minute-int(t.minute)
	var species:String=w.Profiles.name_of(t.species) if knowledge>=1 else "尚不能辨认种类"
	var time_hint:String=("%d 分钟前"%age) if knowledge>=2 else ("不久前" if age<30 else "已有一段时间")
	msg=species+" · "+time_hint+"往"+{2:"南",4:"西",6:"东",8:"北"}[int(t.direction)]
	if t.get("blood",false):msg+=" · 带血，可能受伤"
	if t.has("size_mark") and t.has("source"):
		pursuit_world=w.get_instance_id()
		pursuit={"kind":"talented","id":t.source,"p":r.p,"label":"疑似罕见体型","minute":int(t.minute),"until":mini(w.minute+30,int(t.minute)+Tracks.track_lifetime(tree)),"trace_minute":int(t.minute)}
		msg+=" · 足迹尺寸异常，可能是特殊体型；需要实际观察确认"
	next_focus=trail_successor(w,r,t)
	if not next_focus.is_empty():msg+=" · "+("还有一段足迹" if next_focus.certain and knowledge>=1 else "可能的延续痕迹")+"："+bearing(next_focus.p-r.p)
	else:
		next_focus=visible_trace_end(w,c.at,t)
		if not next_focus.is_empty():msg+=" · "+next_focus.label+"："+bearing(next_focus.p-c.at)
	return success(msg,0,next_focus)
func guarded_work(c:Dictionary)->bool:
	var w=c.w;var hero:Dictionary=c.hero
	for id in local_ids(w,c.at,w.Defense.HUMAN_SIGHT):
		var guard:Dictionary=w.animals[id]
		if not wild(guard) or w.distance(w.pos(guard.cell),c.at)>w.Defense.HUMAN_SIGHT:continue
		var policy:Dictionary=w.Defense.human_reaction(w,guard,hero)
		if not policy.get("guard",false):continue
		w.Defense.human_notice(w,guard,hero)
		return true
	return false
func harvest_fruit(c:Dictionary)->Dictionary:
	var w=c.w;var B=w.Entities.Berries;var r:Dictionary=c.target
	if guarded_work(c):return fail("领地主人正在警戒，不能安全采摘")
	var bag=w.Trainer.bag(w,c.trainer)
	var item:String=B.id_of(r) if r.kind=="berry" else B.harvest_id(r)
	if not B.wild_food(item) or bag==null or bag.quantity(item)>=bag.capacity(item):return fail("没有可食树果或背包已满")
	var pile:String=r.id if r.kind=="berry" else B.harvest(w,r,c.at,c.hero.uid,1)
	if pile=="":return fail("果实已被吃掉或无法采摘")
	var n:int=B.pickup(w,w.resources[pile],c.at,c.trainer)
	if n<=0:
		if r.kind=="shrub":return success("果实已落地 · 靠近拾取")
		return fail("背包已满或果实已被取走")
	return success("拾取真实树果 ×%d"%n)
func work_nest(c:Dictionary)->Dictionary:
	var w=c.w;var hero:Dictionary=c.hero;var tree:Dictionary=c.target;var r:Dictionary=c.row
	if guarded_work(c):return fail("附近有警戒的领地主人，不能安心搭巢或修补")
	var msg:="";var rep:=0;var observations:Array=[]
	if r.token=="build":
		if tree.kind!="tree" or tree.has("nest") or int(tree.get("stock",0))<4 or not w.Nests.can_accept(w,tree):return fail("枝叶不足，或巢位已有人使用")
		var nest:Dictionary=w.Nests.choose(w,tree,true)
		if nest.is_empty():return fail("没有可用巢位")
		if not w.Nests.contribute(w,tree,nest,w.Nests.CAPACITY,0):return fail("枝叶不足")
		w.event("nest_material",hero.uid,{"tree":tree.id,"nest":nest.id,"amount":w.Nests.CAPACITY,"branch":0})
		observations.append([site_key(w,tree,nest),nest_signature(w,tree,nest)])
		msg="新巢已搭好 · 明天回来看看是否有住客"
	else:
		for n in w.Nests.entries(tree):
			if n.id!=r.token:continue
			if r.kind=="storm_nursery" and (n.egg=="" or int(n.get("weather_damage",0))<=0):return fail("风暴损伤已不存在")
			var previous:=site_previous(w,tree,n)
			var notice:=nest_notice(w,tree,n)
			if n.egg!="" and int(n.get("weather_damage",0))>0:
				var egg:Dictionary=w.animals.get(n.egg,{})
				if egg.is_empty() or not egg.alive or not egg.is_egg:return fail("蛋巢已变化")
				# An occupied nursery is not public property. Living parents
				# must actually tolerate contact, not merely be out of sight.
				for parent_id in egg.parents:
					var parent:Dictionary=w.animals.get(parent_id,{})
					if parent.is_empty() or not parent.alive:continue
					if not w.Defense.human_contact_allowed(w,parent,c.trainer,c.at):return fail("亲代尚未允许接近蛋巢")
				if not exposed_egg(w,egg) and (egg.parents.is_empty() or egg.parents.any(func(id):return not w.animals.has(id))):return fail("无法确认离区亲代是否允许接近")
				var missing:int=mini(int(n.weather_damage),w.Nests.required(egg)-int(n.materials))
				var branches:int=mini(maxi(0,missing),int(tree.get("environment",{}).get("products",{}).get("branch",0)))
				var leaves:int=mini(maxi(0,missing-branches),int(tree.stock))
				if not w.Nests.contribute(w,tree,n,leaves,branches,true):return fail("缺乏巢材或蛋巢已修复")
				w.event("nest_material",hero.uid,{"tree":tree.id,"nest":n.id,"amount":leaves+branches,"branch":branches})
				rep=1;msg="修复风暴损伤的原巢 · 材料 +%d"%(leaves+branches)
			elif n.egg=="" and int(n.materials)<w.Nests.CAPACITY and int(tree.get("environment",{}).get("products",{}).get("branch",0))>0:
				if not w.Nests.contribute(w,tree,n,0,1):return fail("枝条不足")
				rep=1;msg="取树上枯枝补巢 · 材料 %d"%n.materials
			else:
				if previous==nest_signature(w,tree,n):return fail(notice+"，没有新的见闻")
				msg="巢中有蛋" if n.egg!="" else "空巢 · 材料 %d · 附近缺枝或巢已完整"%n.materials
			observations.append([site_key(w,tree,n),nest_signature(w,tree,n)])
			msg+=" · "+notice
			break
		if msg=="":return fail("巢已经消失")
	return success(msg,rep,{},[],observations)
# A single physical transaction for any trained human and its own
# progression state. Presentation, navigation and input are callers.
func offer_food(c:Dictionary)->Dictionary:
	var w=c.w
	var placed:String=w.Entities.Berries.offer(w,c.hero,w.pos(c.target.cell))
	if placed=="":return fail("没有可放置的树果或空地")
	return success("已放置真实树果 ×1 · 退开等待，吃不吃由野生个体决定")
func observe_intrusion(c:Dictionary)->Dictionary:
	var w=c.w;var a:Dictionary=c.target;var at:Vector2i=c.at;var who:String=c.trainer
	if not w.Defense.human_reaction(w,a,c.hero).is_empty():
		w.Defense.human_notice(w,a,c.hero);return fail("领地仍在警戒，后退到安全距离")
	var home:Variant=w.Competition.center(w,a)
	if home==null or w.Profiles.territoriality(a)<0.50:return fail("未发现明确的领地")
	return success("在安全距离观察领地 · "+w.Profiles.name_of(a.species_id))
func witness(c:Dictionary)->Dictionary:
	var w=c.w;var r:Dictionary=c.row
	var e:=live_event(w,r.kind,r.id,r.token)
	if e.is_empty() or not event_live(w,r.kind,c.target,e,c.at):return fail("现场已经过去")
	if not w.Defense.human_reaction(w,c.target,c.hero).is_empty():
		w.Defense.human_notice(w,c.target,c.hero);return fail("已进入警戒范围，先后退观察")
	var detail:="";var next:Dictionary={}
	match r.kind:
		"last_stand","rare_hunted":
			var prey:Dictionary=w.animals[e.data.prey]
			detail=" · "+w.Profiles.name_of(prey.species_id)+"剩余生命 %.0f%% · 捕猎正在结算，迟到可能只剩遗骸"%w.Vitals.percent(prey)
		"succession":
			var rival:Dictionary=w.animals[e.data.leader]
			detail=" · 正在挑战"+w.Profiles.name_of(rival.species_id)+"，战果不等于自动继任"
		"forced_landing":
			detail=" · 已真实着陆，仍有伤势；允许接触后才能救护"
			next={"kind":"aid","id":c.target.uid,"p":w.pos(c.target.cell),"token":"","label":"紧急降落后的伤者"}
		"first_flight":
			detail=" · 正在学习跟随或独立觅食，亲代可能在附近"
			var parent:Dictionary=w.animals.get(c.target.bird_fledge.get("parent",""),{})
			if wild(parent) and w.Trainer.physical_contact(w,c.at,parent,18+rank(0)*6):
				next={"kind":"scout","id":parent.uid,"p":w.pos(parent.cell),"token":"","label":"正在引导幼鸟的亲代"}
		"fission":
			detail=" · 原族群和新族群仍真实存在，领地格局可能改变"
			var old:Dictionary=w.tribes[e.data.tribe]
			var rival:Dictionary=w.animals.get(old.get("leader",""),{})
			if wild(rival) and w.Trainer.physical_contact(w,c.at,rival,18+rank(0)*6):
				next={"kind":"scout","id":rival.uid,"p":w.pos(rival.cell),"token":"","label":"原族群首领"}
		"raid":detail=" · 同族正在共同前往猎场，尚未保证捕猎成功"
		"pack":detail=" · %d只猎手正在实际攻击同一猎物"%maxi(1,w.duels.get(e.data.get("session",""),{}).get("ids",[]).size()-1)
		"weather_escape":detail=" · "+str(e.data.get("weather",""))+" · 根据实际避险路线观察"
		"war":detail=" · 正在交战，不能无条件加入任一阵营" if w.duels.has(e.data.get("session","")) else " · 战斗已经结束，可观察伤者和真实遗留物资"
		"awakening":
			detail=" · "+w.Realtime.Program.describe(e.data.recipe)
		"fallen":
			detail=" · 真实领地战绩已失去优势，仍需防备原有领地与亲族"
			var a:Dictionary=c.target
			if w.Vitals.percent(a)<75 or a.get("bleeding",0)>0:
				next={"kind":"aid","id":a.uid,"p":w.pos(a.cell),"token":"","label":"落败后的伤者"}
			else:
				var rival:Dictionary=w.animals.get(e.data.opponent,{})
				if wild(rival) and w.Trainer.physical_contact(w,c.at,rival,18+rank(0)*6):
					next={"kind":"scout","id":rival.uid,"p":w.pos(rival.cell),"token":"","label":"击败它的竞争者"}
			if not next.is_empty() and cooling(w,next):next={}
			if not next.is_empty():detail+=" · "+next.label+"："+bearing(next.p-c.at)
		"ascended":detail=" · 已积累跨领地的真实胜负优势"
		"prodigy":detail=" · 曾逼退等级明显更高的竞争者，并非仅凭资质数值"
	if not next.is_empty() and cooling(w,next):next={}
	return success(ENCOUNTERS[r.kind].label+" · 实地观察 "+w.Profiles.name_of(c.target.species_id)+detail,0,next)
func reunite(c:Dictionary)->Dictionary:
	var w=c.w;var a:Dictionary=c.target;var who:String=c.trainer
	if w.Relations.interaction_attitude(a,who,w.minute)<=0 or w.Trainer.relation(a,who).trust<2:return fail("这只个体暂时不熟悉")
	if not w.Trainer.greet(w,who,c.at,a.uid):return fail("它暂时不愿接近")
	return success("重逢 · "+w.Profiles.name_of(a.species_id)+" · 信任有所增加")
func salvage(c:Dictionary)->Dictionary:
	var w=c.w;var a:Dictionary=c.target;var who:String=c.trainer
	if guarded_work(c):return fail("附近有警戒个体，无法安全拾取")
	var item:String=a.held_item
	var took:bool=w.Meat.collect_held(w,a,c.at,"",who)
	var n:int=w.Meat.collect_material(w,a,c.at,"",who)
	if not took and n<=0:return fail("物资已被取走或无法携带")
	return success("拾取遗留物资"+(" · "+item if took else "")+(" · 材料 ×%d"%n if n>0 else ""))
func perform(w,hero:Dictionary,r:Dictionary,options:Dictionary={})->Dictionary:
	if r.get("kind")=="exposed_egg" and options.get("adopt",false):
		r=r.duplicate();r.kind="adopt_egg"
	var kind:String=r.get("kind","")
	var rule:=rule_for(kind)
	if not rule.has("run"):return fail("未知行动")
	if w.biology_pending() or hero.is_empty() or not is_same(w.animals.get(hero.get("uid",""),{}),hero) or hero.get("species_id")!="HUMAN" or not hero.alive or hero.hp<=0 or hero.energy<cost(kind) or w.duel_of(hero.uid)!="" or hero.has("underground"):return fail("先脱战并恢复体力")
	var trainer:String=w.HumanNPC.owner(hero);var at:Vector2i=w.pos(hero.cell)
	if not w.trainers.has(trainer):return fail("训练家尚未就绪")
	if options.get("medicine",false) and not rule.get("medicine",false):return fail("此处不需要伤药")
	if options.get("claim",false) and not rule.get("claim",false):return fail("未知行动")
	if not rule.get("deferred",false):
		if cooling(w,r):return fail("已经处理过了")
		if not reserve_credit(w):return fail("今天的练习已经足够，先继续探索")
	var target:Dictionary={}
	var source_level:int=hero.level
	match rule.domain:
		"actor":
			target=w.animals.get(r.id,{})
			if not wild(target) or w.region_id(w.pos(target.cell))!=w.region_id(at) or not w.Trainer.physical_contact(w,at,target,reach(kind)) or (not rule.get("combat",false) and w.duel_of(target.uid)!=""):return fail("目标被遮挡、已离开或正在战斗")
			# Witness from a distance; touching, treating and greeting require
			# acceptance. Intervention is a hostile act and uses real strength.
			if rule.run in ["reunite","treat_actor"] and not w.Defense.human_contact_allowed(w,target,trainer,at):
				w.Defense.human_notice(w,target,hero)
				return fail("它警惕陌生人类，不允许接触")
			source_level=int(target.level)
			if absf(w.Motor.point3(w,target).z-w.Motor.point3(w,hero).z)>36 and not rule.get("vertical",false):return fail("目标太高，等它落下来")
		"egg":
			target=w.animals.get(r.id,{})
			if not exposed_egg(w,target) or not w.Trainer.physical_contact(w,at,target,reach(kind)) or w.region_id(w.pos(target.cell))!=w.region_id(at):return fail("蛋已经孵化、消失或受到亲代照护")
			if absf(w.Motor.point3(w,target).z-w.Motor.point3(w,hero).z)>maxf(36.0,w.SpatialMotion.volume(hero).z*2.0+12.0):return fail("蛋的位置过高，需要实际接近")
		"corpse":
			target=w.animals.get(r.id,{})
			if target.is_empty() or not w.Meat.body_collectable(w,target,at,"",trainer):return fail("遗留物已经消失或太远")
		"resource":
			target=w.resources.get(r.id,{})
			if target.is_empty() or w.pos(target.cell)!=r.p or not nearby(w,at,r):return fail("线索已消失")
		"site":
			if not nearby(w,at,r) or site_event(w,r).is_empty():return fail("现场已变化或太远")
		"portal":
			target=w.caves.get(r.id,{})
			if target.is_empty() or not nearby(w,at,r):return fail("入口已经变化")
	var ctx:Dictionary={"w":w,"hero":hero,"trainer":trainer,"at":at,"row":r,"target":target,"options":options,"rule":rule}
	var outcome:Dictionary=call(rule.run,ctx)
	if not outcome.ok:return outcome
	for contact in outcome.contacts:
		w.Trainer.Relations.interaction(contact[0],trainer,contact[2],int(contact[1]),w.minute)
	for memory in outcome.observations:remember_observation(memory[0],memory[1])
	var topic:=action_topic(kind)
	var i:int=TOPICS[topic].branch;var before:=rank(i)
	# Pay only after native work succeeds; the common cooldown and
	# credit path is used for both explicit and receipt-driven actions.
	Size.pay_energy(hero,maxf(0.0,hero.energy-cost(kind)))
	if rule.get("deferred",false):return outcome
	commit_credit(w,topic,key(r,w),outcome.rep,int(rule.get("cooldown",1440)))
	var xp:int=w.Experience.grant(w,hero,source_level,12.0 if outcome.rep>0 else 5.0,"fieldwork")
	outcome.message+=" · "+BRANCH[i]+("升级！" if before<rank(i) else "+1")+" · 经验+%d"%xp+(" · 声望+%d"%outcome.rep if outcome.rep>0 else "")
	return outcome
