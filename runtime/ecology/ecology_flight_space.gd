extends RefCounted
## Three-dimensional air reservations use the same individual and tile as
## ecology. Height is a bounded actual movement parameter, not an identity,
## render-only random jitter, or a new animal record.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const LEVELS:=5
const LEVEL_PX:=52.0
static func height(a:Dictionary)->float:
	return int(a.get("flight_level",0))*LEVEL_PX
static func center(w,a:Dictionary,p:Vector2i,level:int)->Vector2:
	var winged:bool=Profiles.flies(a)
	return Vector2(p)*32.0+Vector2(16.0,32.0-(31.0 if winged else 10.0)-level*LEVEL_PX)
static func fits(w,a:Dictionary,p:Vector2i,level:int,other:Dictionary,op:Vector2i,other_level:int)->bool:
	var delta:=center(w,a,p,level)-center(w,other,op,other_level)
	# Maximum opaque original atlas bounds measured across all sixteen frames,
	# with a small movement/wing margin. Grounded animals occupy the low band.
	var other_wing:bool=Profiles.flies(other)
	return absf(delta.x)>=(64.0 if other_wing else 44.0) or absf(delta.y)>=(50.0 if other_wing else 34.0)
static func preferred(w,a:Dictionary,p:Vector2i,reserved:Dictionary={},only_reserved:bool=false)->int:
	# Low airspace is preferred; retain the current band only if the two
	# lowest choices are occupied. Avoid climbing into a permanent tower.
	var levels:Array[int]=[0,1,int(a.get("flight_level",0))]
	for i in range(LEVELS):
		if i not in levels: levels.append(i)
	var nearby:Array=[]
	for other in w.animals.values():
		if other.uid==a.uid or not w.visible_body(other) or other.attached!="": continue
		var op:Vector2i=w.pos(other.cell)
		if absi(op.x-p.x)>3 or absi(op.y-p.y)>9: continue
		if Profiles.airborne(other) and only_reserved and not reserved.has(other.uid): continue
		nearby.append(other)
	for level in levels:
		var clear:=true
		for other in nearby:
			var op:Vector2i=w.pos(other.cell)
			if Profiles.airborne(other):
				if not fits(w,a,p,level,other,op,int(reserved.get(other.uid,other.get("flight_level",0)))): clear=false; break
			elif not fits(w,a,p,level,other,op,0): clear=false; break
		if clear: return level
	return -1
static func settle(w)->void:
	# Resolve newly airborne actions (including dances and takeoff), preserving
	# the last legal band. No tile relocation, no extra step and no fake reward.
	var ids:Array=w.animals.keys(); ids.sort(); var reserved:Dictionary={}
	for uid in ids:
		var a:Dictionary=w.animals[uid]
		if not Profiles.airborne(a): continue
		var level:=preferred(w,a,w.pos(a.cell),reserved,true)
		if level<0:
			# A genuinely crowded projection can exceed the allowed air bands.
			# Retain its previous physical height; approach will avoid new entry.
			w.totals.flight_congestion=int(w.totals.get("flight_congestion",0))+1
			level=int(a.get("flight_level",0))
		if level!=int(a.get("flight_level",0)): w.totals.flight_level_changes=int(w.totals.get("flight_level_changes",0))+1
		a.flight_level=level; reserved[uid]=level
