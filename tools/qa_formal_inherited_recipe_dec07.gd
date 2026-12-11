extends "res://tools/qa_formal_kin_culture_dec07.gd"
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func run()->void:
	var w=S.model("4,3")
	w.setup(int(S.Atlas.tile("4,3").seed))
	w.next_uid=S.Atlas.initial_uid("4,3")
	var at:=Vector2i(-1,-1)
	for r in w.resources.values():
		if r.kind!="seed" or r.stock<10:continue
		var q:Vector2i=w.pos(r.cell)
		if [q,q+Vector2i.RIGHT,q+Vector2i.DOWN,q+Vector2i.ONE].all(func(t):return w.inside(t) and w.walkable(t) and w.SpatialMotion.player_clear(w,t,t)):at=q;break
	check(at.x>=0,"native regional food site")
	if at.x<0:result();return
	var a:=rodent(w,at,"FEMALE");var b:=rodent(w,at+Vector2i.RIGHT,"MALE")
	check(not a.is_empty() and not b.is_empty(),"actual parents")
	if a.is_empty() or b.is_empty():result();return
	var p:=P.compile({"base":P.Capability.part_id("claw"),"carrier":"part_contact","mix":{"NORMAL":100},"formation":{"compression":100,"spin":100}})
	check(P.configure(w,a,p),"original custom recipe")
	if not a.has("skill_research"):result();return
	a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
	check(demonstrate(w,a,b,at,p,3) and a.skill_research.hits>=3 and P.equip(w,a,true),"parent earns recipe with three real paid attacks")
	if not a.skill_research.equipped:result();return
	check(w.RegionalGeneration.capacity_report(w,"RATTATA").room,"actual available birth capacity")
	var eggs:Array=[]
	for tries in range(6):
		if not w.Courtship.kanto_plan(w,a,b):break
		for step in range(24):
			w.minute+=5;w.Courtship.kanto_tick(w)
			for x in [a,b]:
				for j in range(500):
					if not x.has("rt_walk"):break
					w.Motor.advance_walk(w,x)
			if a.courtship.is_empty():break
		eggs=w.animals.values().filter(func(e):return e.is_egg and a.uid in e.parents and b.uid in e.parents)
		if not eggs.is_empty():break
		w.minute+=360
		for x in [a,b]:x.hunger=5.0;x.thirst=5.0;x.energy=98.0
	check(eggs.size()>=4 and eggs.size()<=8,"actual rodent clutch")
	var inherited:Array=eggs.filter(func(e):return e.has("inherited_recipes"))
	print("INHERITED_CLUTCH ",eggs.size()," predisposition=",inherited.size())
	check(not inherited.is_empty() and inherited.size()<=eggs.size(),"mastered parental recipe inherited probabilistically")
	if inherited.is_empty():result();return
	var c:Dictionary=inherited[0]
	check(c.is_egg and not c.has("skill_research") and c.inherited_recipes[0].parent==a.uid and P.same_recipe(c.inherited_recipes[0].recipe,p),"egg has provenance, no practice or mastery")
	var n=S.model("4,3")
	check(n.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"native snapshot retains inheritance")
	var forged:Dictionary=w.snapshot()
	forged.animals[c.uid].inherited_recipes[0].parent="forged"
	var bad=S.model("4,3")
	check(not bad.restore(forged),"forged unrelated genetic source refused")
	# Use actual biological hatch; no learned technique or training injection.
	for i in range(290):
		w.minute+=5;w.tick_animal(c)
		if not c.is_egg:break
	check(not c.is_egg,"actual one-day hatch")
	if c.is_egg:result();return
	check(not c.has("skill_research") and P.same_recipe(P.inherited_candidate(w,c),p),"newborn has compatible instinct but no mastery")
	# Equal-level, rested isolated combat fixture; actual attack costs and
	# hits must create the first practice receipt.
	w.individual.update_level(c,20)
	ready_pair(w,c,b,at)
	a.cell=w.xy(at+Vector2i(0,8));w.Motor.cancel_navigation(a)
	check(P.prepare_autonomous(w,c,b) and P.same_recipe(c.skill_research.recipe,p) and c.skill_research.hits==0 and not c.skill_research.equipped,"autonomous research selects inherited recipe, zero earned mastery")
	if not c.has("skill_research"):result();return
	check(demonstrate(w,c,b,at,p,1) and c.skill_research.hits>=1,"child earns first independent paid practice")
	check(not c.skill_research.equipped and c.skill_research.hits<P.MASTERY_HITS,"one hit cannot equip")
	var restored=S.model("4,3")
	check(restored.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"child real practice and genetic provenance survive reload")
	print("INHERITED_RECIPE_QA ",count-failed,"/",count," eggs=",eggs.size()," inherited=",inherited.size()," child_hits=",c.skill_research.hits)
	result()
