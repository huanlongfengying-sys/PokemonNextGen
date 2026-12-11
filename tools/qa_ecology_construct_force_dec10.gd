extends "res://tools/qa_ecology_construct_dec10.gd"
func run()->void:
	for strength in [75,-75]:
		var w:=fixture();w.continuous_ground_enabled=true
		var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
		for actor in actors:
			var u=w.individual.unit(actor);u.learn_move("SHADOWBALL");u.learn_move("GUST");actor.merge(u.state,true)
		var raw:=recipe("tether")
		raw.delivery.construct.width=24;raw.delivery.construct.bend=0;raw.delivery.construct.length=128
		raw.delivery.construct.mechanics={"stiffness":30,"elasticity":15,"strength":180,"force":strength}
		raw.vm=[{"op":"wait","ticks":7},{"op":"velocity","percent":100}]
		raw.delivery.interval=12
		var p:=P.compile(raw)
		check(not p.is_empty() and P.compile(P.graph_for(p))==p,"force recipe "+str(strength))
		if p.is_empty():continue
		check(P.configure(w,a,p),"native force configure")
		check(P.configure(w,b,{"base":"SHADOWBALL","carrier":"ball","mix":{"BUG":100},"vm":[{"op":"anchor"}]}),"native opponent")
		var s:=start(w,a,b);check(not s.is_empty(),"native spar")
		if s.is_empty():continue
		var id:=wait_field(w,a,s);check(id!="","paid field promoted")
		if id=="":continue
		var f:Dictionary=w.world_fields[id].field
		var copy:=clone(w);check(copy!=null,"active restore")
		for i in range(160):
			if not w.world_fields.has(id):break
			w.advance_realtime(Motor.DT)
			if copy!=null:copy.advance_realtime(Motor.DT)
		var events:=w.events.filter(func(e):return e.kind=="world_field_pulse" and e.data.id==id and e.data.get("effects",{}).has("force") and e.data.effects.force.applied)
		check(not events.is_empty(),"native paid contact moved target "+str(strength))
		for e in events:
			var x:Dictionary=e.data.effects;var origin:=Motor.unpack3(f.paid.field_origin);var at:=Motor.unpack3(x.target)
			var delta:=Motor.unpack(x.force.to)-Vector2(at.x,at.y)
			check(delta.dot(Vector2(origin.x-at.x,origin.y-at.y))*strength>0,"correct impulse direction")
		check(copy!=null and norm(w.snapshot())==norm(copy.snapshot()),"force deterministic replay")
		var restored:=clone(w)
		check(restored!=null,"force history restores")
		if restored==null:
			var ss:Dictionary=JSON.parse_string(JSON.stringify(w.snapshot()))
			print("VALIDATORS field=",F.valid_history(w,ss,ss.animals)," combat=",Combat.valid(w,ss.duels,ss.animals,int(ss.minute),int(ss.next_duel))," receipts=",Combat.valid_receipts(w,ss.events,ss.animals,ss.totals,int(ss.minute)))
			for e in ss.events:
				if e.kind=="world_field_pulse" and e.data.id==id:print("EFFECTS ",F.valid_effects(w,e.data.field,e.data,ss.animals)," ",e.data.get("effects",{}))
		if not events.is_empty():
			var bad:=w.snapshot()
			for e in bad.events:
				if e.kind=="world_field_pulse" and e.data.id==id and e.data.get("effects",{}).has("force"):
					e.data.effects.force.to[0]+=30;break
			check(not Model.new().restore(bad),"forged force destination rejected")
	print("FORCE_DEC10 ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
