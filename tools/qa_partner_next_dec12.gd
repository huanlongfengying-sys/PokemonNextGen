extends "res://tools/qa_partner_final_dec12.gd"
func clone(w:Model)->Model:
	var other:=Model.new()
	other.spatial_motion_enabled=true;other.realtime_combat_enabled=true
	other.continuous_ground_enabled=w.continuous_ground_enabled
	other.individual.load_kanto()
	return other if other.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func run()->void:
	var w:=fixture();w.individual.load_kanto();w.continuous_ground_enabled=true
	var p:=point(w)
	var a:=make(w,p,"VULPIX","DROUGHT","EMBER")
	var b:=make(w,p+Vector2i.RIGHT,"PSYDUCK","CLOUDNINE","WATERGUN")
	check(not a.is_empty() and not b.is_empty(),"native weather pair")
	if not a.is_empty() and not b.is_empty():
		var owner:String=w.Trainer.PLAYER
		w.Trainer.register(w,owner,10);w.Trainer.bind(w,a,owner,"POKEBALL",false)
		a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
		var started:=Combat.start(w,a.uid,b.uid,false,owner)
		check(started,"weather encounter admitted")
		if started:
			var sid:String=w.duel_of(a.uid)
			for i in range(600):
				if not w.duels.has(sid) or w.duels[sid].phase=="realtime":break
				w.advance_realtime(Motor.DT)
			var s:Dictionary=w.duels.get(sid,{})
			if s.get("phase")=="realtime":
				var env=w.Realtime.Program.EnvironmentSkill
				check(env.weather(s)=="sun" and env.weather(s,w)=="","native entry weather suppressed by living Cloud Nine")
				check(clone(w)!=null,"active entry weather full snapshot restores")
				for i in range(1500):
					if not w.duels.has(sid):break
					w.advance_realtime(Motor.DT)
				check(not releases(w).is_empty(),"physical encounter emitted paid skill releases")
				check(clone(w)!=null,"post encounter snapshot restores")
			else:check(false,"native encounter became realtime")
	var w2:=fixture();w2.individual.load_kanto()
	p=point(w2)
	var g:=make(w2,p,"SNORLAX","GLUTTONY","TACKLE")
	var n:=make(w2,p+Vector2i.RIGHT*2,"SNORLAX","IMMUNITY","TACKLE")
	check(not g.is_empty() and not n.is_empty(),"two legal Snorlax")
	if not g.is_empty() and not n.is_empty():
		for v in [g,n]:
			v.held_item="FIGYBERRY"
			v.hp=floori(Vitals.maximum(v)*0.4);v.hp_residual=0.0
		var before:int=g.hp
		RT.Items.tick(w2,g);RT.Items.tick(w2,n)
		check(g.hp>before and g.held_item=="" and n.held_item=="FIGYBERRY","Gluttony consumes real flavor berry earlier; ordinary threshold unchanged")
		check(g.held_berry_memory.item=="FIGYBERRY" and clone(w2)!=null,"berry provenance survives full snapshot")
	print("PARTNER_NEXT ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
