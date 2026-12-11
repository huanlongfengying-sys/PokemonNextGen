extends RefCounted
const NutritionSize=preload("res://runtime/ecology/ecology_size.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Needs=preload("res://runtime/ecology/ecology_needs.gd")
const Relations=preload("res://runtime/ecology/ecology_relationships.gd")
## Shared leisure controller. Pairing and contact are physical, not random stat boosts.
static func defaults(a:Dictionary) -> void:
	if not a.has("entertainment"): a.entertainment=75.0
	if not a.has("social"): a.social=75.0
	if not a.has("play_partner"): a.play_partner=""
	if not a.has("play_minutes"): a.play_minutes=0
	Relations.defaults(a)

static func mobile(a:Dictionary) -> bool:
	return Needs.mobile(a)

static func available(a:Dictionary,ongoing:bool=false) -> bool:
	if not a.get("defense",{}).is_empty(): return false
	return mobile(a) and (ongoing or a.activity=="rest") and a.hunger<39 and a.thirst<50 and a.energy>50 and Vitals.percent(a)>=70 and a.sleep_pressure<75 and a.stress<85 and a.get("leisure_id","")==""

static func cancel(w,a:Dictionary) -> void:
	var partner:String=a.play_partner
	if partner!="": w.Motor.cancel_navigation(a)
	a.play_partner=""; a.play_minutes=0
	if w.animals.has(partner):
		var b:Dictionary=w.animals[partner]
		if b.play_partner==a.uid: w.Motor.cancel_navigation(b); b.play_partner=""; b.play_minutes=0

static func decay(a:Dictionary,factor:float=1.0) -> void:
	if not Needs.Profiles.biological_mobile(a): return
	a.entertainment=maxf(0,float(a.entertainment)-0.32*factor)
	a.social=maxf(0,float(a.social)-(0.22+(Needs.sociability(a)-0.5)*0.12)*factor*(0.20 if Needs.Profiles.solitary(a) else 1.0))

static func face(w,a:Dictionary,b:Dictionary) -> void:
	var d:Vector2i=w.pos(b.cell)-w.pos(a.cell)
	if absi(d.x)>absi(d.y): a.direction=6 if d.x>0 else 4
	elif d.y!=0: a.direction=2 if d.y>0 else 8

static func play(w,a:Dictionary,b:Dictionary) -> void:
	# Neither actor may be fed, asleep or travelling for other needs this tick.
	if not available(a,w.continuous_space_enabled) or not available(b,w.continuous_space_enabled) or a.species_id!=b.species_id:
		cancel(w,a); return
	if a.has("rt_walk") or a.has("rt_space") or a.has("rt_air") or b.has("rt_walk") or b.has("rt_space") or b.has("rt_air"): return
	var pa:Vector2i=w.pos(a.cell); var pb:Vector2i=w.pos(b.cell)
	if w.distance(pa,pb)!=1:
		var best:=Vector2i(-1,-1); var best_cost:=99999
		for d in w.DIRS:
			var p:Vector2i=pb+d
			if not w.walkable(p,false): continue
			var cost:int=w.distance(pa,p)
			if cost<best_cost: best_cost=cost; best=p
		if best.x<0: cancel(w,a); return
		var old:Vector2i=pa
		w.approach(a,{"id":b.uid,"goal":best},"seek_play")
		if w.pos(a.cell)==old and old!=best and not a.has("rt_walk") and not a.has("rt_space"): cancel(w,a)
		return
	if w.spatial_motion_enabled:
		if not w.SpatialMotion.arrive(w,a,pa) or not w.SpatialMotion.arrive(w,b,pb): return
	w.detach(a); w.detach(b)
	face(w,a,b); face(w,b,a)
	for participant in [a,b]:
		participant.activity="play_flight" if Needs.Profiles.flies(participant) else "play_crawl"
		participant.play_minutes=int(participant.play_minutes)+5
		participant.entertainment=minf(100,float(participant.entertainment)+7)
		participant.social=minf(100,float(participant.social)+6)
		NutritionSize.pay_energy(participant,maxf(0,float(participant.energy)-1.5))
		participant.hunger=minf(100,float(participant.hunger)+0.45)
	w.totals.play_minutes=int(w.totals.play_minutes)+5
	Relations.contact(a,b.uid,5,w.minute)
	Relations.contact(b,a.uid,5,w.minute)
	if a.play_minutes>=20:
		Relations.contact(a,b.uid,0,w.minute,true)
		Relations.contact(b,a.uid,0,w.minute,true)
		w.totals.play_sessions=int(w.totals.play_sessions)+1
		w.event("play_completed",a.uid,{"partner":b.uid,"minutes":a.play_minutes,"species":a.species_id})
		cancel(w,a)

static func tick(w,allow_new:bool=true) -> void:
	var ids:Array=w.animals.keys(); ids.sort()
	var occupied:Dictionary={}
	for id in ids:
		var a:Dictionary=w.animals[id]
		if a.play_partner=="" or occupied.has(id): continue
		var partner:String=a.play_partner
		if not w.animals.has(partner): cancel(w,a); continue
		var b:Dictionary=w.animals[partner]
		if b.play_partner!=id: cancel(w,a); continue
		occupied[id]=true; occupied[partner]=true; play(w,a,b)
	if not allow_new: return
	for id in ids:
		var a:Dictionary=w.animals[id]
		if occupied.has(id) or a.play_partner!="" or not available(a) or minf(a.entertainment,a.social)>65: continue
		var best:Dictionary={}; var score:=99999.0
		for other_id in ids:
			if other_id==id or occupied.has(other_id): continue
			var b:Dictionary=w.animals[other_id]
			if b.play_partner!="" or not available(b) or b.species_id!=a.species_id or minf(b.entertainment,b.social)>80: continue
			var distance:int=w.distance(w.pos(a.cell),w.pos(b.cell))
			if distance>10: continue
			var rating:=float(distance)-float(Relations.affinity(a,other_id))/100.0
			if rating<score: score=rating; best=b
		if not best.is_empty():
			a.play_partner=best.uid; best.play_partner=id; a.play_minutes=0; best.play_minutes=0
			occupied[id]=true; occupied[best.uid]=true
			w.event("play_invitation",id,{"partner":best.uid})
			play(w,a,best)
