extends "res://tools/qa_ecology_combat_cognition.gd"
func differences(a:Variant,b:Variant,path:String,out:Array)->void:
	if out.size()>=20:return
	if a is Dictionary and b is Dictionary:
		for k in a:
			if not b.has(k):out.append([path+"/"+str(k),"missing"])
			else:differences(a[k],b[k],path+"/"+str(k),out)
		for k in b:
			if not a.has(k):out.append([path+"/"+str(k),"extra"])
	elif a is Array and b is Array:
		if a.size()!=b.size():out.append([path,"length",a.size(),b.size()])
		for i in range(mini(a.size(),b.size())):differences(a[i],b[i],path+"/"+str(i),out)
	elif a!=b:out.append([path,a,b])
func run()->void:
	var w:=fixture();var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
	a.iv.SPEED=0;b.iv.SPEED=31;b.ev.SPEED=252;b.contest.smart=0;b.nature="TIMID"
	var s:=start(w,a,b)
	if s.is_empty() or not RT.arm(w,s,a,b):quit(2);return
	var copy:Model=null
	for i in range(160):
		w.advance_realtime(Motor.DT)
		if copy!=null:
			copy.advance_realtime(Motor.DT)
			if norm(copy.snapshot())!=norm(w.snapshot()):
				var out:Array=[]
				differences(JSON.parse_string(norm(w.snapshot())),JSON.parse_string(norm(copy.snapshot())),"",out)
				print("COGNITION_FIRST_DIFF ",JSON.stringify({"step":i,"expanded":w.expanded_formal_kanto,"differences":out}));quit(1);return
		elif not w.events.filter(func(e):return e.kind=="rt_evade_started" and e.uid==b.uid).is_empty():
			copy=clone(w)
			if copy==null:quit(2);return
			copy.player_obstacle=w.player_obstacle
	print("COGNITION_NO_DIFF");quit(0)
