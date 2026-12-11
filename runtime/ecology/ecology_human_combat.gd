extends RefCounted
const H=preload("res://runtime/ecology/ecology_human_skill.gd")
const S=H.Stamina
const Equipment=preload("res://runtime/ecology/ecology_player_equipment.gd")
var target:=""
var mode:=""
var world_id:=0
var origin:=Vector2i.ZERO
var cast:Dictionary={}
var enemy:Dictionary={}
var path:Array=[]
var done:=false
var wait:=0
var fraction:=0.0
var received:=0.0
var anger:=0.0
var last_damage:=0
var last_contact:=0
var last_spent:=0
var reaction_left:=0
var enemy_recovery:=0
var idle_ticks:=0
var chase_delay:=0
var queued:=""
var release_serial:=0
var world_ref:WeakRef
var native_ref:WeakRef
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
func active()->bool:
	if native_ref!=null and native_ref.get_ref()!=null:return native_ref.get_ref().fighting()
	return world_id!=0
func free_visual(c:Dictionary)->void:
	if is_instance_valid(c.get("visual")):c.visual.queue_free()
func clear()->void:
	if world_ref!=null:
		var w=world_ref.get_ref()
		if w!=null:
			if w.get_meta("human_hostile_uid","")==target:w.remove_meta("human_hostile_uid")
			for key in ["human_paid_cast","human_combat_motor"]:
				if w.has_meta(key):w.remove_meta(key)
	world_ref=null
	free_visual(cast);free_visual(enemy)
	world_id=0;target="";cast={};enemy={};path=[];done=false;wait=0;fraction=0.0;received=0.0;anger=0.0;last_damage=0;last_contact=0;last_spent=0;reaction_left=0;enemy_recovery=0;idle_ticks=0;chase_delay=0;queued=""
func actor(g)->Dictionary:return g.player_native_actor()
func selected(g,kind:String)->Dictionary:
	var P=g.ecology.Realtime.Program
	if kind in ["punch","kick","weapon"]:return H.basic(P,"foot" if kind=="kick" else "hand")
	if g.native_avatar.active():return g.player_native_actor().get("skill_research",{}).get("recipe",H.basic(P))
	return g.player_skills.get("skill_research",{}).get("recipe",H.basic(P))
func range_for(g,kind:String)->int:
	return 1 if kind=="chain" or selected(g,kind).carrier not in ["ball","line"] else 3
func valid_target(g,b:Dictionary)->bool:
	if g.native_avatar.active():return g.native_avatar.target_valid(g,b)
	var w=g.ecology
	return not b.is_empty() and b.alive and b.hp>0 and not b.is_egg and b.get("custody","")=="wild" and w.visible_body(b) and not b.has("underground") and w.duel_of(b.uid)=="" and w.Motor.point3(w,b).z<=16
func start(g,uid:String,kind:String)->bool:
	if g.native_avatar.active():return g.native_avatar.attack(g,uid,kind)
	if (active() and uid!=target) or g.ecology.biology_pending() or g.player_survival.hp<=0 or not g.is_ecology_map(g.map_id):return false
	var w=g.ecology;var P=w.Realtime.Program
	if kind=="weapon" and Equipment.weapon(w,g.player_equipment).is_empty():return false
	if kind=="chain":
		if not P.plan_allowed(w,actor(g),g.player_skills.get("skill_chain",{})):return false
	else:
		var p:=selected(g,kind)
		if not H.ready(P,actor(g),p) or (uid=="")!=(p.carrier=="self_heal"):return false
	if uid!="":
		w.wake_cohort_actor(uid)
		var b:Dictionary=w.animals.get(uid,{})
		if not valid_target(g,b) or not g.player_contact_at(g.cell,b,range_for(g,kind)):return false
	if active() and (not done or not cast.is_empty()):
		queued=kind;g.player_feedback("下一招已准备");return true
	g.cancel_craft("战斗中断制作，未扣除材料")
	var fresh:=not active()
	target=uid;mode=kind;world_id=w.get_instance_id();origin=g.cell;g.player_survival.activity="awake"
	done=false;path=[];wait=0;queued=""
	world_ref=weakref(w)
	if fresh and uid!="":
		w.set_meta("human_hostile_uid",uid)
		var foe:Dictionary=w.animals[uid]
		w.Social.cancel(w,foe);w.Leisure.remove(w,foe,"danger");w.Courtship.cancel(w,foe)
		if foe.get("defense",{}).get("kind","")=="player":w.Defense.clear(w,foe,"combat_engaged")
		foe.activity="observe"
		reaction_left=reaction_ticks(w,foe)
		w.event("player_hostility_started",uid,{"reaction_ticks":reaction_left,"cell":w.xy(g.cell)})
	return true
func context(g,b:Dictionary)->Dictionary:
	var w=g.ecology;var s:Dictionary=g.player_survival
	return {"self_hp":s.hp,"self_energy":s.energy,"self_hunger":s.hunger,"self_thirst":s.thirst,"self_sleep":s.sleep_pressure,"self_stress":anger,"target_hp":s.hp if b.is_empty() else w.Vitals.percent(b),"target_energy":s.energy if b.is_empty() else b.energy,"target_distance":0.0 if b.is_empty() else Vector2(g.cell*32).distance_to(w.Motor.point(b)),"visible":int(b.is_empty() or g.player_contact_at(g.cell,b,5)),"height":0,"target_height":0.0 if b.is_empty() else w.Motor.point3(w,b).z,"self_bound":0,"target_bound":0,"received_hit":int(received>0),"received_damage":received,"self_anger":anger,"last_damage":last_damage,"last_contact":last_contact,"last_spent":last_spent}
func choose(g,b:Dictionary)->Dictionary:
	var w=g.ecology;var P=w.Realtime.Program;var a:=actor(g);var ctx:=context(g,b)
	var eligible:=func(p):return H.ready(P,a,p) and (not p.has("condition") or H.guard(P,p.condition,ctx)) and (p.carrier!="self_heal" or (g.player_survival.hp<80 and a.hunger<60 and a.thirst<60)) and S.available(a,p.base,P.Energy.discount(w,a,p),p)
	if mode!="chain":
		var p:=selected(g,mode)
		return {"recipe":p,"path":[]} if eligible.call(p) else {}
	var plan:Dictionary=g.player_skills.skill_chain
	var next:Array=[] if path.is_empty() else P.chain_next(plan,path)
	if not path.is_empty() and next.is_empty():done=true;return {}
	return P.Framework.choose_cached(w,"human:player",P.chain_at(plan,next),next,func(q):return H.guard(P,q,ctx),func(p):return P.chain_allowed(w,a,p) and eligible.call(p))
func paid(w,a:Dictionary,p:Dictionary,from:Vector2,to:Vector2,control:int)->Dictionary:
	var pay:=S.spend(a,p.base,control,p)
	if pay.is_empty():return {}
	pay.program=p.duplicate(true)
	return {"payment":pay,"program":p.duplicate(true),"actor":a,"origin":from,"heading":from.direction_to(to) if from.distance_to(to)>0.001 else Vector2.RIGHT,"age":0,"trace":{"targets":[],"bounces":[]},"prev":from}
func launch(g,b:Dictionary,c:Dictionary)->void:
	var w=g.ecology;var P=w.Realtime.Program;var a:=actor(g);var p:Dictionary=c.recipe;var src:Vector2=g.human_combat_point()
	var weapon:Dictionary=Equipment.weapon(w,g.player_equipment) if mode=="weapon" else {}
	if mode=="weapon" and weapon.is_empty():done=true;return
	if not weapon.is_empty():a.human_weapon_reach=weapon.reach
	cast=paid(w,a,p,src,src if b.is_empty() else w.Motor.point(b),P.Energy.discount(w,a,p))
	if cast.is_empty():return
	if not weapon.is_empty():
		cast.weapon=weapon
		Equipment.damage(w,g.player_equipment,weapon.id,1)
		g.player_tool_visual(weapon.id,cast.heading)
	cast.path=c.path.duplicate();g.player_survival.energy=a.energy;g.player_survival.hunger=a.hunger;g.player_skills.skill_clock=a.skill_clock;received=0.0
	w.set_meta("human_paid_cast",cast)
	w.event("player_skill_released","",{"target":target,"payment":cast.payment,"path":c.path});g.live_save_dirty=true
	if not b.is_empty():g.player_combat_gesture(b.uid,p,cast.heading)
# Real perception delay and recovery are distinct from the limb's own windup.
func reaction_ticks(w,b:Dictionary)->int:
	var speed:float=w.Realtime.effective_stat(w,b,"SPEED")
	var fatigue:float=clampf(float(b.sleep_pressure)/100.0,0.0,1.0)
	return clampi(roundi(12.0-0.06*speed+fatigue*6.0),3,18)
func counter(g,b:Dictionary)->void:
	if b.is_empty() or not valid_target(g,b):return
	var w=g.ecology;var P=w.Realtime.Program
	if b.has("rt_walk") or b.has("rt_space") or not g.player_contact_at(g.cell,b,4):return
	var options:Array=P.Capability.candidates(b,w)
	for slot in b.moves:
		var p:Dictionary=P.native_recipe(w,slot.id)
		if not p.is_empty():options.append(p)
	var from:Vector2=w.Motor.point(b);var dest:Vector2=g.human_combat_point()
	var dist:float=from.distance_to(dest)
	var ranked:Array=[]
	var seen:Dictionary={}
	for p in options:
		if p.carrier not in ["part_contact","body_contact","ball","line"] or P.attack_power(w,p)<=0 or not P.knows(w,b,p) or not S.available(b,p.base,0,p):continue
		var key:String=P.recipe_key(p)
		if seen.has(key):continue
		seen[key]=true
		if dist>112.0 or not reaches_player(w,b,p,from,dest):continue
		var score:float=P.attack_power(w,p)*P.weighted_multiplier(w,b,actor(g),p)/maxf(1.0,float(S.price(p.base,0,p)))
		if p.carrier in ["ball","line"] and dist<24.0:score*=0.80
		if score>0:ranked.append({"p":p,"score":score})
	ranked.sort_custom(func(x,y):return x.score>y.score)
	if ranked.is_empty():return
	var p:Dictionary=ranked[0].p
	enemy=paid(w,b,p,from,dest,0)
	if not enemy.is_empty():
		enemy.windup=clampi(roundi(15.0-w.Realtime.effective_stat(w,b,"SPEED")*0.08),6,15)
		release_serial+=1;enemy.visual_id=release_serial
		w.event("player_opponent_released",b.uid,{"payment":enemy.payment,"windup_ticks":enemy.windup})
func reaches_player(w,b:Dictionary,p:Dictionary,from:Vector2,dest:Vector2)->bool:
	var P=w.Realtime.Program;var C=w.Realtime.Carrier
	var heading:=from.direction_to(dest)
	if heading.is_zero_approx():return false
	if p.carrier=="part_contact":
		var prev:Vector2=P.BodySkill.program_state(b,p,from,heading,0).point
		for age in range(1,P.Formation.life(p)+1):
			var state:Dictionary=P.BodySkill.program_state(b,p,from,heading,age)
			var at:Vector2=state.point
			if state.get("contact_enabled",true) and C.swept_box(prev,at,dest,Vector2(12,10)+Vector2.ONE*float(C.spec(P.Formation.shape(p)).width))>=0:return true
			prev=at
		return false
	var max_range:float=28.0 if p.carrier=="body_contact" else 108.0
	return C.swept_box(from,from+heading*max_range,dest,Vector2(12,10)+Vector2.ONE*float(C.spec("line" if p.carrier=="body_contact" else p.carrier).width))>=0
func sweep(g,c:Dictionary,b:Dictionary,human:bool)->Dictionary:
	var w=g.ecology;var P=w.Realtime.Program;var C=w.Realtime.Carrier
	c.age+=1
	var windup:int=c.get("windup",12)
	if c.age<=windup:return {}
	var age:int=c.age-windup;var p:Dictionary=c.program;var src:Vector2=c.origin;var heading:Vector2=c.heading
	var dest:Vector2=w.Motor.point(b) if human else g.human_combat_point()
	c.trace.targets.append(w.Motor.pack(dest));var shape:String=p.carrier;var limit:=60;var state:Dictionary
	if p.carrier=="part_contact":
		state=P.BodySkill.program_state(c.actor,p,src,heading,age,c.trace);shape=P.Formation.shape(p);limit=P.Formation.life(p)
		if age==1:c.prev=P.BodySkill.program_state(c.actor,p,src,heading,0,c.trace).point
	elif p.carrier=="body_contact":
		state={"point":src+heading*minf(28.0,float(age)*2.4),"contact_enabled":true};shape="line";limit=12
	else:
		state=P.VM.sample(p.get("vm",[]),shape,src,heading,age,c.trace);shape=state.shape
	var prev:Vector2=c.prev;var at:Vector2=state.point;c.prev=at
	if p.carrier in ["ball","line"]:g.human_cast_visual(c,at)
	var f:float=-1.0
	if state.get("contact_enabled",true):
		f=C.live_fraction(w,b,prev,at,dest,shape) if human else C.swept_box(prev,at,dest,Vector2(12,10)+Vector2.ONE*float(C.spec(shape).width))
	var end:=prev.lerp(at,f) if f>=0 else at
	if C.first_blocker(w,c.actor,b,prev,end,shape)>=0 or not w.Habitat.sight_clear(w,Vector3(src.x,src.y,8),Vector3(end.x,end.y,8)):return {"reason":"blocked","at":end}
	if human and w.Realtime.SpaceSkill.phased(w,b):f=-1.0
	if f>=0:
		c.contact_point=end
		return {"reason":"contact","at":end,"fraction":f}
	return {"reason":"missed","at":at} if age>=limit else {}
func damage(g,b:Dictionary,p:Dictionary,human:bool)->int:
	var w=g.ecology;var P=w.Realtime.Program
	var a:Dictionary=actor(g)
	var power:=-1.0
	if human and not cast.get("weapon",{}).is_empty():
		var move:Dictionary=P.Capability.damage_record(p) if P.Capability.internal(p.base) else w.individual.catalog.get_record("moves",p.base)
		power=float(move.base_damage)*float(cast.weapon.attack)
	return w.Realtime.damage(w,a if human else b,b if human else a,p,power)
func settle(g,b:Dictionary,reason:String,at:Vector2)->void:
	var w=g.ecology;var P=w.Realtime.Program;var p:Dictionary=cast.program;var hit:=false;var amount:=0
	if reason=="contact" and p.carrier=="self_heal":
		var old:float=g.player_survival.hp;g.player_survival.hp=minf(100.0,old+P.Recovery.fraction(p)*100.0)
		g.player_survival.hunger=minf(100.0,float(g.player_survival.hunger)+6);g.player_survival.thirst=minf(100.0,float(g.player_survival.thirst)+4);hit=g.player_survival.hp>old
	elif reason=="contact" and valid_target(g,b):
		var n:=damage(g,b,p,true)
		amount=w.player_combat_hit(b,cast,n,at)
		hit=amount>0
	H.record(P,g.player_skills,p,hit);path=cast.path.duplicate();last_damage=amount;last_contact=int(reason=="contact");last_spent=cast.payment.stamina_cost
	w.event("player_skill_result","",{"target":target,"program":p,"payment":cast.payment,"reason":reason,"damage":amount,"success":hit,"path":path,"weapon":cast.get("weapon",{}).get("id","")})
	if w.has_meta("human_paid_cast"):w.remove_meta("human_paid_cast")
	free_visual(cast);cast={};wait=0;g.live_save_dirty=true;g.live_view_dirty=true
	if mode!="chain":done=true
	var label:="命中目标：%d点伤害"%amount if hit else ("攻击被打断" if reason=="interrupted" else ("目标免疫" if reason=="contact" else "未命中或被障碍阻挡"))
	if p.carrier=="self_heal" and hit:label="治疗成功"
	if hit or reason=="interrupted" or mode!="chain":g.player_feedback(label)
func finish(g,why:String)->void:
	clear();g.player_feedback(why);g.live_save_dirty=true
func interruptible(c:Dictionary,amount:float,max_hp:float)->bool:
	if c.is_empty() or amount<=0:return false
	var windup:int=c.get("windup",12)
	if c.program.carrier in ["ball","line"] and c.age>windup:return false
	# A glancing hit is not a guaranteed stagger. Both owners use the
	# same normalized impact threshold, plus existing paid brace.
	var threshold:=maxf(1.0,max_hp*0.10)+float(c.program.get("brace",0))*0.35
	return amount>=threshold
func enemy_hit(g,b:Dictionary,r:Dictionary,raw:int,allow_interrupt:bool)->void:
	var w=g.ecology;var old:float=g.player_survival.hp
	# Equipment's minimum damage must never turn immunity into a hit.
	var native_hp:int=w.individual.stats(actor(g)).HP
	var n:float=Equipment.defend(w,g.player_equipment,float(raw)*100.0/maxi(1,native_hp)) if raw>0 else 0.0
	g.player_survival.hp=maxf(0.0,old-n)
	var amount:float=old-g.player_survival.hp
	received=minf(100.0,received+amount);anger=minf(100.0,anger+n*1.5)
	var stopped:bool=allow_interrupt and (g.player_survival.hp<=0 or interruptible(cast,amount,100.0))
	w.event("player_opponent_hit",b.uid,{"amount":amount,"raw_damage":raw,"braced":not stopped and not cast.is_empty() and int(cast.program.get("brace",0))>0,"interrupted":stopped and not cast.is_empty(),"payment":enemy.payment})
	g.human_skill_fx(r.at,enemy.program)
	if amount>0:g.player_combat_damage(amount,enemy.program)
	g.live_save_dirty=true
	g.player_feedback("遭到反击：损失%.1f生命"%amount)
	if stopped and not cast.is_empty():settle(g,b,"interrupted",Vector2(g.cell*32))
func end_enemy()->void:
	# Preserve the paid move's real-time recovery even when the world
	# biology clock is accelerated. No bonus attacks from 10x timers.
	enemy_recovery=maxi(12,int(enemy.get("payment",{}).get("cooldown_ticks",0))-int(enemy.get("age",0)))
	free_visual(enemy);enemy={}
func evade_cast(g,b:Dictionary)->bool:
	if cast.is_empty() or cast.get("evade_checked",false) or cast.program.carrier not in ["ball","line"] or cast.age+1<reaction_ticks(g.ecology,b) or cast.age>int(cast.get("windup",12)):return false
	cast.evade_checked=true
	var w=g.ecology
	if Traits.traits(b).courage>=0.45 or not S.available(b,"EVADE") or b.has("rt_walk") or b.has("rt_space"):return false
	var from:Vector2=cast.origin;var end:Vector2=from+cast.heading*108.0
	var here:Vector2=w.Motor.point(b)
	var C=w.Realtime.Carrier
	if C.fraction(b,from,end,here,cast.program.carrier)<0:return false
	var cell:Vector2i=w.pos(b.cell)
	var candidates:Array=[]
	for d in w.DIRS:
		var q:Vector2i=cell+d;var pt:=Vector2(q)*32.0
		if not w.inside(q) or not w.walkable(q) or C.fraction(b,from,end,pt,cast.program.carrier)>=0:continue
		candidates.append({"p":q,"side":absf(cast.heading.cross(pt-here))})
	candidates.sort_custom(func(x,y):return x.side>y.side)
	for row in candidates:
		if w.Motor.queue_ground(w,b,row.p,"chase"):
			var payment:=S.spend(b,"EVADE")
			if payment.is_empty():w.Motor.cancel_walk(b);return false
			w.event("player_opponent_evade",b.uid,{"payment":payment,"from":w.xy(cell),"to":w.xy(row.p)})
			enemy_recovery=15
			return true
	return false
func pursue(g,b:Dictionary)->bool:
	var w=g.ecology
	if not w.Profiles.mobile(b) or b.has("rt_walk") or b.has("rt_space"):return false
	var here:Vector2i=w.pos(b.cell);var choices:Array[Vector2i]=[]
	for d in w.DIRS:
		var q:Vector2i=g.cell+d
		if w.inside(q) and w.walkable(q) and w.region_id(q)==w.region_id(here):choices.append(q)
	choices.sort_custom(func(a,c):return w.distance(here,a)<w.distance(here,c))
	var blocked:Dictionary=w.ground_blockers(b.uid)
	for q in choices:
		if here==q:continue
		var route:Array[Vector2i]=w.route(here,q,false,blocked)
		if not route.is_empty() and w.Motor.queue_ground(w,b,route[0],"chase"):
			w.event("player_opponent_pursued",b.uid,{"toward":w.xy(g.cell),"step":w.xy(route[0])})
			return true
	return false
func retreat(g,b:Dictionary)->void:
	var w=g.ecology
	w.event("player_opponent_retreat",b.uid,{"hp":w.Vitals.percent(b),"energy":b.energy})
	w.remove_meta("human_hostile_uid");w.Defense.alert(w,b,"player",g.cell,"player")
	finish(g,"对方选择撤退")
func step(g,delta:float)->void:
	if g.native_avatar.active():return
	if not active():return
	var w=g.ecology
	if w.get_instance_id()!=world_id or g.player_survival.hp<=0 or not g.is_ecology_map(g.map_id):finish(g,"战斗结束");return
	if w.biology_pending():return
	var b:Dictionary=w.animals.get(target,{})
	if target!="" and not valid_target(g,b):finish(g,"目标离开或倒下");return
	# Moving cancels only the player's committed local stroke, not the
	# opponent's already paid projectile or the opponent's hostility.
	if g.cell!=origin:
		if not cast.is_empty() and (cast.program.carrier not in ["ball","line"] or cast.age<=int(cast.get("windup",12))):settle(g,b,"interrupted",Vector2(origin*32))
		queued=""
		done=true;origin=g.cell
	fraction+=minf(delta,0.12)*60.0
	while fraction>=1.0 and active():
		fraction-=1.0
		reaction_left=maxi(0,reaction_left-1);enemy_recovery=maxi(0,enemy_recovery-1);chase_delay=maxi(0,chase_delay-1)
		if cast.is_empty() and not done and not g.busy:
			var c:=choose(g,b)
			if not c.is_empty():launch(g,b,c)
			else:
				wait+=1
				if wait>=180:done=true
		if done and cast.is_empty() and queued!="" and not g.busy:
			var next:=queued;queued=""
			start(g,target,next)
		if target!="" and enemy.is_empty() and reaction_left==0 and enemy_recovery==0:
			# Injured or exhausted wild creatures can choose genuine escape.
			var courage:float=Traits.traits(b).courage
			if done and cast.is_empty() and (w.Vitals.percent(b)<15.0+20.0*(1.0-courage) or b.energy<8.0):
				retreat(g,b);return
			if not evade_cast(g,b):counter(g,b)
			if not enemy.is_empty():idle_ticks=0
			elif chase_delay==0 and g.player_contact_at(g.cell,b,8) and w.distance(w.pos(b.cell),g.cell)>1:
				chase_delay=15
				if pursue(g,b):idle_ticks=0
		if not enemy.is_empty() and enemy.program.carrier in ["part_contact","body_contact"] and w.Motor.point(b).distance_to(enemy.origin)>4.0:
			w.event("player_opponent_interrupted",b.uid,{"payment":enemy.payment,"reason":"movement"});end_enemy()
		var er:Dictionary=sweep(g,enemy,b,false) if not enemy.is_empty() else {}
		var pr:Dictionary={}
		if not cast.is_empty():
			if cast.program.carrier=="self_heal":
				cast.age+=1
				if cast.age>=12:pr={"reason":"contact","at":Vector2(g.cell*32),"fraction":1.0}
			else:pr=sweep(g,cast,b,true)
		var e_contact:bool=er.get("reason","")=="contact"
		var p_contact:bool=pr.get("reason","")=="contact"
		var simultaneous:bool=e_contact and p_contact and absf(float(er.get("fraction",0))-float(pr.get("fraction",0)))<=0.0001
		var player_first:bool=p_contact and (not e_contact or float(pr.get("fraction",0))<float(er.get("fraction",0)))
		# Calculate the already committed counter before any simultaneous
		# injury changes the attacker's stats or makes it faint.
		var raw:int=damage(g,b,enemy.program,false) if e_contact else 0
		if simultaneous or player_first:
			settle(g,b,pr.reason,pr.at)
			pr={}
			if not simultaneous and not enemy.is_empty() and (b.hp<=0 or interruptible(enemy,float(last_damage),float(w.Vitals.maximum(b)))):
				w.event("player_opponent_interrupted",b.uid,{"payment":enemy.payment,"reason":"stagger"})
				end_enemy();er={};e_contact=false
		if not er.is_empty() and not enemy.is_empty():
			if e_contact:enemy_hit(g,b,er,raw,not simultaneous)
			end_enemy();idle_ticks=0
		if not pr.is_empty() and not cast.is_empty():settle(g,b,pr.reason,pr.at)
		if target=="" and done and cast.is_empty():finish(g,"技能结束");return
		if target!="" and (b.hp<=0 or g.player_survival.hp<=0):finish(g,"战斗结束");return
		if target!="" and done and cast.is_empty() and enemy.is_empty():
			# Bounded loss of contact, not automatic peace after one hit.
			idle_ticks+=1
			if b.has("rt_walk") and g.player_contact_at(g.cell,b,8):idle_ticks=0
			if idle_ticks>=240:
				w.event("player_hostility_ended",b.uid,{"reason":"lost_contact_or_no_usable_action"})
				finish(g,"对方脱离战斗");return
	if target!="" and active():
		var motor:Dictionary={"uid":target,"phase":"ready","age":0,"heading":w.Motor.pack(w.Motor.point(b).direction_to(g.human_combat_point())),"player_external":true}
		if not enemy.is_empty():
			var windup:int=enemy.get("windup",12)
			motor.phase="windup" if enemy.age<=windup else "dash"
			motor.age=enemy.age if motor.phase=="windup" else enemy.age-windup
			motor.heading=w.Motor.pack(enemy.heading)
			motor.attack={"program":enemy.program,"body_trace":enemy.trace,"id":enemy.visual_id}
		w.set_meta("human_combat_motor",motor)
