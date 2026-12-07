extends "res://runtime/ecology/ecology_combat.gd"
const DiagRT=preload("res://tools/rim_rt_diagnostic.gd")
static func diagnose(line:int)->bool:
	print("RIM_NESTED_REJECT Combat ",line);return false
static func valid(w,duels:Dictionary,actors:Dictionary,now:int,next_id:int)->bool:
	var used:Dictionary={}
	for id in duels:
		var s:Variant=duels[id]
		if not s is Dictionary or s.get("id")!=id or not id is String or not id.begins_with("spar:") or not id.get_slice(":",1).is_valid_int() or int(id.get_slice(":",1))>=next_id: return diagnose(502)
		if s.get("phase") not in ["assemble","fight","reposition","realtime"] or not s.get("ids") is Array or not s.get("slots") is Array or s.slots.size()!=s.ids.size() or not s.get("stages") is Dictionary: return diagnose(503)
		if s.has("group"):
			if s.group!=true or s.ids.size() not in [3,4] or s.phase!="realtime" or s.has("cave") or s.has("airborne_combat") or s.has("predator") or s.has("defender") or s.has("bird_conflict") or not s.get("physical_spacing",false): return diagnose(505)
		elif s.ids.size()!=2: return diagnose(506)
		if s.has("rampage") and (s.rampage!=s.ids[0] or s.phase!="realtime" or s.has("group") or s.has("defender") or s.has("predator") or s.has("bird_conflict") or s.has("cave") or not s.get("physical_spacing",false) or not actors.has(s.ids[0]) or not actors.has(s.ids[1]) or w.distance(w.pos(s.slots[0]),w.pos(s.slots[1]))>6): return diagnose(507)
		if s.has("hostile") and (s.hostile!=true or not s.get("group",false) or not s.get("conflict_edges") is Array or s.conflict_edges.is_empty()): return diagnose(508)
		if s.has("competition") and (s.phase!="realtime" or s.ids.size()!=2 or not s.competition is Dictionary or s.has("group") or s.has("predator") or s.has("defender") or s.has("rampage") or s.has("bird_conflict") or s.has("airborne_combat") or s.has("cave") or not s.get("physical_spacing",false)): return diagnose(509)
		if not integral(s.get("turn")) or not integral(s.get("started")) or int(s.turn)<0 or int(s.turn)>(MAX_ACTIONS if s.phase=="realtime" else MAX_ACTIONS-1) or int(s.started)<0 or int(s.started)>now or (s.phase!="realtime" and now-int(s.started)>75): return diagnose(510)
		if not integral(s.get("last_action",-1)) or int(s.get("last_action",-1))>now: return diagnose(511)
		if s.has("hit_turn") and (not integral(s.hit_turn) or int(s.hit_turn)<0 or int(s.hit_turn)>=int(s.turn)): return diagnose(512)
		if s.phase=="assemble" and (s.turn!=0 or s.get("first")!=""): return diagnose(513)
		if s.phase in ["fight","reposition","realtime"] and s.get("first") not in s.ids: return diagnose(514)
		if s.phase=="realtime" and not DiagRT.valid(w,s,actors): return diagnose(515)
		if s.has("defender"):
			if s.phase!="realtime" or s.defender!=s.ids[0] or not actors.has(s.defender) or s.turn>1: return diagnose(517)
			var defense:Dictionary=actors[s.defender].get("defense",{})
			if defense.get("kind") not in ["hit","enemy","predator"] or defense.get("source")!=s.ids[1] or defense.get("phase")!="counter" or not defense.get("countered",false): return diagnose(519)
			if defense.kind in ["enemy","predator"] and not w.Defense.natural_enemy(actors[s.ids[0]],actors[s.ids[1]]): return diagnose(520)
		if s.has("predator"):
			if s.has("defender") or s.phase!="realtime" or s.predator!=s.ids[0] or not actors.has(s.predator) or not actors.has(s.ids[1]): return diagnose(522)
			if not Profiles.prey_for(actors[s.predator],actors[s.ids[1]]) or actors[s.predator].get("bird_hunt",{}).get("prey","")!=s.ids[1]: return diagnose(523)
		if s.has("water_combat"):
			if s.water_combat!=true or not s.get("airborne_combat",false) or s.phase!="realtime" or s.has("predator") or s.has("bird_conflict") or s.has("defender") or not w.continuous_space_enabled or not s.ids.all(func(uid):return Realtime.AirSkill.Water.submerged(actors[uid])): return diagnose(525)
		elif s.has("airborne_combat"):
			if s.airborne_combat!=true or s.phase!="realtime" or s.has("defender") or not Profiles.flies(actors[s.ids[0]]) or (not s.has("predator") and not Profiles.flies(actors[s.ids[1]])): return diagnose(527)
		if s.has("bird_conflict") and (not s.get("airborne_combat",false) or s.has("predator") or s.bird_conflict not in ["nursery","territory"]): return diagnose(528)
		if s.phase!="realtime" and s.has("rt"): return diagnose(529)
		if s.phase=="reposition" and (s.turn<1 or not s.get("physical_spacing",false)): return diagnose(530)
		for i in range(s.ids.size()):
			var uid:Variant=s.ids[i]; var p:Variant=s.slots[i]
			if not actors.has(uid) or used.has(uid) or not p is Array or p.size()!=2 or not w.inside(w.pos(p)): return diagnose(533)
			var a:Dictionary=actors[uid]
			if (s.phase!="realtime" and not can_continue(a,false,s.phase=="assemble" and w.realtime_combat_enabled)) or a.leisure_id!="" or a.play_partner!="" or not a.courtship.is_empty(): return diagnose(535)
			if s.phase=="fight" and a.cell!=p: return diagnose(536)
			var st:Variant=s.stages.get(uid)
			if not st is Dictionary or not integral(st.get("def")) or not integral(st.get("speed")) or int(st.def) not in range(0,7) or int(st.speed) not in range(-6,1): return diagnose(538)
			used[uid]=true
		if s.has("physical_spacing") and not s.physical_spacing is bool: return diagnose(540)
		if s.has("cave") and (s.phase!="realtime" or s.has("airborne_combat") or s.has("predator") or s.has("defender") or s.has("bird_conflict") or not s.cave is String): return diagnose(541)
		if s.get("group",false):
			for uid in s.ids:
				if not s.get("hostile",false) and actors[uid].species_id!=actors[s.ids[0]].species_id: return diagnose(544)
		elif s.has("competition"):
			if not w.Competition.valid_slots(w,s): return diagnose(546)
		elif not s.has("rampage") and not s.get("airborne_combat",false) and ((actors[s.ids[0]].species_id!=actors[s.ids[1]].species_id and not s.has("predator") and not s.has("defender") and not (s.get("research_pair",false) and research_pair(actors[s.ids[0]],actors[s.ids[1]]))) or not legal_spacing(actors[s.ids[0]],actors[s.ids[1]],w.pos(s.slots[1])-w.pos(s.slots[0]),bool(s.get("physical_spacing",false)))): return diagnose(547)
		if s.has("research_pair") and (s.research_pair!=true or not w.realtime_combat_enabled or s.has("group") or s.has("predator") or s.has("defender") or s.has("rampage") or s.has("airborne_combat") or not research_pair(actors[s.ids[0]],actors[s.ids[1]])): return diagnose(548)
	return next_id>=1
