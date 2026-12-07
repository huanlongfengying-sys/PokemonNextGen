extends RefCounted
## Persistent underground geometry. Actors remain in world.animals; surface
## cell is their actual entrance anchor, underground.cell is their local cell.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Motor=preload("res://runtime/ecology/ecology_motor.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const MOUNTAIN_MAP:=290003
const MOUNTAIN_ID:="cave:mountain:01"
const DIRS=[Vector2i.DOWN,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP]
const MAX_CAVES:=24
static func capacity(w)->int:
	return MAX_CAVES*4 if w.expanded_formal_kanto else MAX_CAVES
const MAX_TILES:=512
const CACHE_LIFE:=1440
const SURFACE_NONE:=Vector2i(-1,-1)
static func xy(p:Vector2i)->Array: return [p.x,p.y]
static func pos(v:Array)->Vector2i: return Vector2i(int(v[0]),int(v[1]))
static func key(p:Vector2i)->String: return "%d,%d"%[p.x,p.y]
static func point(k:String)->Vector2i: return Vector2i(int(k.get_slice(",",0)),int(k.get_slice(",",1)))
static func integral(v:Variant)->bool: return (v is int or v is float) and is_finite(float(v)) and float(v)==floorf(float(v))
static func coord(v:Variant)->bool: return v is Array and v.size()==2 and integral(v[0]) and integral(v[1])
static func inside(c:Dictionary,p:Vector2i)->bool:
	return Rect2i(Vector2i.ZERO,pos(c.size)).has_point(p)
static func tile(c:Dictionary,p:Vector2i)->Dictionary:
	return c.tiles.get(key(p),{})
static func carve(c:Dictionary,p:Vector2i,room:String,width:int)->void:
	if inside(c,p) and p.x>0 and p.y>0 and p.x<int(c.size[0])-1 and p.y<int(c.size[1])-1:
		c.tiles[key(p)]={"room":room,"width":width,"stability":100}
static func dug_room(p:Vector2i)->String:
	if Rect2i(3,7,4,4).has_point(p): return "rest"
	if Rect2i(10,7,5,4).has_point(p): return "nursery"
	if Rect2i(6,2,5,3).has_point(p): return "storage"
	return "passage"
static func room(c:Dictionary,r:Rect2i,name:String,width:int)->void:
	for y in range(r.position.y,r.end.y):
		for x in range(r.position.x,r.end.x): carve(c,Vector2i(x,y),name,width)
static func corridor(c:Dictionary,a:Vector2i,b:Vector2i,width:int)->void:
	var p:=a
	carve(c,p,"passage",width)
	while p.x!=b.x:
		p.x+=signi(b.x-p.x); carve(c,p,"passage",width)
	while p.y!=b.y:
		p.y+=signi(b.y-p.y); carve(c,p,"passage",width)
static func make(id:String,kind:String,surface:Array,owner:String="")->Dictionary:
	var mountain:=kind=="mountain"
	var c:Dictionary={"id":id,"kind":kind,"size":[26,20] if mountain else [17,13],"tiles":{},"portals":[],"owner":owner,"cache":[],"excavated":0,"created":0,"last_used":0,"dig":{}}
	if mountain:
		room(c,Rect2i(3,11,8,6),"hall",112)
		room(c,Rect2i(14,10,8,7),"chamber",112)
		room(c,Rect2i(7,3,11,5),"chamber",112)
		room(c,Rect2i(20,4,4,4),"alcove",96)
		corridor(c,Vector2i(7,16),Vector2i(7,18),96)
		corridor(c,Vector2i(10,13),Vector2i(14,13),96)
		corridor(c,Vector2i(17,10),Vector2i(17,7),96)
		corridor(c,Vector2i(17,5),Vector2i(20,5),96)
		corridor(c,Vector2i(23,5),Vector2i(24,3),96)
		c.portals.append({"surface":surface[0],"inside":[7,18],"width":96,"open":true})
		if surface.size()>1: c.portals.append({"surface":surface[1],"inside":[24,3],"width":96,"open":true})
	else:
		# The underground nursery is actual floor geometry, not a hiding flag.
		room(c,Rect2i(3,7,4,4),"rest",52)
		room(c,Rect2i(10,7,5,4),"nursery",52)
		room(c,Rect2i(6,2,5,3),"storage",52)
		corridor(c,Vector2i(2,11),Vector2i(4,10),36)
		corridor(c,Vector2i(6,8),Vector2i(10,8),36)
		corridor(c,Vector2i(8,8),Vector2i(8,4),36)
		corridor(c,Vector2i(14,7),Vector2i(15,2),36)
		c.portals.append({"surface":surface[0],"inside":[2,11],"width":36,"open":true})
		if surface.size()>1: c.portals.append({"surface":surface[1],"inside":[15,2],"width":36,"open":true})
	return c
static func soften_room_edges(c:Dictionary)->void:
	# Only generated, unoccupied caves. Remove some actual convex room
	# corners, never passages, entrances or the last path between rooms.
	var keys:Array=c.tiles.keys(); keys.sort()
	var changed:=0
	for k in keys:
		var t:Dictionary=c.tiles[k]
		if t.room=="passage" or posmod(hash(c.id+":"+str(k)),3)==0: continue
		var p:=point(k)
		var neighbours:Array[Vector2i]=[]
		for d in DIRS:
			if not tile(c,p+d).is_empty(): neighbours.append(d)
		if neighbours.size()!=2 or neighbours[0]+neighbours[1]==Vector2i.ZERO: continue
		var protected:=false
		for e in c.portals:
			if p.distance_to(pos(e.inside))<=1.0: protected=true
		if protected: continue
		c.tiles.erase(k)
		var from:=pos(c.portals[0].inside)
		var connected:=true
		for other in c.tiles:
			if path(c,from,point(other),1.0).is_empty(): connected=false; break
		if not connected: c.tiles[k]=t
		else: changed+=1
		if changed>=8: break
static func portal_at(w,p:Vector2i,large_only:bool=false)->Dictionary:
	for c in w.caves.values():
		if large_only and c.kind!="mountain": continue
		for i in range(c.portals.size()):
			if pos(c.portals[i].surface)==p and c.portals[i].open: return {"cave":c.id,"index":i}
	return {}
static func near_portal(w,p:Vector2i,radius:int=2)->bool:
	for c in w.caves.values():
		for e in c.portals:
			if w.distance(p,pos(e.surface))<=radius: return true
	return false
static func clear_surface(w,p:Vector2i)->bool:
	if not w.environment_enabled: return true
	if near_portal(w,p,2): return false
	if w.expanded_formal_kanto and w.regional_resource_enabled and w.exact_topology_query_enabled:
		return not w.static_resource_near(p,2,["tree","grass","shrub","flower"]+w.Entities.More.KINDS+w.Entities.Next.KINDS.filter(func(k):return k!="sand"))
	if w.expanded_formal_kanto and w.regional_resource_enabled:
		for kind in ["tree","grass","shrub","flower"]+w.Entities.More.KINDS+w.Entities.Next.KINDS:
			if kind=="sand": continue
			for id in w.indexed_resource_ids(kind,p,2):
				if w.distance(p,w.pos(w.resources[id].cell))<=2: return false
		return true
	for r in w.resources.values():
		if (r.kind in ["tree","grass","shrub","flower"] or r.kind in w.Entities.More.KINDS or (r.kind in w.Entities.Next.KINDS and r.kind!="sand")) and w.distance(p,w.pos(r.cell))<=2: return false
	return true
static func free_surface(w,center:Vector2i)->Vector2i:
	for radius in range(0,10):
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				if absi(x)+absi(y)!=radius: continue
				var p:=center+Vector2i(x,y)
				if p.x<2 or p.y<2 or p.x>=w.map_width-2 or p.y>=w.map_height-2: continue
				if not w.walkable(p) or not w.Entities.can_dig(w,p) or w.resource_at(p)!="" or not portal_at(w,p).is_empty() or p==w.player_obstacle: continue
				if not clear_surface(w,p): continue
				if w.animals.values().any(func(a):return w.visible_body(a) and w.pos(a.cell)==p): continue
				return p
	return SURFACE_NONE
static func repair_legacy_mouths(w)->int:
	# Offline migration only: preserve mature trees and all underground
	# rooms, cache, owner and portal indices. Never move a mouth referenced
	# by an underground resident, player, or currently approaching body.
	var moved:=0
	for c in w.caves.values():
		if c.kind=="hollow": continue
		for i in range(c.portals.size()):
			var e:Dictionary=c.portals[i]
			var old:=pos(e.surface)
			if not w.resources.values().any(func(r):return r.kind in ["tree","grass","shrub","flower"] and w.distance(w.pos(r.cell),old)<=2): continue
			if w.player_obstacle==old: continue
			var busy:=false
			for a in w.animals.values():
				var u:Dictionary=a.get("underground",{})
				if u.get("cave")==c.id and int(u.get("entry",-1))==i: busy=true; break
				if not w.visible_body(a): continue
				if w.distance(w.pos(a.cell),old)<=1: busy=true; break
				var walk:Dictionary=a.get("rt_walk",{})
				var space:Dictionary=a.get("rt_space",{})
				if walk.get("cell")==e.surface or walk.get("goal")==e.surface or space.get("cell")==e.surface or space.get("journey",{}).get("goal")==e.surface: busy=true; break
			if busy: continue
			var replacement:=free_surface(w,old)
			if replacement==SURFACE_NONE: continue
			e.surface=xy(replacement)
			w.event("legacy_mouth_migration","",{"cave":c.id,"portal":i,"from":xy(old),"to":e.surface.duplicate()})
			moved+=1
	return moved
static func install(w)->bool:
	if not w.caves_enabled or not w.caves.is_empty(): return true
	var first:=free_surface(w,Vector2i(18,5))
	if first==SURFACE_NONE: return false
	w.caves[MOUNTAIN_ID]=make(MOUNTAIN_ID,"mountain",[xy(first)])
	var second:=free_surface(w,Vector2i(38,5))
	if second!=SURFACE_NONE: w.caves[MOUNTAIN_ID]=make(MOUNTAIN_ID,"mountain",[xy(first),xy(second)])
	# Existing abandoned burrow, not credited to any creature's digging.
	var hole:=free_surface(w,Vector2i(13,15))
	if hole!=SURFACE_NONE:
		var id:="burrow:0001"
		w.caves[id]=make(id,"burrow",[xy(hole)])
		var escape:=free_surface(w,hole+Vector2i(5,2))
		if escape!=SURFACE_NONE: w.caves[id]=make(id,"burrow",[xy(hole),xy(escape)])
		w.next_cave=2
	if w.environment_enabled:
		for c in w.caves.values(): soften_room_edges(c)
	return true
static func required_width(a:Dictionary)->float:
	var v:=Body.collision_volume(a)
	return maxf(v.x,v.y)*2.0
static func local_cell(p:Vector2)->Vector2i:
	return Vector2i(roundi(p.x/32.0),roundi(p.y/32.0))
static func combat_ready(a:Dictionary,invitation:bool=true)->bool:
	if not a.has("underground") or not Profiles.rodent(a) or not Profiles.biological_mobile(a) or a.underground.has("motion") or a.hunger>=45 or a.thirst>=55 or a.energy<15 or a.status!="NONE": return false
	if invitation: return a.energy>=65 and a.hunger<30 and a.thirst<38 and a.get("rodent_nursery","")=="" and not a.has("cave_food") and a.sleep_pressure<65 and a.stress<65 and a.activity=="rest"
	return true
static func floor_clear(c:Dictionary,a:Dictionary,p:Vector2)->bool:
	var v:=Body.collision_volume(a)
	if not fits(c,local_cell(p),required_width(a)): return false
	var lo:=local_cell(p-Vector2(v.x,v.y)+Vector2(0.02,0.02))
	var hi:=local_cell(p+Vector2(v.x,v.y)-Vector2(0.02,0.02))
	for y in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			if tile(c,Vector2i(x,y)).is_empty(): return false
	return true
static func combat_clear(w,a:Dictionary,from:Vector2,to:Vector2)->bool:
	if not a.has("underground") or not from.is_finite() or not to.is_finite(): return false
	var c:Dictionary=w.caves.get(a.underground.cave,{})
	if c.is_empty(): return false
	var span:=Body.collision_volume(a)
	var steps:=maxi(1,ceili(from.distance_to(to)/2.0))
	for i in range(1,steps+1):
		var p:=from.lerp(to,float(i)/steps)
		if not floor_clear(c,a,p): return false
		if w.cave_player.get("cave","")==c.id:
			for field in ["cell","previous"]:
				if not w.cave_player.has(field): continue
				var delta:Vector2=(p-Vector2(pos(w.cave_player[field]))*32.0).abs()
				if delta.x<span.x+15.99 and delta.y<span.y+15.99: return false
		for b in w.animals.values():
			if b.uid==a.uid or b.get("underground",{}).get("cave","")!=c.id or (not b.alive and b.get("corpse_until",-1)<=w.minute): continue
			var q:=Motor.point(b)
			if b.underground.has("motion"):
				q=render_point(b)-Vector2(16,32)
			var delta:Vector2=(p-q).abs()
			var ext:=span+Body.collision_volume(b)
			if local_cell(p)==pos(b.underground.cell) or (delta.x<ext.x-0.002 and delta.y<ext.y-0.002): return false
	return true
static func combat_move(w,a:Dictionary,destination:Vector2,forced:bool=false,pay_motion:bool=true)->bool:
	if not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a) or not a.alive or a.is_egg or (not forced and a.hp<=0) or a.underground.has("motion"): return false
	var origin:=Motor.point(a); var p:=Motor.unpack(Motor.pack(destination))
	if origin.distance_to(p)>Motor.TEST_MAX_PX*Motor.DT+0.001 or not combat_clear(w,a,origin,p): return false
	a.underground.cell=xy(local_cell(p)); a.underground.local_point=Motor.pack(p)
	if p.distance_to(Vector2(local_cell(p))*32.0)<0.0005: a.underground.erase("local_point")
	if pay_motion and not forced: a.energy=snappedf(maxf(0.0,float(a.energy)-origin.distance_to(p)/32.0*0.16*w.movement_energy_factor()),0.000001)
	return true
static func combat_visible(w,a:Dictionary,b:Dictionary)->bool:
	if not a.has("underground") or not b.has("underground") or a.underground.cave!=b.underground.cave or not b.alive or b.hp<=0: return false
	var c:Dictionary=w.caves[a.underground.cave]; var p:=Motor.point(a); var q:=Motor.point(b)
	if p.distance_to(q)>192.0: return false
	var n:=maxi(1,ceili(p.distance_to(q)/4.0))
	for i in range(n+1):
		if tile(c,local_cell(p.lerp(q,float(i)/n))).is_empty(): return false
	return true
static func start_spar(w,a:Dictionary,b:Dictionary)->bool:
	if not w.realtime_combat_enabled or not w.continuous_ground_enabled or not combat_ready(a) or not combat_ready(b) or a.uid==b.uid or a.species_id!=b.species_id or not combat_visible(w,a,b): return false
	if w.duel_of(a.uid)!="" or w.duel_of(b.uid)!="" or w.minute<int(a.get("spar_retry",0)) or w.minute<int(b.get("spar_retry",0)): return false
	if not w.Realtime.supported(a) or not w.Realtime.supported(b) or not w.Realtime.Stamina.available(a,"TACKLE") or not w.Realtime.Stamina.available(b,"TACKLE"): return false
	if not w.Combat.Traits.willing(a,b,"social") or not w.Combat.Traits.willing(b,a,"social"): return false
	var c:Dictionary=w.caves[a.underground.cave]
	if not w.Combat.legal_spacing(a,b,pos(b.underground.cell)-pos(a.underground.cell),true): return false
	if not floor_clear(c,a,Motor.point(a)) or not floor_clear(c,b,Motor.point(b)) or not combat_clear(w,a,Motor.point(a),Motor.point(a)) or not combat_clear(w,b,Motor.point(b),Motor.point(b)): return false
	if tile(c,pos(a.underground.cell)).room in ["nursery","passage","storage"] or tile(c,pos(b.underground.cell)).room in ["nursery","passage","storage"]: return false
	if not w.admit_combat([a.uid,b.uid]):return false
	var id:String="spar:%08d"%w.next_duel; w.next_duel+=1
	var s:Dictionary={"id":id,"ids":[a.uid,b.uid],"slots":[a.underground.cell.duplicate(),b.underground.cell.duplicate()],"phase":"assemble","started":w.minute,"turn":0,"first":a.uid,"last_action":-1,"physical_spacing":true,"cave":c.id,"stages":{a.uid:{"def":0,"speed":0},b.uid:{"def":0,"speed":0}}}
	w.duels[id]=s
	a.erase("burrow_pair"); b.erase("burrow_pair")
	w.Realtime.begin(w,s)
	w.event("cave_spar_started",a.uid,{"partner":b.uid,"cave":c.id,"session":id})
	return true
static func fits(c:Dictionary,p:Vector2i,width:float)->bool:
	var t:=tile(c,p)
	return not t.is_empty() and int(t.stability)>0 and float(t.width)+0.001>=width
static func occupied(w,id:String,p:Vector2i,except:String="",player:bool=true)->bool:
	if player and w.cave_player.get("cave","")==id and (pos(w.cave_player.cell)==p or pos(w.cave_player.get("previous",[-1,-1]))==p): return true
	for a in w.animals.values():
		if a.uid==except or not a.alive and int(a.get("corpse_until",-1))<=w.minute: continue
		var u:Dictionary=a.get("underground",{})
		if u.get("cave","")!=id: continue
		if pos(u.cell)==p or (u.has("motion") and pos(u.motion.to)==p): return true
	return false
static func path(c:Dictionary,from:Vector2i,to:Vector2i,width:float,blocked:Dictionary={})->Array:
	if not fits(c,from,width) or not fits(c,to,width) or blocked.has(key(to)): return []
	if from==to: return [xy(from)]
	var queue:Array[Vector2i]=[from]; var parent:Dictionary={key(from):""}; var i:=0
	while i<queue.size():
		var p:Vector2i=queue[i]; i+=1
		for d in DIRS:
			var q:=p+Vector2i(d); var k:=key(q)
			if parent.has(k) or blocked.has(k) or not fits(c,q,width): continue
			parent[k]=key(p); queue.append(q)
			if q==to:
				var result:Array=[xy(q)]; var back:String=parent[k]
				while back!="":
					result.push_front(xy(point(back))); back=parent[back]
				return result
	return []
## A connectivity check needs reachability, not a reconstructed path to
## every tile. Same neighbours and width gates as path(), one BFS.
static func connected_tiles(c:Dictionary,from:Vector2i,width:float)->Dictionary:
	var seen:Dictionary={}
	if not fits(c,from,width):return seen
	var queue:Array[Vector2i]=[from];seen[key(from)]=true
	var i:=0
	while i<queue.size():
		var p:Vector2i=queue[i];i+=1
		for d in DIRS:
			var q:=p+Vector2i(d);var k:=key(q)
			if seen.has(k) or not fits(c,q,width):continue
			seen[k]=true;queue.append(q)
	return seen
static func blocked(w,id:String,uid:String)->Dictionary:
	var out:Dictionary={}
	for a in w.animals.values():
		if a.uid==uid or not a.alive and int(a.get("corpse_until",-1))<=w.minute: continue
		var u:Dictionary=a.get("underground",{})
		if u.get("cave","")!=id: continue
		out[key(pos(u.cell))]=true
		if u.has("motion"): out[key(pos(u.motion.to))]=true
	if w.cave_player.get("cave","")==id:
		out[key(pos(w.cave_player.cell))]=true
		if w.cave_player.has("previous"): out[key(pos(w.cave_player.previous))]=true
	return out
static func surface_ready(w,a:Dictionary)->bool:
	return Profiles.mobile(a) and (not Profiles.flies(a) or Profiles.digs(a)) and w.Defense.grounded(a) and not a.has("rt_position") and w.duel_of(a.uid)=="" and a.leisure_id=="" and a.play_partner=="" and a.courtship.is_empty() and not w.Tribes.on_duty(w,a.uid) and not a.has("caught_by")
static func needs_exit(w,a:Dictionary)->bool:
	# A dependent nursery resident needs its carrier to enter, not an exit
	# reservation. Once independent or in severe need it retains priority.
	return not w.Rodents.dependent(a) and not a.is_egg and a.alive and a.hp>0 and (a.thirst>=48 or a.hunger>=38)
static func outgoing_waits(w,c:Dictionary,uid:String)->bool:
	for other in w.animals.values():
		if other.uid!=uid and other.get("underground",{}).get("cave","")==c.id and needs_exit(w,other): return true
	return false
static func yield_surface_mouth(w,a:Dictionary)->bool:
	if not w.caves_enabled or not surface_ready(w,a): return false
	var here:Vector2i=w.pos(a.cell)
	for other in w.animals.values():
		if not other.has("underground"): continue
		if not needs_exit(w,other): continue
		var u:Dictionary=other.get("underground",{})
		var c:Dictionary=w.caves.get(u.get("cave",""),{})
		if c.is_empty(): continue
		for e in c.portals:
			if not e.open or pos(u.cell)!=pos(e.inside): continue
			var mouth:=pos(e.surface)
			if here!=mouth and (not w.spatial_motion_enabled or not w.SpatialMotion.overlaps(a,w.Motor.point3(w,a),other,Vector3(mouth.x*32.0,mouth.y*32.0,0.0))): continue
			for d in w.DIRS:
				var dest:Vector2i=here+d
				if dest==mouth or not w.walkable(dest) or not w.SpatialMotion.landing_clear(w,a,dest): continue
				if w.SpatialMotion.overlaps(a,Vector3(dest.x*32.0,dest.y*32.0,0.0),other,Vector3(mouth.x*32.0,mouth.y*32.0,0.0)): continue
				w.approach(a,{"id":"","goal":dest},"crawl")
				if w.pos(a.cell)!=here or a.has("rt_walk"):
					w.event("cave_mouth_yield",a.uid,{"cave":c.id,"waiting":other.uid,"goal":w.xy(dest)})
					return true
	return false
static func enter(w,a:Dictionary,id:String,index:int)->bool:
	if a.has("body_shape"): return false
	if not w.caves_enabled or not w.caves.has(id) or not surface_ready(w,a) or not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a): return false
	var c:Dictionary=w.caves[id]
	if index<0 or index>=c.portals.size(): return false
	if c.portals.size()==1 and outgoing_waits(w,c,a.uid) and not w.Defense.active(a): return false
	var e:Dictionary=c.portals[index]
	var p:=pos(e.inside); var width:=required_width(a)
	if not e.open or pos(a.cell)!=pos(e.surface) or width>float(e.width) or not fits(c,p,width) or occupied(w,id,p,a.uid): return false
	if Motor.point(a).distance_to(Vector2(w.pos(a.cell))*32.0)>0.01: return false
	w.Defense.clear(w,a,"cave_entered"); w.SpatialMotion.release(a)
	a.underground={"cave":id,"cell":e.inside.duplicate(),"entry":index,"since":w.minute,"intent":"shelter"}
	a.activity="rest"; a.target=""; c.last_used=w.minute
	e.scent_at=w.minute
	w.event("cave_entered",a.uid,{"cave":id,"portal":index,"cell":e.inside.duplicate()})
	return true
static func leave(w,a:Dictionary,index:int)->bool:
	var u:Dictionary=a.get("underground",{})
	if u.is_empty() or u.has("motion") or u.has("local_point") or w.duel_of(a.uid)!="" or not a.alive or a.hp<=0: return false
	var c:Dictionary=w.caves[u.cave]
	if index<0 or index>=c.portals.size(): return false
	var e:Dictionary=c.portals[index]; var surface:=pos(e.surface)
	if not e.open or pos(u.cell)!=pos(e.inside) or required_width(a)>float(e.width) or not w.walkable(surface) or surface==w.player_obstacle: return false
	# Validate on the actual surface, not using the stale entrance anchor.
	var probe:=a.duplicate(true); probe.erase("underground"); probe.cell=e.surface.duplicate()
	if w.spatial_motion_enabled and not w.SpatialMotion.landing_clear(w,probe,surface): return false
	if w.ground_blockers(a.uid).has(w.key(surface)): return false
	a.cell=e.surface.duplicate(); a.erase("underground"); a.activity="crawl"
	a.erase("burrow_pair")
	if Profiles.digs(a): a.burrow_retry=w.minute+30
	e.scent_at=w.minute
	w.event("cave_exited",a.uid,{"cave":c.id,"portal":index,"cell":a.cell.duplicate()})
	return true
static func request_move(w,a:Dictionary,goal:Vector2i)->bool:
	var u:Dictionary=a.get("underground",{})
	if u.is_empty() or u.has("motion") or u.has("local_point") or w.duel_of(a.uid)!="" or not a.alive or a.hp<=0: return false
	var c:Dictionary=w.caves[u.cave]
	var route:=path(c,pos(u.cell),goal,required_width(a),blocked(w,c.id,a.uid))
	if route.size()<2: return route.size()==1
	var to:Vector2i=pos(route[1]); var d:=to-pos(u.cell)
	a.direction=6 if d.x>0 else 4 if d.x<0 else 2 if d.y>0 else 8
	a.activity="crawl"
	if w.continuous_ground_enabled:
		u.motion={"to":xy(to),"goal":xy(goal),"progress":0.0}
	else: finish_move(w,a,to)
	return false
static func finish_move(w,a:Dictionary,to:Vector2i)->void:
	a.underground.cell=xy(to); a.underground.erase("motion"); a.energy=maxf(0.0,float(a.energy)-0.16*w.movement_energy_factor())
	w.totals.steps+=1
	w.event("cave_step",a.uid,{"cave":a.underground.cave,"cell":a.underground.cell.duplicate()})
static func advance(w,a:Dictionary)->void:
	var u:Dictionary=a.get("underground",{})
	if w.duel_of(a.uid)!="": return
	if u.has("local_point"):
		if a.alive and a.hp>0:
			var p:=Motor.point(a); var dest:=Vector2(pos(u.cell))*32.0
			combat_move(w,a,p.move_toward(dest,60.0*Motor.DT),false)
		return
	if not u.has("motion"): return
	if not a.alive or a.hp<=0: u.erase("motion"); return
	var to:=pos(u.motion.to); var c:Dictionary=w.caves[u.cave]
	if not fits(c,to,required_width(a)) or occupied(w,c.id,to,a.uid):
		u.erase("motion"); return
	var speed:=Motor.speed(float(w.individual.stats(a).SPEED),Motor.TEST_MAX_PX,0.6*lerpf(0.5,1.0,float(a.energy)/100.0))*(0.8 if a.has("material_carry") else 1.0)
	u.motion.progress=minf(1.0,snappedf(float(u.motion.progress)+speed*Motor.DT/32.0,0.000001))
	if u.motion.progress>=1.0:
		var goal:=pos(u.motion.get("goal",u.motion.to))
		finish_move(w,a,to)
		if goal!=to: request_move(w,a,goal)
static func render_point(a:Dictionary)->Vector2:
	var u:Dictionary=a.underground
	var p:=Motor.point(a)
	if u.has("motion"): p=p.lerp(Vector2(pos(u.motion.to))*32.0,float(u.motion.progress))
	return p+Vector2(16,32)
static func try_refuge(w,a:Dictionary,threat:Vector2i)->bool:
	if not w.caves_enabled or not Profiles.capability(a,"cave_refuge") or a.hunger>=70 or a.thirst>=75 or a.energy<12 or a.attached!="": return false
	var here:Vector2i=w.pos(a.cell); var choice:Dictionary={}; var best:=5
	for c in w.caves.values():
		for i in range(c.portals.size()):
			var e:Dictionary=c.portals[i]; var p:=pos(e.surface)
			if not e.open or required_width(a)>float(e.width) or occupied(w,c.id,pos(e.inside),a.uid) or w.distance(threat,p)<2: continue
			var distance:int=w.distance(here,p)
			if distance>=best or (here!=p and w.route(here,p,false,w.ground_blockers(a.uid)).is_empty()): continue
			best=distance; choice={"id":c.id,"index":i,"goal":p}
	if choice.is_empty(): return false
	if here==choice.goal and enter(w,a,choice.id,choice.index): return true
	w.approach(a,{"id":"","goal":choice.goal},"crawl")
	return true
static func tick_actor(w,a:Dictionary)->void:
	var u:Dictionary=a.underground; var c:Dictionary=w.caves[u.cave]
	if a.is_egg:
		a.egg_steps=w.individual.remaining_egg_steps(a)
		if a.stage_age>=w.RULES.egg_minutes:
			var adult:=a.duplicate(true); adult.is_egg=false
			if fits(c,pos(u.cell),required_width(adult)) and w.individual.hatch(a):
				a.stage_age=0; a.activity="hatch"; a.hunger=30; w.totals.hatches+=1
				if Profiles.rodent(a): a.rodent_feeds=0; a.rodent_nursery=c.id
				w.event("hatch",a.uid,{"cave":c.id})
		return
	a.hunger=minf(100.0,float(a.hunger)+float(Profiles.get_profile(a).hunger_rate)*w.need_factor())
	a.thirst=minf(100.0,float(a.thirst)+0.22*w.need_factor()); a.energy=maxf(0.0,float(a.energy)-0.24*w.basal_energy_factor(a))
	if a.hunger>=95 or a.thirst>=95: Vitals.harm(w,a,0.4)
	if Profiles.rodent(a):
		var span:=Profiles.adult_lifespan_minutes(a)
		if float(a.age)>span*0.85: Vitals.harm(w,a,0.1+0.6*clampf((float(a.age)-span*0.85)/(span*0.15),0,1))
	if a.hp<=0:
		u.erase("motion"); a.activity="rest"; Vitals.ko_tick(w,a); return
	if u.has("motion") or u.has("local_point") or w.duel_of(a.uid)!="": return
	if w.minute%15==0 and a.entertainment<65 and combat_ready(a):
		for b in w.animals.values():
			if b.entertainment<75 and start_spar(w,a,b): return
	# A resident at the only mouth must yield to hungry/thirsty occupants.
	# Never leave a newborn or injured body blocking a passage indefinitely
	# by sending healthy arrivals into a full, unfinished burrow.
	if c.portals.size()==1 and outgoing_waits(w,c,a.uid) and not a.is_egg:
		var mouth:=pos(c.portals[0].inside)
		if pos(u.cell)==mouth and leave(w,a,0): return
		if not needs_exit(w,a):
			var route:=path(c,pos(u.cell),mouth,required_width(a),blocked(w,c.id,a.uid))
			if not route.is_empty():
				request_move(w,a,mouth); return
	if w.kanto_test_profile and a.hunger>=25 and w.Meat.forage_cave(w,a,c): return
	if w.Entities.Next.underground_roots(w,a,c): return
	if Profiles.rodent(a) and w.Rodents.underground_tick(w,a,c): return
	if not Profiles.rodent(a) and can_dig(a) and not needs_exit(w,a) and w.minute-int(u.since)<60 and a.sleep_pressure<65 and w.Rodents.build(w,a,c): return
	var here:=pos(u.cell); var width:=required_width(a)
	# Needs can interrupt the shelter. No hidden free meals or teleport exit.
	if needs_exit(w,a) or (Profiles.rodent(a) and (not w.Rodents.child_for(w,a).is_empty() or a.get("rodent_visit",{}).get("cave",c.id)!=c.id)) or w.minute-int(u.since)>=60:
		if a.hunger>=45 and eat_cache(w,a): return
		var best:Array=[]; var index:=-1
		for i in range(c.portals.size()):
			var e:Dictionary=c.portals[i]
			if not e.open or float(e.width)<width or w.player_obstacle==pos(e.surface) or w.ground_blockers(a.uid).has(w.key(pos(e.surface))): continue
			var r:=path(c,here,pos(e.inside),width,blocked(w,c.id,a.uid))
			if not r.is_empty() and (best.is_empty() or r.size()<best.size()): best=r; index=i
		if index>=0:
			if here==pos(c.portals[index].inside): leave(w,a,index)
			else: request_move(w,a,pos(c.portals[index].inside))
			return
	else:
		var best:Array=[]
		for k in c.tiles:
			var t:Dictionary=c.tiles[k]
			if t.room not in ["rest","nursery","alcove"]: continue
			var r:=path(c,here,point(k),width,blocked(w,c.id,a.uid))
			if not r.is_empty() and (best.is_empty() or r.size()<best.size()): best=r
		if best.size()>1: request_move(w,a,pos(best.back())); return
	a.activity="sleep" if a.sleep_pressure>35 else "rest"
	Vitals.restore_energy(a,1.5 if a.activity=="sleep" else 0.5,a.activity=="sleep")
static func can_dig(a:Dictionary)->bool:
	return Profiles.digs(a) and Profiles.biological_mobile(a)
static func excavate(w,a:Dictionary,id:String,target:Vector2i)->bool:
	# A qualified future burrower must stand beside a solid soil cell and
	# pay real work on separate biological ticks. No remote room creation.
	if not can_dig(a) or not w.animals.has(a.uid) or not is_same(w.animals[a.uid],a) or w.duel_of(a.uid)!="" or not w.caves.has(id) or a.get("underground",{}).get("cave","")!=id or a.underground.has("motion") or a.energy<12 or a.hunger>=65 or a.thirst>=65: return false
	var c:Dictionary=w.caves[id]; var here:=pos(a.underground.cell)
	if c.kind!="burrow" or (c.owner!="" and c.owner!=a.uid) or not inside(c,target) or target.x<1 or target.y<1 or target.x>=int(c.size[0])-1 or target.y>=int(c.size[1])-1 or here.distance_to(target)!=1.0 or c.tiles.has(key(target)) or c.tiles.size()>=MAX_TILES: return false
	var job:Dictionary=c.dig
	if job.is_empty(): c.dig={"uid":a.uid,"cell":xy(target),"work":0,"last":-1}; job=c.dig
	if job.uid!=a.uid or pos(job.cell)!=target or int(job.last)==w.minute: return false
	var paid:Dictionary={}
	var prior:int=int(job.work)
	job.labor_minutes=int(job.get("labor_minutes",prior))+5
	# Native learned DIG improves work rate, not the amount of earth created.
	# Same 12 SP per complete tile, no second work ledger or teleport.
	if w.realtime_combat_enabled and prior<=20 and Motor.point(a).distance_to(Vector2(here)*32.0)<0.01 and a.moves.any(func(m):return m.id=="DIG"):
		paid=Stamina.spend(a,"DIG")
	if paid.is_empty():
		job.work+=5; a.energy=maxf(0.0,float(a.energy)-2.0)
	else:
		job.work+=10
		var proof:Dictionary={"move":"DIG","cave":id,"cell":xy(target),"stand":xy(here),"work_before":prior,"work_after":int(job.work)}
		proof.merge(paid); w.event("skill_excavation",a.uid,proof)
	job.last=w.minute; w.Entities.disturb(w,pos(c.portals[0].surface),1); a.activity="burrow_dig"
	if job.work>=30:
		carve(c,target,dug_room(target),maxi(int(c.portals[0].width),ceili(required_width(a)))); c.excavated+=1; c.dig={}
		w.event("burrow_excavated",a.uid,{"cave":id,"cell":xy(target),"minutes":int(job.labor_minutes),"work":30})
	return true
static func valid_excavation(e:Dictionary,actors:Dictionary)->bool:
	var d:Dictionary=e.data
	if not actors.has(e.uid) or d.get("move")!="DIG" or not d.get("cave") is String or not d.cave.begins_with("burrow:") or not coord(d.get("cell")) or not coord(d.get("stand")) or pos(d.cell).distance_to(pos(d.stand))!=1.0 or not Stamina.valid_cost(d,"DIG"): return false
	return integral(d.get("work_before")) and integral(d.get("work_after")) and int(d.work_before) in [0,5,10,15,20] and d.work_after==d.work_before+10
static func deposit(w,a:Dictionary)->bool:
	var u:Dictionary=a.get("underground",{}); var pack:Dictionary=a.get("cave_food",{})
	if u.is_empty() or u.has("motion") or pack.is_empty() or pack.kind!="seed" or pack.has("child"): return false
	var c:Dictionary=w.caves[u.cave]
	if tile(c,pos(u.cell)).get("room")!="storage" or c.cache.size()>=20: return false
	c.cache.append(pack.duplicate(true)); a.erase("cave_food")
	w.event("burrow_food_stored",a.uid,{"cave":c.id,"kind":pack.kind,"amount":pack.amount})
	return true
static func collect_supply(w,a:Dictionary,target:Dictionary,child:String="")->bool:
	if not can_dig(a) or not Profiles.mobile(a) or not w.Defense.grounded(a) or a.has("cave_food") or a.has("material_carry") or not w.resources.has(target.get("id")) or w.duel_of(a.uid)!="": return false
	var r:Dictionary=w.resources[target.id]; var kind:String=r.kind
	if kind not in ["seed","water"] or int(r.stock)<1 or (kind=="water" and child==""): return false
	if child!="" and (not w.animals.has(child) or a.uid not in w.animals[child].parents or not w.Rodents.dependent(w.animals[child])): return false
	var goal:Vector2i=target.goal
	if goal not in w.resource_cells(a,r,false): return false
	var site:Dictionary={}
	if w.continuous_space_enabled:
		site=Motor.Contact.water_site(w,a,goal,w.water_cells) if kind=="water" else Motor.Contact.food_site(w,a,r,goal)
		if site.is_empty() or (kind=="water" and site.get("water_id","")!=r.id): return false
		if w.pos(a.cell)!=goal or Motor.point(a).distance_to(site.stand)>=0.01:
			if w.approach(a,target,"crawl"):
				if kind=="water": Motor.queue_drink(w,a,site)
				else: Motor.queue_food(w,a,site)
			return true
		a.direction=int(site.direction)
	elif w.pos(a.cell)!=goal:
		w.approach(a,target,"crawl"); return true
	var amount:int=mini(int(r.stock),3 if child!="" else 1)
	r.stock-=amount; a.cave_food={"kind":kind,"amount":amount,"expires":w.minute+(120 if kind=="water" else CACHE_LIFE)}
	if child!="": a.cave_food.child=child
	var ledger:String="cave_"+kind+"_collected"
	w.totals[ledger]=int(w.totals.get(ledger,0))+amount
	a.activity="leaf_pick"
	w.event("burrow_food_collected",a.uid,{"source":r.id,"kind":kind,"amount":amount,"child":child})
	return true
static func collect_seed(w,a:Dictionary,r:Dictionary)->bool:
	if not w.resources.has(r.get("id")) or not is_same(w.resources[r.id],r) or r.kind!="seed" or pos(a.cell)!=pos(r.cell): return false
	return collect_supply(w,a,{"id":r.id,"goal":w.pos(r.cell)})
static func consume_supply(w,a:Dictionary,pack:Dictionary)->void:
	var amount:int=pack.amount
	if pack.kind=="seed": w.Birds.eat_seed(w,a,amount)
	else:
		a.thirst=maxf(0,float(a.thirst)-Profiles.Size.satiation(a,amount,12.0,Profiles.get_profile(a)))
		w.totals.water_drunk+=amount; a.activity="drink"
		w.Experience.nutrition(w,a,"water",float(amount)/Profiles.Size.demand(a,Profiles.get_profile(a)))
	var ledger:String="cave_"+str(pack.kind)+"_eaten"
	w.totals[ledger]=int(w.totals.get(ledger,0))+amount
	w.event("eat_seed" if pack.kind=="seed" else "drink",a.uid,{"amount":amount,"kind":pack.kind,"cave":a.get("underground",{}).get("cave",""),"carried":true})
static func eat_cache(w,a:Dictionary)->bool:
	var u:Dictionary=a.get("underground",{})
	if u.is_empty() or u.has("motion") or a.hp<=0 or Profiles.get_profile(a).diet!="seed": return false
	var c:Dictionary=w.caves[u.cave]
	if tile(c,pos(u.cell)).get("room")!="storage": return false
	for i in range(c.cache.size()):
		var pack:Dictionary=c.cache[i]
		if int(pack.expires)<=w.minute: continue
		c.cache.remove_at(i); consume_supply(w,a,pack)
		w.event("burrow_food_eaten",a.uid,{"cave":c.id,"amount":pack.amount}); return true
	return false
static func decay(w)->void:
	for c in w.caves.values():
		if c.kind in ["burrow","hollow"] and c.owner!="" and (not w.animals.get(c.owner,{}).get("alive",false) or w.minute-int(c.last_used)>4320):
			w.event("burrow_abandoned",c.owner,{"cave":c.id}); c.owner=""; c.dig={}
		# Weathering affects actual excavated tiles. Never collapse an occupied
		# tile, an entrance, or a passage that would strand inhabitants.
		if c.kind in ["burrow","hollow"] and w.minute%1440==0 and w.minute>int(c.created):
			for k in c.tiles.keys():
				var t:Dictionary=c.tiles[k]
				t.stability=maxi(1,int(t.stability)-1)
				var p:=point(k)
				if t.stability>1 or t.room!="passage" or occupied(w,c.id,p) or c.portals.any(func(e):return pos(e.inside)==p): continue
				var old:Dictionary=t.duplicate(true); c.tiles.erase(k)
				var connected:=true
				for other in c.tiles:
					if path(c,pos(c.portals[0].inside),point(other),1.0).is_empty(): connected=false; break
				for a in w.animals.values():
					if a.alive and a.get("underground",{}).get("cave","")==c.id and not c.portals.any(func(e):return e.open and float(e.width)>=required_width(a) and not path(c,pos(a.underground.cell),pos(e.inside),required_width(a)).is_empty()): connected=false; break
				if not connected: c.tiles[k]=old
				else: w.event("burrow_collapse","",{"cave":c.id,"cell":xy(p)})
		for i in range(c.cache.size()-1,-1,-1):
			if int(c.cache[i].expires)>w.minute: continue
			w.totals.cave_seed_lost=int(w.totals.get("cave_seed_lost",0))+int(c.cache[i].amount); c.cache.remove_at(i)
	for a in w.animals.values():
		var pack:Dictionary=a.get("cave_food",{})
		if not pack.is_empty() and (not a.alive or int(pack.expires)<=w.minute):
			var ledger:String="cave_"+str(pack.kind)+"_lost"
			w.totals[ledger]=int(w.totals.get(ledger,0))+int(pack.amount); a.erase("cave_food")
static func valid_pack(pack:Variant,now:int)->bool:
	return pack is Dictionary and pack.get("kind") in ["seed","water"] and integral(pack.get("amount")) and pack.amount>=1 and pack.amount<=3 and integral(pack.get("expires")) and pack.expires>=0 and pack.expires<=now+(120 if pack.kind=="water" else CACHE_LIFE)
static func valid_world(w,cs:Variant,actors:Dictionary,rs:Dictionary,water:Dictionary,now:int,next:int,totals:Dictionary)->bool:
	if not cs is Dictionary or cs.size()>capacity(w) or next<1: return false
	var anchors:Dictionary={}; var occupied_cells:Dictionary={}; var stock:=0; var carried_water:=0
	var tree_cells:Dictionary={}
	for r in rs.values():
		if r.kind=="tree":tree_cells[key(pos(r.cell))]=true
	for id in cs:
		var c:Variant=cs[id]
		if not c is Dictionary or c.get("id")!=id or c.get("kind") not in ["mountain","burrow","hollow"] or not coord(c.get("size")) or not c.get("tiles") is Dictionary or c.tiles.is_empty() or c.tiles.size()>MAX_TILES or not c.get("portals") is Array or c.portals.is_empty() or c.portals.size()>4: return false
		if c.kind=="mountain" and (id!=MOUNTAIN_ID or pos(c.size)!=Vector2i(26,20)) or c.kind=="burrow" and (not str(id).begins_with("burrow:") or pos(c.size)!=Vector2i(17,13) or not str(id).get_slice(":",1).is_valid_int() or int(str(id).get_slice(":",1))>=next): return false
		if c.kind=="hollow":
			var site:Dictionary=rs.get(c.get("site",""),{}); var host:Dictionary=rs.get(c.get("host",""),{})
			if site.get("kind")!="hollow" or site.get("cave")!=id or site.get("host")!=c.get("host") or host.get("kind")!="tree" or pos(c.size)!=Vector2i(8,7) or c.portals.size()!=2 or c.portals[0].get("surface")!=site.cell: return false
			if c.portals.any(func(e):return not coord(e.get("surface")) or w.distance(pos(e.surface),pos(host.cell))!=1): return false
		if not c.get("owner") is String or (c.owner!="" and not actors.has(c.owner)) or not integral(c.get("excavated")) or c.excavated<0 or not integral(c.get("created")) or c.created<0 or c.created>now or not integral(c.get("last_used")) or c.last_used<0 or c.last_used>now: return false
		if not c.get("dig") is Dictionary or not c.get("cache") is Array or c.cache.size()>20: return false
		if not w.Materials.valid_store(w,c): return false
		for pack in c.cache:
			if not valid_pack(pack,now) or pack.kind!="seed": return false
			stock+=int(pack.amount)
		for k in c.tiles:
			if not k is String or k!=key(point(k)) or not inside(c,point(k)): return false
			var t:Variant=c.tiles[k]
			if not t is Dictionary or t.get("room") not in ["passage","hall","chamber","alcove","rest","nursery","storage"] or not integral(t.get("width")) or t.width<12 or t.width>160 or not integral(t.get("stability")) or t.stability<1 or t.stability>100: return false
		var open_cells:Array=[]
		for e in c.portals:
			if not e is Dictionary or not coord(e.get("surface")) or not coord(e.get("inside")) or not integral(e.get("width")) or e.width<12 or e.width>160 or not e.get("open") is bool or not w.inside(pos(e.surface)) or not fits(c,pos(e.inside),float(e.width)): return false
			var k:=key(pos(e.surface))
			if anchors.has(k) or water.has(k): return false
			if e.has("scent_at") and (not integral(e.scent_at) or e.scent_at<0 or e.scent_at>now): return false
			if tree_cells.has(k):return false
			anchors[k]=true
			if e.open: open_cells.append(e.inside)
		if open_cells.is_empty(): return false
		var reachable:=connected_tiles(c,pos(open_cells[0]),1.0)
		for k in c.tiles:
			if not reachable.has(k):return false
		if not c.dig.is_empty():
			var d:Dictionary=c.dig
			if not actors.has(d.get("uid")) or not Profiles.digs(actors[d.uid]) or not coord(d.get("cell")) or not inside(c,pos(d.cell)) or c.tiles.has(key(pos(d.cell))) or not integral(d.get("work")) or int(d.work) not in [0,5,10,15,20,25] or not integral(d.get("last")) or d.last>now: return false
			if d.has("labor_minutes") and (not integral(d.labor_minutes) or int(d.labor_minutes)%5!=0 or d.labor_minutes<ceili(float(d.work)/10.0)*5 or d.labor_minutes>d.work): return false
	for a in actors.values():
		if a.has("rodent_scent"):
			if not Profiles.rodent(a) or not a.rodent_scent is Array or a.rodent_scent.size()>13: return false
			var previous:=-1
			for mark in a.rodent_scent:
				if not mark is Dictionary or not coord(mark.get("cell")) or not w.inside(pos(mark.cell)) or not integral(mark.get("minute")) or mark.minute<previous or mark.minute>now: return false
				previous=int(mark.minute)
		if a.has("rodent_visit_retry") and (not Profiles.rodent(a) or not integral(a.rodent_visit_retry) or a.rodent_visit_retry<0 or a.rodent_visit_retry>now+180): return false
		if a.has("rodent_visit"):
			var v:Variant=a.rodent_visit
			if not Profiles.rodent(a) or not v is Dictionary or not actors.has(v.get("partner")) or v.partner==a.uid or not cs.has(v.get("cave")) or not integral(v.get("until")) or v.until<0 or v.until>now+240: return false
			var b:Dictionary=actors[v.partner]
			if not Profiles.rodent(b) or b.gender==a.gender or b.get("rodent_visit",{}).get("partner","")!=a.uid or b.rodent_visit.cave!=v.cave or b.rodent_visit.until!=v.until: return false
		if a.has("burrow_retry") and (not Profiles.digs(a) or not integral(a.burrow_retry) or a.burrow_retry<0 or a.burrow_retry>now+30): return false
		if a.has("rodent_feeds") and (not Profiles.rodent(a) or not integral(a.rodent_feeds) or a.rodent_feeds<0): return false
		if a.has("rodent_nursery") and (not Profiles.rodent(a) or not cs.has(a.rodent_nursery) or a.parents.size()!=2): return false
		if a.has("burrow_home") and (not Profiles.digs(a) or not a.burrow_home is String or not cs.has(a.burrow_home) or cs[a.burrow_home].kind not in ["burrow","hollow"]): return false
		if a.has("burrow_pair"):
			var pair:Variant=a.burrow_pair
			if not Profiles.rodent(a) or not pair is Dictionary or not actors.has(pair.get("partner")) or pair.partner==a.uid or not integral(pair.get("minutes")) or int(pair.minutes) not in [5,10,15] or not integral(pair.get("last")) or pair.last<0 or pair.last>now: return false
		for field in ["surface_dig","exit_dig"]:
			if not a.has(field): continue
			var job:Variant=a[field]
			if not Profiles.digs(a) or not job is Dictionary or not integral(job.get("work")) or int(job.work) not in [0,5,10,15,20,25] or not integral(job.get("last")) or job.last< -1 or job.last>now: return false
			if field=="surface_dig" and (not coord(job.get("cell")) or not w.inside(pos(job.cell))): return false
		if a.has("cave_food"):
			if not valid_pack(a.cave_food,now): return false
			if a.cave_food.has("child") and (not actors.has(a.cave_food.child) or a.uid not in actors[a.cave_food.child].parents): return false
			if a.cave_food.kind=="seed": stock+=int(a.cave_food.amount)
			else: carried_water+=int(a.cave_food.amount)
		if not a.has("underground"): continue
		var u:Variant=a.underground
		if not u is Dictionary or not cs.has(u.get("cave")) or not coord(u.get("cell")) or not integral(u.get("entry")) or not integral(u.get("since")) or u.since<0 or u.since>now or u.get("intent")!="shelter" or a.attached!="" or a.has("rt_space") or a.has("rt_air") or a.has("rt_walk") or a.has("rt_position") or a.get("space_airborne",false) or a.leisure_id!="" or a.play_partner!="" or not a.courtship.is_empty(): return false
		var c:Dictionary=cs[u.cave]; var width:=required_width(a)
		if u.entry<0 or u.entry>=c.portals.size() or pos(a.cell)!=pos(c.portals[int(u.entry)].surface) or not fits(c,pos(u.cell),width): return false
		if u.has("local_point"):
			if u.has("motion") or not Motor.valid_pair(u.local_point,832.0) or local_cell(Motor.unpack(u.local_point))!=pos(u.cell) or not floor_clear(c,a,Motor.unpack(u.local_point)): return false
		if a.alive or int(a.get("corpse_until",-1))>now:
			var k:String=u.cave+":"+key(pos(u.cell))
			if occupied_cells.has(k): return false
			occupied_cells[k]=true
		if u.has("motion"):
			var m:Variant=u.motion
			if not a.alive or a.hp<=0 or not m is Dictionary or not coord(m.get("to")) or pos(u.cell).distance_to(pos(m.to))!=1.0 or not fits(c,pos(m.to),width) or not Vitals.bounded(m.get("progress"),0,0.999999): return false
			if m.has("goal") and (not coord(m.goal) or path(c,pos(m.to),pos(m.goal),width).is_empty()): return false
			var k:String=u.cave+":"+key(pos(m.to))
			if occupied_cells.has(k): return false
			occupied_cells[k]=true
		var exit_exists:=false
		for e in c.portals:
			if e.open and float(e.width)>=width and not path(c,pos(u.cell),pos(e.inside),width).is_empty(): exit_exists=true
		if not exit_exists: return false
	for field in ["cave_seed_collected","cave_seed_eaten","cave_seed_lost","cave_water_collected","cave_water_eaten","cave_water_lost"]:
		if not integral(totals.get(field,0)) or totals.get(field,0)<0: return false
	return int(totals.get("cave_seed_collected",0))==stock+int(totals.get("cave_seed_eaten",0))+int(totals.get("cave_seed_lost",0)) and int(totals.get("cave_water_collected",0))==carried_water+int(totals.get("cave_water_eaten",0))+int(totals.get("cave_water_lost",0))
