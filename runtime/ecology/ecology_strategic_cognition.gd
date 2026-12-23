extends RefCounted
## Bounded, persistent beliefs and strategic utility; physical actions stay with existing owners.
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Atlas=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
const Climate=preload("res://runtime/ecology/ecology_climate.gd")
const MEMORY_DAYS=7
const MAX_RIVALS=12
const INTERVAL=180

static func region(w)->String:
	return str(w.get_meta("region_id",Atlas.ANCHOR))

static func eligible(a:Dictionary)->bool:
	return a.get("alive",false) and a.get("custody")=="wild" and not a.get("is_egg",false) and not a.has("containment") and Profiles.stage(a,"adult") and bool(Profiles.get_profile(a).get("mobile",false))

static func venue(a:Dictionary)->String:
	return str(a.get("underground",{}).get("cave",""))

static func location(w,a:Dictionary)->Vector2i:
	return w.pos(a.get("underground",{}).get("cell",a.cell))

static func same_medium(a:Dictionary,b:Dictionary)->bool:
	return venue(a)==venue(b) and Profiles.aquatic_resident(a)==Profiles.aquatic_resident(b)

static func record(w,winner:Dictionary,loser:Dictionary,claim:Dictionary)->void:
	# Only actual territorial withdrawals or settled contests; never a level threshold.
	if not eligible(winner) or not eligible(loser) or not same_medium(winner,loser) or winner.uid==loser.uid or claim.get("kind")!="territory":return
	var cave:=venue(winner)
	var p:Vector2i=w.pos(claim.center)
	if cave=="" and not w.inside(p):return
	if cave!="" and (not w.caves.has(cave) or not w.Caves.bounds(w.caves[cave]).has_point(p)):return
	for a in [winner,loser]:
		var foe:Dictionary=loser if a.uid==winner.uid else winner
		var prior:Dictionary=influence(w,a) if a.has("strategic_self") else {"active":false}
		var d:Dictionary=a.get("strategic_self",{})
		var rows:Dictionary=d.get("rivals",{})
		if d.get("region","")!=region(w) or d.get("cave","")!=cave or not d.has("center") or w.distance(w.pos(d.center),p)>18:
			rows={};d={"region":region(w),"cave":cave,"center":w.xy(p),"since":w.minute,"confidence":float(d.get("confidence",0.5))}
		var old:Dictionary=rows.get(foe.uid,{})
		var wins:bool=a.uid==winner.uid
		if int(old.get("minute",-9999))==w.minute and old.get("won")==wins:continue
		var side:String=w.Tribes.group_of(w,foe.uid)
		rows[foe.uid]={"minute":w.minute,"won":wins,"cell":w.xy(p),"side":side if side!="" else str(foe.uid)}
		if rows.size()>MAX_RIVALS:
			var ids:Array=rows.keys();ids.sort_custom(func(x,y):return int(rows[x].minute)<int(rows[y].minute))
			rows.erase(ids[0])
		var learning:float=0.08+0.16*float(Traits.traits(a).curiosity)
		d.confidence=clampf(lerpf(float(d.get("confidence",0.5)),1.0 if wins else 0.0,learning),0.05,0.95)
		d.rivals=rows;d.last=w.minute
		a.strategic_self=d
		w.event("strategic_contest_learned",a.uid,{"opponent":foe.uid,"won":wins,"center":w.xy(p)})
		var current:=influence(w,a)
		if prior.active!=current.active:
			w.event("overlord_ascended" if current.active else "overlord_fallen",a.uid,{"opponent":foe.uid,"center":w.xy(p),"cave":cave,"wins":current.wins,"losses":current.losses})
		if wins and int(foe.level)>=maxi(int(a.level)+5,ceili(float(a.level)*1.5)):
			w.event("underdog_victory",a.uid,{"opponent":foe.uid,"level":a.level,"opponent_level":foe.level,"center":w.xy(p),"cave":cave})

static func influence(w,a:Dictionary)->Dictionary:
	var d:Dictionary=a.get("strategic_self",{})
	var result:Dictionary={"wins":0,"losses":0,"sectors":0,"active":false,"confidence":float(d.get("confidence",0.5))}
	if not eligible(a) or d.get("region","")!=region(w) or d.get("cave","")!=venue(a) or not d.has("center"):return result
	if w.distance(location(w,a),w.pos(d.center))>24:return result
	var sectors:Dictionary={};var sides:Dictionary={};var latest_win:=-1;var latest_loss:=-1
	for row in d.get("rivals",{}).values():
		if w.minute-int(row.minute)>MEMORY_DAYS*1440:continue
		if row.won:
			result.wins+=1;latest_win=maxi(latest_win,int(row.minute))
			sides[row.side]=true
			var p:Vector2i=w.pos(row.cell);sectors[Vector2i(floori(p.x/6.0),floori(p.y/6.0))]=true
		else:
			result.losses+=1;latest_loss=maxi(latest_loss,int(row.minute))
	result.sectors=sectors.size()
	result.active=a.hp>0 and sides.size()>=2 and result.wins>result.losses and result.sectors>=2 and w.minute-int(d.since)>=720 and latest_win>latest_loss and w.minute-latest_win<=2880
	return result

static func region_goal(w,a:Dictionary)->String:
	var d:Dictionary=influence(w,a)
	if d.wins==0 and d.losses==0:return ""
	var t:Dictionary=Traits.traits(a)
	if a.hunger>=40 or a.thirst>=45 or a.energy<45 or Vitals.percent(a)<65:return "recover"
	if d.losses>d.wins or (d.losses>0 and d.confidence<0.40):return "avoid"
	if d.active:return "expand" if float(t.courage)>0.66 and d.confidence>0.72 else "defend"
	return "explore" if float(t.curiosity)>0.50 else "defend"

static func plan_group(w,g:Dictionary,food:String)->String:
	var leader:Dictionary=w.animals.get(g.get("leader",""),{})
	if leader.is_empty():return ""
	var prev:Dictionary=g.get("strategy",{})
	if prev.get("leader")==leader.uid and int(prev.get("members",-1))==g.members.size() and w.minute-int(prev.get("minute",-9999))<INTERVAL:return str(prev.get("goal",""))
	var center:Vector2i=w.pos(g.get("territory",leader.cell))
	var n:=0;var young:=0;var hunger:=0.0;var thirst:=0.0;var fatigue:=0.0;var trust:=0.0;var danger:=0.0;var observers:Array=[]
	for uid in g.members:
		var a:Dictionary=w.animals.get(uid,{})
		if a.is_empty() or not a.alive:continue
		n+=1;young+=int(not eligible(a));hunger+=float(a.hunger);thirst+=float(a.thirst);fatigue+=100.0-float(a.energy)
		if not a.has("underground") and not a.is_egg and a.hp>0:observers.append(w.pos(a.cell))
		if uid!=leader.uid:trust+=float(a.relationships.get(leader.uid,{}).get("trust",0))/100.0
		for row in a.get("strategic_self",{}).get("rivals",{}).values():
			if a.get("strategic_self",{}).get("region")==region(w) and a.get("strategic_self",{}).get("cave","")==venue(leader) and not row.won and w.minute-int(row.minute)<=1440 and w.distance(w.pos(row.cell),location(w,leader))<=18:danger+=1.0
	var stock:=0.0;var capacity:=0.0
	# Group knowledge is bounded to witnessed local patches. Unseen stock is
	# not read, and stale observations are estimates, not actual inventory.
	var known:Dictionary={}
	if prev.get("food")==food and prev.get("leader")==leader.uid:
		for id in prev.get("known",{}):
			var row:Dictionary=prev.known[id]
			if w.minute-int(row.minute)<=2880:known[id]=row
	var sensed:Array=[]
	for id in w.indexed_resource_ids(food,center,16):
		var r:Dictionary=w.resources.get(id,{})
		if r.is_empty() or r.kind!=food or w.distance(w.pos(r.cell),center)>16:continue
		var p:Vector2i=w.pos(r.cell)
		if not observers.any(func(q):return w.distance(q,p)<=4):continue
		sensed.append({"id":id,"cell":r.cell.duplicate(),"stock":float(r.stock),"capacity":float(r.capacity),"minute":w.minute})
	sensed.sort_custom(func(x,y):return w.distance(center,w.pos(x.cell))<w.distance(center,w.pos(y.cell)))
	for row in sensed.slice(0,24):
		known[row.id]=row
	var recent:Array=known.keys()
	recent.sort_custom(func(x,y):return int(known[x].minute)>int(known[y].minute) if known[x].minute!=known[y].minute else w.distance(center,w.pos(known[x].cell))<w.distance(center,w.pos(known[y].cell)))
	for id in recent.slice(24):known.erase(id)
	var target:Dictionary={};var target_score:=-INF;var patrol:Dictionary={};var patrol_score:=-INF
	for row in known.values():
		var d:int=w.distance(center,w.pos(row.cell))
		var freshness:=clampf(1.0-float(w.minute-int(row.minute))/2880.0,0.0,1.0)
		if d<=8:
			stock+=float(row.stock)*freshness;capacity+=float(row.capacity)*freshness
		if row.stock<=0:continue
		var value:float=float(row.stock)/maxf(1.0,float(row.capacity))*freshness
		if d>=6 and value-float(d)*0.025>target_score:target=row;target_score=value-float(d)*0.025
		if d>=3 and d<=12 and value+float(d)*0.025>patrol_score:patrol=row;patrol_score=value+float(d)*0.025
	var load:=maxf(1.0,float(n))
	var supply:=clampf(stock/maxf(1.0,capacity),0.0,1.0) if capacity>0 else 0.5
	var slope:=0.0
	if prev.get("center")==w.xy(center) and prev.get("food")==food and capacity>0:
		slope=clampf((supply-float(prev.get("supply",supply)))*360.0/maxf(1.0,float(w.minute-int(prev.get("minute",w.minute)))),-0.5,0.5)
	var projected:=clampf(supply+slope*2.0,0.0,1.0)
	var t:Dictionary=Traits.traits(leader);var confidence:float=float(leader.get("strategic_self",{}).get("confidence",0.5))
	var experience:Dictionary=leader.get("governance_memory",{})
	var pressure:=maxf(hunger/load,thirst/load)/100.0
	var care:=float(young)/load
	var threat:=clampf(danger/load,0,1)
	var aim:String=str(prev.get("aim",""))
	var aim_since:int=int(prev.get("aim_since",w.minute))
	if aim=="" or pressure>0.65 or (w.minute-aim_since>=1440 and prev.get("leader")==leader.uid) or prev.get("leader")!=leader.uid:
		var next:="survive" if pressure>0.65 or projected<0.25 else "secure" if threat>0.25 else "grow" if float(t.cooperation)>0.62 else "expand" if float(t.courage)>0.63 and confidence>0.55 else "maintain"
		if next!=aim:aim=next;aim_since=w.minute
	var scores:Dictionary={"recover":pressure*1.4+fatigue/load/100.0,"nursery_watch":care*(1.0+float(t.cooperation))+threat*care,"migration":(1.0-projected)*0.9+pressure*0.5-care*0.9 if capacity>0 else pressure*0.4,"patrol":0.30+float(t.curiosity)*0.30+(1.0-supply)*0.15,"border_watch":threat*float(t.courage)*confidence+float(t.courage)*0.25-care*0.4,"gather":0.25+(1.0-trust/maxf(1.0,load-1.0))*float(t.cooperation)*0.65}
	if aim=="secure":scores.border_watch+=0.18;scores.nursery_watch+=0.10
	elif aim=="grow":scores.nursery_watch+=0.14;scores.gather+=0.12
	elif aim=="expand":scores.patrol+=0.12;scores.border_watch+=0.14
	elif aim=="survive":scores.migration+=0.10;scores.recover+=0.15
	# Utility is not permission to execute an impossible action.
	if young==0:scores.nursery_watch=-1.0
	if target.is_empty() or leader.has("underground"):scores.migration=-1.0
	var goal:="recover";var best:=-INF
	for k in scores:
		var score:float=float(scores[k])+(0.08 if k==prev.get("goal") and prev.get("leader")==leader.uid else 0.0)+float(experience.get(k,0.0))*0.25
		if score>best:best=score;goal=k
	var selected:Dictionary=target if goal=="migration" else patrol
	g.strategy={"leader":leader.uid,"minute":w.minute,"since":int(prev.get("since",w.minute)) if goal==prev.get("goal") and leader.uid==prev.get("leader") else w.minute,"goal":goal,"aim":aim,"aim_since":aim_since,"center":w.xy(center),"food":food,"supply":supply,"forecast":projected,"members":n,"young":young,"threat":threat,"support":trust/maxf(1.0,load-1.0),"scores":scores,"known":known,"target":str(selected.get("id",""))}
	if goal!=prev.get("goal") or leader.uid!=prev.get("leader"):
		w.event("tribe_strategy_changed",leader.uid,{"tribe":g.id,"goal":goal,"forecast":projected,"members":n,"threat":threat})
	return goal

static func feedback(a:Dictionary,kind:String,ok:bool)->void:
	if not kind in ["migration","patrol","nursery_watch","border_watch","gather"]:return
	var d:Dictionary=a.get("governance_memory",{})
	var old:float=float(d.get(kind,0.0))
	d[kind]=snappedf(clampf(lerpf(old,1.0 if ok else -1.0,0.25),-1,1),0.0001)
	a.governance_memory=d

static func known_loss(w,a:Dictionary,b:Dictionary)->bool:
	var d:Dictionary=a.get("strategic_self",{})
	if d.get("region")!=region(w) or d.get("cave","")!=venue(a) or not same_medium(a,b):return false
	var row:Dictionary=d.get("rivals",{}).get(b.uid,{})
	return not row.is_empty() and not row.won and w.minute-int(row.minute)<=1440

## One representative per tribe (or a solitary territorial resident).
## A bounded intimidation event, not per-member combat or native motor work.
static func contest_ready(w,a:Dictionary,budgets:Dictionary,remote:bool)->bool:
	if not eligible(a) or a.hp<=0 or a.energy<50 or a.hunger>=40 or a.thirst>=45 or a.sleep_pressure>=65 or Vitals.percent(a)<65 or a.get("attached","")!="" or a.has("region_journey") or a.has("cave_food") or a.has("material_carry") or a.has("bird_hunt") or not a.get("defense",{}).is_empty() or a.get("leisure_id","")!="" or a.get("play_partner","")!="" or not a.get("courtship",{}).is_empty() or w.duel_of(a.uid)!="" or int(a.get("spar_retry",0))>w.minute:return false
	if remote and int(budgets.get(a.uid,0))<5:return false
	if not remote and venue(a)=="" :return false
	if a.get("underground",{}).has("motion") or a.get("underground",{}).has("local_point"):return false
	return Climate.active(w,a)

static func strength(w,a:Dictionary)->float:
	var stats:Dictionary=w.individual.stats(a)
	var power:=0.0
	for slot in a.moves:
		var move:Dictionary=w.individual.catalog.get_record("moves",str(slot.id))
		var accuracy:float=float(move.get("accuracy",100))
		if accuracy<=0:accuracy=100.0
		power=maxf(power,float(move.get("base_damage",0))*accuracy/100.0)
	var offense:float=maxf(float(stats.ATTACK),float(stats.SPECIAL_ATTACK))
	return (float(a.hp)+offense+float(stats.DEFENSE)*0.5+float(stats.SPEED)*0.35+power*0.7)*float(a.energy)/100.0*(0.75+float(Traits.traits(a).courage)*0.5)

static func encounter(w,a:Dictionary,b:Dictionary)->bool:
	if not same_medium(a,b) or Profiles.prey_for(a,b) or Profiles.prey_for(b,a) or a.uid in b.parents or b.uid in a.parents:return false
	if int(a.relationships.get(b.uid,{}).get("trust",0))>=55 or int(b.relationships.get(a.uid,{}).get("trust",0))>=55:return false
	if a.species_id=="HUMAN" and b.species_id=="HUMAN":
		var ours:String=w.Tribes.group_of(w,a.uid);var theirs:String=w.Tribes.group_of(w,b.uid)
		if ours!="" and theirs!="" and w.Tribes.Diplomacy.truce(w,w.tribes[ours],w.tribes[theirs]):return false
	var p:=location(w,a);var q:=location(w,b)
	if w.distance(p,q)>5:return false
	var cave:=venue(a)
	if cave!="":
		if not w.caves.has(cave):return false
		var path:Array=w.Caves.path(w.caves[cave],p,q,maxf(w.Caves.required_width(a),w.Caves.required_width(b)))
		return not path.is_empty() and path.size()<=6
	if Profiles.aquatic_resident(a):
		var basin:String=w.Entities.Basins.id_at(w,p)
		return basin!="" and basin==w.Entities.Basins.id_at(w,q)
	return true

static func contests(w,budgets:Dictionary,remote:bool,withdraw:Callable=Callable())->void:
	if w.minute%INTERVAL!=0:return
	var membership:Dictionary={};var reps:Array=[];var bins:Dictionary={}
	for g in w.tribes.values():
		for uid in g.members:membership[uid]=g.id
		if g.leader=="" or not w.animals.has(g.leader) or not g.get("mission",{}).is_empty() or not g.get("challenge",{}).is_empty():continue
		var a:Dictionary=w.animals[g.leader]
		if not contest_ready(w,a,budgets,remote):continue
		var p:=location(w,a)
		if venue(a)=="" and (not g.has("territory") or w.distance(w.pos(g.territory),p)>10):continue
		var participants:Array=[a.uid]
		for uid in g.members:
			if uid==a.uid or not w.animals.has(uid):continue
			var b:Dictionary=w.animals[uid]
			if same_medium(a,b) and contest_ready(w,b,budgets,remote) and w.distance(p,location(w,b))<=5:
				participants.append(uid)
		reps.append({"uid":a.uid,"side":g.id,"members":participants,"point":p,"food":str(w.Tribes.POLICY[g.family].food)})
	for uid in (budgets.keys() if remote else w.animals.keys()):
		if membership.has(uid) or not w.animals.has(uid):continue
		var a:Dictionary=w.animals[uid]
		if Profiles.territoriality(a)<0.35 and not a.has("strategic_self"):continue
		if not contest_ready(w,a,budgets,remote):continue
		reps.append({"uid":uid,"side":uid,"members":[uid],"point":location(w,a),"food":str(Profiles.get_profile(a).get("diet",""))})
	for row in reps:
		var a:Dictionary=w.animals[row.uid];var p:Vector2i=row.point
		var key:Vector2i=Vector2i(floori(p.x/6.0),floori(p.y/6.0))
		var k:String=venue(a)+":"+str(key)
		if not bins.has(k):bins[k]=[]
		bins[k].append(row)
	var handled:Dictionary={}
	# Rotate representatives so a stable UID cannot monopolize encounters.
	var start:=posmod(int(w.minute/INTERVAL),maxi(1,reps.size()))
	for i in range(reps.size()):
		var row:Dictionary=reps[(i+start)%reps.size()]
		if handled.has(row.side):continue
		var a:Dictionary=w.animals[row.uid];var p:Vector2i=row.point
		var base:=Vector2i(floori(p.x/6.0),floori(p.y/6.0))
		var choices:Array=[]
		for y in range(-1,2):
			for x in range(-1,2):choices.append_array(bins.get(venue(a)+":"+str(base+Vector2i(x,y)),[]))
		for other in choices:
			if row.side==other.side or handled.has(other.side):continue
			var b:Dictionary=w.animals[other.uid]
			if row.food!=other.food and Profiles.territoriality(a)<0.65 and Profiles.territoriality(b)<0.65:continue
			if not encounter(w,a,b):continue
			if region_goal(w,a) in ["avoid","recover"] and region_goal(w,b) in ["avoid","recover"]:continue
			# Evaluate actual combat potential only for a selected encounter.
			var own:=strength(w,a);var opposing:=strength(w,b)
			for uid in row.members:
				if uid!=a.uid:own+=strength(w,w.animals[uid])*0.35
			for uid in other.members:
				if uid!=b.uid:opposing+=strength(w,w.animals[uid])*0.35
			var ratio:float=own/maxf(1.0,opposing)
			var winner:Dictionary={};var loser:Dictionary={}
			if ratio>=1.35 or known_loss(w,b,a) and ratio>=0.85:winner=a;loser=b
			elif ratio<=1.0/1.35 or known_loss(w,a,b) and ratio<=1.15:winner=b;loser=a
			# A win requires a committed withdrawal, not just a power estimate.
			if not winner.is_empty() and (not withdraw.is_valid() or not withdraw.call(loser,winner)):
				winner={};loser={}
			for member in [a,b]:
				Profiles.Size.pay_energy(member,float(member.energy)-0.5)
				member.spar_retry=w.minute+INTERVAL
				if remote:budgets[member.uid]=int(budgets[member.uid])-5
			handled[row.side]=true;handled[other.side]=true
			var center:Array=w.xy(location(w,winner)) if not winner.is_empty() else w.xy(p)
			if not winner.is_empty():
				record(w,winner,loser,{"kind":"territory","center":center})
			w.event("remote_territory_encounter" if remote else "cave_territory_encounter",a.uid,{"other":b.uid,"sides":[row.side,other.side],"participants":[row.members.size(),other.members.size()],"power":[own,opposing],"winner":winner.get("uid",""),"center":center,"cave":venue(a),"model":"deterrence","minutes":5 if remote else 0})
			break

static func native_cave_withdraw(w,a:Dictionary,b:Dictionary)->bool:
	var here:=location(w,a);var foe:=location(w,b);var c:Dictionary=w.caves[venue(a)]
	for d in w.Caves.DIRS:
		var p:Vector2i=here+d
		if w.distance(p,foe)<=w.distance(here,foe):continue
		if w.Caves.actor_path(w,c,a,here,p).size()!=2:continue
		a.underground.strategy_retreat={"other":b.uid,"from":w.xy(here),"to":w.xy(p),"center":w.xy(foe),"minute":w.minute}
		w.Caves.request_move(w,a,p)
		if a.underground.has("motion") or location(w,a)==p:return false
		a.underground.erase("strategy_retreat")
	return false

static func finish_cave_withdraw(w,a:Dictionary,to:Vector2i)->void:
	var d:Dictionary=a.get("underground",{}).get("strategy_retreat",{})
	if d.is_empty():return
	a.underground.erase("strategy_retreat")
	if w.pos(d.to)!=to or not w.animals.has(d.other) or w.minute-int(d.minute)>60:return
	var b:Dictionary=w.animals[d.other]
	if b.hp<=0 or not same_medium(a,b) or w.distance(to,location(w,b))<=w.distance(w.pos(d.from),location(w,b)):return
	record(w,b,a,{"kind":"territory","center":d.center})
	w.event("cave_strategy_withdrawal",a.uid,{"other":b.uid,"from":d.from,"to":d.to,"cave":venue(a)})

static func integer(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v)) and floor(float(v))==float(v)

static func number(v:Variant,lo:float,hi:float)->bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v)>=lo and float(v)<=hi

static func valid_cell(p:Variant,bounds:Vector2i)->bool:
	return p is Array and p.size()==2 and integer(p[0]) and integer(p[1]) and p[0]>=0 and p[1]>=0 and p[0]<bounds.x and p[1]<bounds.y

static func memory_cell(p:Variant,bounds:Vector2i,cave:String)->bool:
	if cave=="":return valid_cell(p,bounds)
	# Cave geology uses stable signed coordinates and may expand after recall.
	return p is Array and p.size()==2 and integer(p[0]) and integer(p[1]) and absf(float(p[0]))<2147483647 and absf(float(p[1]))<2147483647

static func valid_actor(a:Dictionary,now:int)->bool:
	var memory:Variant=a.get("governance_memory",{})
	if not memory is Dictionary or memory.size()>5:return false
	for k in memory:
		if k not in ["migration","patrol","nursery_watch","border_watch","gather"] or not number(memory[k],-1,1):return false
	if not a.has("strategic_self"):return true
	var d:Variant=a.strategic_self
	if not d is Dictionary or not d.get("region") is String or not Atlas.valid_id(d.region) or not number(d.get("confidence"),0.05,0.95):return false
	var bounds:=Atlas.dimensions(d.region)
	if not d.get("cave","") is String:return false
	var cave:String=d.get("cave","")
	if cave!="" and not cave.begins_with("cave:") and not cave.begins_with("burrow:"):return false
	if not memory_cell(d.get("center"),bounds,cave) or not integer(d.get("since")) or not integer(d.get("last")) or d.since<0 or d.last<d.since or d.last>now:return false
	if not d.get("rivals") is Dictionary or d.rivals.size()>MAX_RIVALS:return false
	for uid in d.rivals:
		var row:Variant=d.rivals[uid]
		if not uid is String or uid==a.uid or not row is Dictionary or not row.get("side") is String or not row.get("won") is bool or not integer(row.get("minute")) or row.minute<d.since or row.minute>d.last or not memory_cell(row.get("cell"),bounds,cave):return false
	d.since=int(d.since);d.last=int(d.last);d.center=[int(d.center[0]),int(d.center[1])]
	for row in d.rivals.values():
		row.minute=int(row.minute);row.cell=[int(row.cell[0]),int(row.cell[1])]
	return true

static func valid_group(g:Dictionary,now:int,bounds:Vector2i)->bool:
	if not g.has("strategy"):return true
	var d:Variant=g.strategy
	if not d is Dictionary or d.get("leader")!=g.leader or g.leader=="" or not valid_cell(d.get("center"),bounds):return false
	for k in ["minute","since","members","young"]:
		if not integer(d.get(k)) or d[k]<0:return false
	if d.minute>now or d.since>d.minute or d.young>d.members or d.members>20:return false
	if not d.get("food") is String:return false
	if d.get("aim") not in ["survive","secure","grow","expand","maintain"] or not integer(d.get("aim_since")) or d.aim_since<0 or d.aim_since>d.minute:return false
	if not d.get("known") is Dictionary or d.known.size()>24 or not d.get("target") is String or (d.target!="" and not d.known.has(d.target)):return false
	for id in d.known:
		var row:Variant=d.known[id]
		if not id is String or not row is Dictionary or row.get("id")!=id or not valid_cell(row.get("cell"),bounds) or not integer(row.get("minute")) or row.minute<0 or row.minute>d.minute or not number(row.get("stock"),0,1000000000) or not number(row.get("capacity"),0,1000000000):return false
	for k in ["supply","forecast","threat","support"]:
		if not number(d.get(k),0,1):return false
	var goals:Array=["recover","nursery_watch","migration","patrol","border_watch","gather"]
	if d.get("goal") not in goals or not d.get("scores") is Dictionary or d.scores.size()!=goals.size():return false
	for k in goals:
		if not number(d.scores.get(k),-2,4):return false
	return true

static func normalize_group(g:Dictionary)->void:
	if not g.has("strategy"):return
	var d:Dictionary=g.strategy
	for k in ["minute","since","members","young","aim_since"]:d[k]=int(d[k])
	d.center=[int(d.center[0]),int(d.center[1])]
	for row in d.known.values():
		row.minute=int(row.minute);row.cell=[int(row.cell[0]),int(row.cell[1])]
