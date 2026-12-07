extends "res://tools/qa_pidgey_transitions.gd"
const XP=preload("res://runtime/ecology/ecology_experience.gd")
func test_curves()->void:
	check(is_equal_approx(XP.gap_factor(20,20),1.0) and is_equal_approx(XP.gap_factor(20,19),0.8) and is_equal_approx(XP.gap_factor(20,15),0.32768),"relative level attenuation 100/80/32.768 percent")
	check(is_equal_approx(XP.effective(10,5,100,true),100.0) and XP.effective(11,5,100,true)<100.0,"early food bonus through level ten then continuous decline")
	check(XP.effective(50,5,100,true)<0.01 and XP.effective(80,5,100,true)<0.00001 and XP.effective(50,50,100)>10.0,"ordinary food cannot sustain high-level progression; equal opponents remain meaningful")
	check(XP.strength_band(30)=="首领级实力" and XP.strength_band(50)=="霸主级实力" and XP.strength_band(80)=="神兽级实力","strength bands do not grant title or levels")
	var w:=fixture(); var p:=open_point(w)
	var uid:=w.spawn("PIDGEY",p,"FEMALE",false,[],true)
	check(uid!="","native progression fixture placed")
	if uid=="": return
	var a:Dictionary=w.animals[uid]
	var old:int=a.exp; var level:int=a.level
	check(XP.grant(w,a,10,0.5,"fixture") ==0 and a.exp==old and a.exp_fraction==500000,"fraction retained without minimum one")
	var c:=clone(w)
	check(c!=null and c.animals[uid].exp_fraction==500000,"fraction persists across actual JSON save")
	check(XP.grant(w,a,10,0.5,"fixture")==1 and a.exp==old+1 and a.exp_fraction==0,"two fractional receipts settle one native EXP")
	check(XP.grant(w,a,10,20,"fixture")>0 and a.level>=level and a.exp==old+21,"native level and stats derive from accumulated EXP")
	var bad:=w.snapshot(); bad.animals[uid].exp_fraction=1000000
	check(not w.restore(bad),"reject forged fractional balance")
	var cap_world:=fixture(); var cap_uid:=cap_world.spawn("PIDGEY",open_point(cap_world),"FEMALE",false,[],true)
	var top:Dictionary=cap_world.animals[cap_uid]
	check(cap_world.individual.update_level(top,100) and XP.nutrition(cap_world,top,"seed",100)==0 and top.level==100,"native maximum level cannot be exceeded")
func calibration()->void:
	# Analytical workload model, NOT a natural world or fabricated battle
	# receipts. Each scenario only measures the actual shared formula.
	var milestones:Dictionary={}
	for mode in ["diet","active","elite"]:
		var level:=1; var xp:=0.0; var dates:Dictionary={}
		for day in range(1,3651):
			var daily:=XP.effective(level,5,320,true)+XP.effective(level,10,40,true)
			if mode!="diet" and level>=10:
				# Assumed equal-level opponent base EXP 150; one actual
				# victory every 2 days or 1 per day in the workload.
				daily+=XP.effective(level,level,150.0*level/5.0)*(0.5 if mode=="active" else 1.0)
			xp+=daily
			while level<100 and xp>=Model.Identity.Individual.exp_at(level+1,"Parabolic"):
				level+=1
				if level in [10,20,30,50,80,100]: dates[str(level)]=day
			if level>=100: break
		milestones[mode]=dates
	print("XP_WORKLOAD ",JSON.stringify(milestones))
	check(milestones.diet.has("10") and milestones.diet["10"]<=3 and not milestones.diet.has("30"),"ordinary diet early growth but no level 30 in ten-year workload")
	check(milestones.elite.has("30") and milestones.elite.has("50") and milestones.elite["50"]>milestones.elite["30"] and milestones.elite["80"]>milestones.elite["50"],"sustained equal-level victories yield progressively rarer milestones")
func run()->void:
	test_curves(); calibration(); hunt()
	print("EXPERIENCE_QA ",checks," failed=",failures); quit(0 if failures.is_empty() else 1)
