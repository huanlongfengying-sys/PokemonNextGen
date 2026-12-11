extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const P=preload("res://runtime/ecology/ecology_perception.gd")
var checks:=0
var failures:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
	checks+=1
	if not ok:failures.append(label)
	print("SENSE ","PASS " if ok else "FAIL ",label)
func run():
	var w:=S.model("4,3");w.setup(int(S.Atlas.tile("4,3").seed));w.next_uid=S.Atlas.initial_uid("4,3");w.minute=720
	var all_ok:=true
	for id in w.Profiles.FAMILY:
		var c:=P.channels({"species_id":id})
		all_ok=all_ok and c.vision>0 and c.hearing>0 and c.scent>=0
	ck(all_ok and w.Profiles.FAMILY.size()==151,"151 species receive shared defaults")
	ck(P.channels({"species_id":"PIDGEY"}).vision>P.channels({"species_id":"CATERPIE"}).vision,"raptor visual specialization")
	ck(P.channels({"species_id":"GROWLITHE"}).scent>P.channels({"species_id":"CHARMANDER"}).scent,"canine scent specialization")
	ck(P.channels({"species_id":"ZUBAT"}).echo>0 and P.channels({"species_id":"CATERPIE"}).echo==0,"echo capability not universal")
	ck(P.channels({"species_id":"HORSEA"}).scent==0,"underwater actor cannot use terrestrial scent")
	ck(P.channels({"species_id":"ABRA"}).psychic>0 and P.channels({"species_id":"EKANS"}).thermal>0,"special sensory channels")
	var p:=Vector2i(-1,-1)
	var probe:Dictionary={"uid":"qa_sense","species_id":"GROWLITHE","is_egg":false,"size_value":0.0,"attached":"","alive":true}
	for y in range(10,100):
		for x in range(10,100):
			var q:=Vector2i(x,y)
			if w.walkable(q) and w.walkable(q+Vector2i(5,0)) and w.SpatialMotion.landing_clear(w,probe,q) and w.SpatialMotion.landing_clear(w,probe,q+Vector2i(5,0)) and w.route(q,q+Vector2i(5,0)).size()==5:p=q;break
		if p.x>=0:break
	ck(p.x>=0,"real traversable sensory fixture")
	if p.x<0:quit(1);return
	var ai:String=w.spawn("GROWLITHE",p,"MALE",false,[],true)
	var bi:String=w.spawn("CATERPIE",p+Vector2i(5,0),"FEMALE",false,[],true)
	ck(ai!="" and bi!="","native hunter and prey")
	if ai=="" or bi=="":quit(1);return
	var a:Dictionary=w.animals[ai];var b:Dictionary=w.animals[bi]
	a.energy=95.0;a.sleep_pressure=0.0;a.hunger=90.0;a.thirst=5.0
	var healthy:=P.range_px(w,a)
	var mature:Dictionary=a.duplicate(true);mature.level=100;mature.iv.SPECIAL_DEFENSE=31;mature.birth_aptitude.reaction=100
	ck(P.range_px(w,mature)>healthy,"level IV and aptitude affect usable range")
	var tired:Dictionary=a.duplicate(true);tired.energy=10.0;tired.sleep_pressure=100.0;tired.impact_pain=60.0
	ck(P.range_px(w,tired)<healthy,"fatigue and injury reduce range")
	var learned:Dictionary=a.duplicate(true);learned.contest.smart=255;learned.practice_minutes.observe=600
	ck(P.recognition(learned)>P.recognition(a),"smart and actual practice improve interpretation")
	var clues:=P.scent_clues(w,a)
	ck(not clues.is_empty() and not w.pos(b.cell) in clues,"real scent supplies a direction not exact hidden target")
	var before:Dictionary=a.duplicate(true)
	ck(P.scent_clues(w,a)==clues and a==before,"query is read-only and deterministic")
	ck(not P.direct(w,a,b,32.0),"explicit range and no distant hit admission")
	var old:float=a.hunger;a.energy=25.0;a.activity="rest"
	ck(w.FoodSearch.travel_radius(w,a)==0 and w.FoodSearch.recover_budget(w,a) and a.energy>25.0 and a.hunger==old,"hungry hunter recovers rather than spending contact reserve")
	var copy:=S.model("4,3")
	ck(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"native state reload without new attribute ledger")
	print("SENSE_RESULT ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
