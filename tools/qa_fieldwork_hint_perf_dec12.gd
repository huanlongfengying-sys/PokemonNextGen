extends SceneTree
const F=preload("res://runtime/ecology/ecology_fieldwork.gd")
const W=preload("res://runtime/ecology/caterpie_world.gd")
class Legacy extends F:
	func hint(g)->void:
		var w=g.ecology
		if not focus.is_empty() and owner==w.get_instance_id():
			if focus.kind=="trail":
				var resource:Dictionary=w.resources.get(focus.id,{})
				var t:Dictionary=resource.get("environment",{}).get("track",{})
				if not Tracks.fresh(resource,w.minute) or Tracks.token(t)!=focus.token:focus={}
			elif rule_for(focus.kind).get("domain","")=="actor" and focus_checked_minute!=w.minute:
				focus_checked_minute=w.minute
				var a:Dictionary=w.animals.get(focus.id,{})
				if not wild(a) or not w.Trainer.physical_contact(w,g.cell,a,18+rank(0)*6):focus={}
				else:
					focus.p=w.pos(a.cell)
					if focus.kind=="aid" and w.Vitals.percent(a)>=75.0 and a.get("bleeding",0)<=0:focus={}
					elif focus.kind=="hunt" and a.get("bird_hunt",{}).get("prey","")!=focus.token:focus={}
	
		if hint_world!=w.get_instance_id():hint_world=w.get_instance_id();hint_checked_minute=-1;next_hint=0;last_receipt=null
		if not g.is_ecology_map(g.map_id) or g.auto_player.enabled or g.player_hud_timeout>0 or w.minute<next_hint or hint_checked_minute==w.minute or w.events.is_empty() or is_same(last_receipt,w.events.back()):return
		hint_checked_minute=w.minute
		last_receipt=w.events.back()
		var body:Dictionary=g.native_avatar.body(g)
		if not body.is_empty():
			var pursuits:Array=w.recent_events("wild_pursuit_step")
			for i in range(pursuits.size()-1,-1,-1):
				var e:Dictionary=pursuits[i]
				if w.minute-int(e.minute)>10:break
				var attacker:Dictionary=w.animals.get(e.uid,{})
				if e.data.target!=body.uid or not wild(attacker) or not w.Trainer.physical_contact(w,g.cell,attacker,8):continue
				g.player_feedback("曾经结怨的"+w.Profiles.name_of(attacker.species_id)+"正在追来！")
				next_hint=w.minute+30;return
		for k in ["fire","erosion","breach","waterway","ruin","flood","kill_site"]:
			var spec:Dictionary=ENCOUNTERS[k]
			var history:Array=w.recent_events(spec.event)
			if history.is_empty():continue
			var e:Dictionary=history.back()
			if w.minute-int(e.minute)>10:continue
			var site:=site_row(w,k,e)
			if site.is_empty() or w.distance(g.cell,site.p)>18+rank(0)*6 or cooling(w,site):continue
			if not w.Habitat.sight_clear(w,Vector3(g.cell.x*32,g.cell.y*32,16),Vector3(site.p.x*32,site.p.y*32,8)):continue
			g.player_feedback(spec.label+" · "+bearing(site.p-g.cell)+" · 按 F 查看")
			next_hint=w.minute+30;return
		var pairs:Array=[]
		for k in ["rare_hunted","last_stand","succession","fallen","ascended","prodigy","awakening","pack","war"]:
			var spec:Dictionary=ENCOUNTERS[k]
			pairs.append([spec.event,spec.label])
			if spec.has("also"):pairs.append([spec.also,spec.label])
		pairs.append_array([["hunt_started","附近传来追逐声"],["wound_received","附近传来受伤的叫声"],["nest_material","附近有筑巢动静"]])
		for spec in ENCOUNTERS.values():
			if spec.has("event") and not spec.get("site",false) and not pairs.has([spec.event,spec.label]):pairs.append([spec.event,spec.label])
		for pair in pairs:
			var events:Array=w.recent_events(pair[0])
			if events.is_empty():continue
			var e:Dictionary=events.back()
			if w.minute-int(e.minute)>10:continue
			var a:Dictionary=w.animals.get(e.uid,{})
			if not wild(a) or w.distance(g.cell,w.pos(a.cell))>18+rank(0)*6 or not w.Trainer.physical_contact(w,g.cell,a,18+rank(0)*6):continue
			if e.kind=="hunt_started" and not a.has("bird_hunt"):continue
			var valid:=true
			var matching:Array=ENCOUNTERS.keys().filter(func(k):return (ENCOUNTERS[k].get("event","")==e.kind or ENCOUNTERS[k].get("also","")==e.kind) and ENCOUNTERS[k].label==pair[1])
			for k in matching:
				if not event_live(w,k,a,e,g.cell):valid=false;break
			if not valid:continue
			g.player_feedback(pair[1]+" · "+bearing(w.pos(a.cell)-g.cell)+" · 按 F 查看")
			next_hint=w.minute+30;return

class Avatar:
	func body(_g):return {}
class Contact:
	func physical_contact(_w,_at,a,_radius):return a.get("visible",true)
class Names:
	func name_of(k):return k
class Health:
	func percent(a):return a.hp
class ActiveWorld extends RefCounted:
	var minute:=100
	var events:Array=[]
	var animals:Dictionary={}
	var duels:Dictionary={}
	var Trainer=Contact.new()
	var Profiles=Names.new()
	var Vitals=Health.new()
	func recent_events(k):return events.filter(func(e):return e.kind==k)
	func pos(a):return Vector2i(a[0],a[1])
	func distance(a,b):return absi(a.x-b.x)+absi(a.y-b.y)
	func duel_of(uid):
		for k in duels:
			if uid in duels[k].ids:return k
		return ""
class SceneFixture:
	var ecology
	var native_avatar=Avatar.new()
	var cell=Vector2i(10,10)
	var map_id="fixture"
	var auto_player={"enabled":false}
	var player_hud_timeout=0
	var feedback=""
	func is_ecology_map(_id):return true
	func player_feedback(msg):feedback=msg
func _initialize():call_deferred("run")
func parity()->bool:
	var w=ActiveWorld.new();var g=SceneFixture.new();g.ecology=w
	var a={"uid":"hunter","cell":[11,10],"alive":true,"hp":100,"is_egg":false,"species_id":"PIDGEOTTO","custody":"wild","visible":true}
	var b={"uid":"prey","cell":[12,10],"alive":true,"hp":20,"is_egg":false,"species_id":"CATERPIE","custody":"wild","visible":true,"shiny":true}
	w.animals={a.uid:a,b.uid:b}
	w.duels={"hunt":{"ids":[a.uid,b.uid,"other_hunter"],"pack_prey":b.uid,"phase":"realtime","rt":{"ending":""}}}
	w.events=[{"kind":"pack_hunt_started","uid":a.uid,"minute":100,"data":{"session":"hunt","prey":b.uid}}]
	var cases:Array=[]
	for mode in range(5):
		b.shiny=mode==0
		b.hp=20 if mode<2 else 100
		a.visible=mode!=3
		if mode==4:w.minute=111
		g.feedback="";Legacy.new().hint(g);var expected:String=g.feedback
		g.feedback="";F.new().hint(g)
		cases.append(g.feedback==expected and (not expected.is_empty() if mode<3 else expected.is_empty()))
	print("HINT_PARITY ",cases)
	return cases.all(func(ok):return ok)
func measure(f,g,iterations:int)->int:
	var w=g.ecology
	var start:=Time.get_ticks_usec()
	for i in range(iterations):
		w.minute+=1
		# New authoritative receipt each minute; the index is identical for both implementations.
		w.event("benchmark_unrelated","",{})
		f.hint(g)
	return Time.get_ticks_usec()-start
func run():
	var w=W.new();var g=SceneFixture.new();g.ecology=w
	for i in range(500):w.event("benchmark_unrelated","",{})
	var legacy=Legacy.new();var fast=F.new()
	measure(legacy,g,200);measure(fast,g,200)
	var old:Array=[];var new:Array=[]
	for i in range(5):
		if i%2==0:
			old.append(measure(legacy,g,2000));new.append(measure(fast,g,2000))
		else:
			new.append(measure(fast,g,2000));old.append(measure(legacy,g,2000))
	old.sort();new.sort()
	print("HINT_BENCH ",JSON.stringify({"iterations_per_sample":2000,"old_us":old,"new_us":new,"old_median_us":old[2],"new_median_us":new[2],"ring":w.events.size(),"identical_feedback":g.feedback==""}))
	quit(0 if g.feedback=="" and parity() else 1)
