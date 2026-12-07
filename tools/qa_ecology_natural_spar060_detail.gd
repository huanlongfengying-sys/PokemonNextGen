extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
func _initialize()->void: call_deferred("run")
func run()->void:
	var w:=W.new(); w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; w.setup(20261203)
	var counters:Dictionary={}; var species:Dictionary={}; var statuses:Dictionary={}
	for i in range(288):
		for sub in range(w.realtime_clock_steps()/48): w.advance_realtime(0.8)
		if w.minute%1440>=360 and w.minute%1440<1080 and w.minute%15==0:
			var elig:Array=[]
			for a in w.animals.values():
				if not a.alive or a.is_egg: continue
				species[a.species_id]=int(species.get(a.species_id,0))+1
				if not w.Realtime.supported(a):
					statuses["unsupported:"+a.species_id]=int(statuses.get("unsupported:"+a.species_id,0))+1; continue
				for key in ["supported","rest","energy","hunger","thirst","free","eligible"]:
					var yes:bool=false
					match key:
						"supported": yes=true
						"rest": yes=a.activity=="rest"
						"energy": yes=a.energy>=72
						"hunger": yes=a.hunger<30
						"thirst": yes=a.thirst<38
						"free": yes=a.leisure_id=="" and a.play_partner=="" and a.courtship.is_empty()
						"eligible": yes=w.Combat.eligible(w,a)
					if yes: counters[key]=int(counters.get(key,0))+1
				if w.Combat.eligible(w,a): elig.append(a)
			for a in elig:
				for b in elig:
					if a.uid==b.uid or a.species_id!=b.species_id: continue
					counters.same=int(counters.get("same",0))+1
					if w.distance(w.pos(a.cell),w.pos(b.cell))>5: continue
					counters.near=int(counters.get("near",0))+1
					if not w.Combat.Traits.willing(a,b,"social") or not w.Combat.Traits.willing(b,a,"social"): continue
					counters.willing=int(counters.get("willing",0))+1
					if not w.Combat.venue(w,a,b).is_empty():
						counters.venue=int(counters.get("venue",0))+1
						print("CANDIDATE ",w.minute," ",a.uid," entertainment=",a.entertainment," courage=",w.Combat.Traits.traits(a).courage," saturation=",a.activity_saturation.exercise," interest=",w.Combat.Traits.interest(a,"exercise")," curiosity=",w.Combat.Traits.curiosity(a)," other=",b.uid)
		if (i+1)%288==0: print("NATURAL_SPAR_DIAG day=",(i+1)/288," gates=",counters," species=",species," unsupported=",statuses," bouts=",w.totals.get("spar_completed",0))
	quit()