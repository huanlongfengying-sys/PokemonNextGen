extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
const E=preload("res://runtime/ecology/ecology_energy_mastery.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var w:=W.new()
	if not w.individual.load_family(true):quit(1);return
	var count:=0;var bad:Array=[];var flying:=0;var caps:Dictionary={0:0,25:0,65:0,85:0,100:0}
	for id in w.Profiles.FAMILY:
		var a:Dictionary={"species_id":id,"moves":[],"is_egg":false,"alive":true,"hp":10}
		var native:Array=w.individual.species(a).get("types",[])
		for t in E.TYPES:
			var cap:=E.aptitude(w,a,t)
			var known:=E.qualified(w,a,t)
			count+=1
			if not caps.has(cap):bad.append([id,t,"cap"]);continue
			caps[cap]+=1
			if known!=(t in w.Profiles.get_profile(a).get("innate_energy",[]) and not E.blocked(w,a,t)):bad.append([id,t,"initial"])
			if t=="GROUND" and "FLYING" in native and not "GROUND" in native:
				flying+=1
				if cap!=0 or known:bad.append([id,t,"flight"])
			var seen:=a.duplicate(true);seen.energy_mastery={t:{"understanding":100,"control":0,"output":0,"success":0,"last_cast":0,"last_seen":1}}
			if E.qualified(w,seen,t)!=(cap>0):bad.append([id,t,"observation"])
			if E.mastered(w,seen,t)!=known:bad.append([id,t,"mastery"])
	print("ENERGY_MATRIX ",w.Profiles.FAMILY.size()," species ",count," cells ",flying," flying ground bans ",caps," errors ",bad)
	quit(0 if count==151*18 and bad.is_empty() else 1)
