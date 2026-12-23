extends "res://tools/qa_ecology_realtime_tackle.gd"
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var legacy:bool="--dark-only" in OS.get_cmdline_user_args()
	for move in (["BITE","CRUNCH"] if legacy else ["BITE","CRUNCH","SHADOWBALL"]):
		var successes:=0; var misses:=0; var replay:=true; var rejected:=true; var actual:=true
		for seed in range(1,25):
			var w:=fixture(); var actors:=pair(w); var a:Dictionary=actors[0]; var b:Dictionary=actors[1]
			w.rng.seed=seed
			for actor in actors:
				var u=w.individual.unit(actor); u.learn_move(move); actor.merge(u.state,true)
				if not P.configure(w,actor,{"base":move,"carrier":"part_contact" if legacy else P.FORMS[move],"mix":{"DARK" if legacy else w.individual.catalog.get_record("moves",move).type:100}}): actual=false
			var s:=start(w,a,b)
			if s.is_empty(): actual=false; continue
			for i in range(500):
				w.advance_realtime(Motor.DT)
				if not w.duels.has(s.id): break
				var list:=results(w).filter(func(e):return e.data.get("rt",{}).get("secondary",{}).get("applied",false))
				if list.is_empty(): continue
				var d:Dictionary=list[0].data; var p:Dictionary=d.rt.secondary
				if p.kind=="flinch": actual=actual and int(s.rt.motors[d.target].get("flinch_until",0))==p.until
				else:
					var stat:="DEFENSE" if legacy else str(p.kind).to_upper()
					actual=actual and RT.effective_stat(w,w.animals[d.target],stat)==floorf(float(w.individual.stats(w.animals[d.target])[stat])/1.5)
				var c:=clone(w)
				replay=replay and c!=null
				if c!=null:
					for j in range(20): w.advance_realtime(Motor.DT); c.advance_realtime(Motor.DT)
					replay=replay and norm(c.snapshot())==norm(w.snapshot())
				var bad:=w.snapshot()
				for e in bad.events:
					if e.kind=="battle_action" and e.data.get("rt",{}).get("secondary",{}).get("applied",false): e.data.rt.secondary.roll=100; break
				rejected=rejected and not Model.new().restore(bad)
				break
			for e in results(w):
				var p:Dictionary=e.data.rt.get("secondary",{})
				if p.is_empty(): continue
				if p.applied: successes+=1
				else: misses+=1
			if successes>=2 and misses>=2: break
		check(successes>=2 and misses>=2,move+" native probability both outcomes")
		check(actual,move+" changes actual motor/stat")
		check(replay,move+" mid-effect deterministic replay")
		check(rejected,move+" forged chance receipt rejected")
	print("SECONDARY057_QA " if legacy else "SECONDARY060_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)