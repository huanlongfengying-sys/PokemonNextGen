extends "res://tools/qa_formal_wild_end.gd"
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const M=preload("res://runtime/ecology/ecology_kanto_migration.gd")
func run()->void:
	var w=S.model("4,3")
	w.setup(int(S.Atlas.tile("4,3").seed))
	w.next_uid=S.Atlas.initial_uid("4,3")
	w.minute=480
	w.staggered_ticklist_enabled=false
	var at:=Vector2i(-1,-1)
	var probe:Dictionary={"uid":"qa_migrant","species_id":"CHARMANDER","is_egg":false,"size_value":0.5,"attached":""}
	for y in range(8,135):
		var q:=Vector2i(4,y)
		if range(5).all(func(i):return w.walkable(Vector2i(i,y)) and w.SpatialMotion.landing_clear(w,probe,Vector2i(i,y))):
			at=q;break
	check(at.x>=0,"actual clear map edge")
	if at.x<0:result();return
	var uid:String=w.spawn("CHARMANDER",at,"MALE",false,[],true)
	check(uid!="","native migrant")
	if uid=="":result();return
	var a:Dictionary=w.animals[uid]
	a.hunger=80.0;a.thirst=5.0;a.energy=95.0;a.activity="rest"
	a.forage_search={"history":[[4,2],[5,2],[6,2]]}
	check(M.tick(w,a) and a.has("region_journey"),"shortage produces native migration")
	if not a.has("region_journey"):result();return
	var goal:Vector2i=w.pos(a.region_journey.goal)
	for i in range(480):
		w.advance_realtime(w.Motor.DT)
		if M.ready(w,a):break
	check(M.ready(w,a) and w.pos(a.cell)==goal and w.pos(a.cell)!=at,"real continuous travel to physical departure")
	check(a.energy<95.0,"departure pays motion energy")
	var arrived:=M.ready(w,a)
	if not arrived:result();return
	var prey:Dictionary={}
	for d in w.DIRS:
		var q:Vector2i=goal+d
		if not w.walkable(q) or not w.Habitat.sight_clear(w,w.Motor.point3(w,a),Vector3(q.x*32,q.y*32,0)):continue
		var b:String=w.spawn("CATERPIE",q,"FEMALE",false,[],true)
		if b!="":
			prey=w.animals[b];break
	check(not prey.is_empty(),"controlled nearby native food source")
	if prey.is_empty():result();return
	w.die(prey,"age")
	var before:float=a.hunger
	var m:int=prey.meat.initial_g
	check(M.tick(w,a) and not a.has("region_journey"),"real food availability cancels waiting departure")
	check(a.hunger<before and prey.meat.eaten_g>0 and prey.meat.eaten_g<=m,"actual local meat debit prevents unnecessary crossing")
	check(w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute),"physical meat ledger conserved")
	var copy=S.model("4,3")
	check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"post-reconsideration state restores")
	print("MIGRATION_FOOD_QA goal=",goal," hunger_before=",before," hunger_after=",a.hunger," grams=",prey.meat.eaten_g)
	result()
