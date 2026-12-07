extends "res://tools/qa_ecology_realtime_tackle.gd"
const Grid=preload("res://runtime/ecology/ecology_skill_grid.gd")
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func run()->void:
	var cells:Dictionary={}
	check(Grid.index_of([0.0,0.0],[4,4],[0,0],[1,1])==0,"upstream lower edge")
	check(Grid.index_of([1.0,1.0],[4,4],[0,0],[1,1])==15,"upstream inclusive upper edge clipped")
	check(Grid.index_of([0.5,0.25],[4,4],[0,0],[1,1])==9,"row-major upstream grid flattening")
	check(Grid.index_of([NAN,0.0],[4,4],[0,0],[1,1])==-1,"nonfinite measures rejected")
	check(Grid.index_of([0.0,0.0],[100,100],[0,0],[1,1])==-1,"bounded cell budget")
	check(Grid.add_single(cells,{"id":"a"},2.0,[0.2,0.2],[4,4],[0,0],[1,1])==2,"new niche")
	check(Grid.add_single(cells,{"id":"b"},1.0,[0.2,0.2],[4,4],[0,0],[1,1])==0,"inferior niche candidate rejected")
	check(Grid.add_single(cells,{"id":"c"},3.0,[0.2,0.2],[4,4],[0,0],[1,1])==1 and cells["0"].solution.id=="c","elite replacement")
	check(Grid.add_single(cells,{"id":"d"},1.0,[0.9,0.9],[4,4],[0,0],[1,1])==2 and cells.size()==2,"different niche retains lower damage specialist")
	var w:=fixture(); var actors:=pair(w,1.0,0.0)
	var recipe={"base":"TACKLE","carrier":"body_contact","mix":{"NORMAL":60,"BUG":40}}
	for a in actors:
		var unit=w.individual.unit(a); unit.learn_move("STRINGSHOT",0); a.merge(unit.state,true)
		check(P.configure(w,a,recipe),"actual actor research permission")
		check(P.observed_archive(w,a).is_empty(),"no archive entry before combat")
	actors[0].iv.SPEED=31; actors[1].iv.SPEED=0
	var s:=start(w,actors[0],actors[1])
	check(not s.is_empty(),"actual spar accepted")
	if s.is_empty(): quit(1); return
	for i in range(1000):
		w.advance_realtime(Motor.DT)
		if results(w).any(func(e):return e.data.has("program") and e.data.damage>0): break
	var actual_hits:=results(w).filter(func(e):return e.data.has("program") and e.data.damage>0)
	check(not actual_hits.is_empty(),"actual paid contact")
	if not actual_hits.is_empty():
		var a:Dictionary=w.animals[actual_hits[0].uid]
		var before:=norm(w.snapshot()); var archive:=P.observed_archive(w,a)
		check(archive.size()==1 and archive.values()[0].solution.serial==actual_hits[0].data.serial and archive.values()[0].objective>0,"native real receipt creates donor archive elite")
		check(norm(w.snapshot())==before,"archive view cannot mutate authoritative world")
		var restored:=clone(w)
		check(restored!=null and norm(P.observed_archive(restored,restored.animals[a.uid]))==norm(archive),"archive rebuilt from actual saved receipts")
	print("SKILL_GRID042_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)