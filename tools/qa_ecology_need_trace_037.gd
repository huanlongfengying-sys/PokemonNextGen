extends "res://tools/qa_pidgey_family.gd"
func run()->void:
	var w:=world()
	var severe:=0
	var bad:=0
	for day in range(5):
		for i in range(288):
			for sub in range(int(w.realtime_clock_steps()/48)): w.advance_realtime(0.8)
			for a in w.animals.values():
				if not Motor.valid_position(w,a): bad+=1
				if not a.alive or a.is_egg or (a.hunger<85 and a.thirst<85): continue
				if a.hunger>=95 or a.thirst>=95: severe+=5
				if i%6!=0: continue
				var info:Dictionary={}
				for k in ["species_id","age","stage_age","hunger","thirst","energy","hp","sleep_pressure","activity","cell","attached","target","bird_home","bird_feeds","bird_carry","bird_fledge","defense","leisure_id","courtship","rt_space","rt_walk","rt_air","space_destination","space_rejected_goal","space_wait","space_rejected_tree"]: 
					if a.has(k): info[k]=a[k]
				if Birds.dependent(a):
					info.parents=[]
					for uid in a.parents:
						var p:Dictionary=w.animals[uid]
						info.parents.append({"uid":uid,"hunger":p.hunger,"thirst":p.thirst,"energy":p.energy,"activity":p.activity,"cell":p.cell,"carry":p.get("bird_carry",{}),"attached":p.attached})
				print("NEED_TRACE ",w.minute," ",a.uid," ",JSON.stringify(info))
		print("NEED_DAY ",day+1," severe=",severe," bad=",bad)
	print("NEED_TRACE_END")
	quit(0)
