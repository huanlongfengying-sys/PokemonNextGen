extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
var checks:=0
var failed:Array=[]
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failed.append(label)
	print("SURVIVAL_OWNER ","PASS " if ok else "FAIL ",label)
func run()->void:
	var w=S.model("4,3");w.setup(int(S.Atlas.tile("4,3").seed));w.next_uid=S.Atlas.initial_uid("4,3");w.minute=480
	var site:=Vector2i(-1,-1)
	var probe:Dictionary={"uid":"qa_hunter","species_id":"GROWLITHE","is_egg":false,"size_value":0.5,"attached":""}
	for y in range(4,70):
		for x in range(4,120):
			var q:=Vector2i(x,y)
			if range(8).all(func(i):return w.walkable(q+Vector2i(i,0)) and w.SpatialMotion.landing_clear(w,probe,q+Vector2i(i,0))):site=q;break
		if site.x>=0:break
	ck(site.x>=0,"actual clear regional terrain")
	if site.x<0:quit(1);return
	var uid:String=w.spawn("GROWLITHE",site,"MALE",false,[],false)
	ck(uid!="","native predator body")
	if uid=="":quit(1);return
	var a:Dictionary=w.animals[uid]
	var spacing:int=w.Combat.spacing(a,{"species_id":"RATTATA","size_value":0.5,"is_egg":false},Vector2i.RIGHT)
	var vid:String=w.spawn("RATTATA",site+Vector2i.RIGHT*spacing,"FEMALE",false,[],false)
	ck(vid!="","native prey body")
	if vid=="":quit(1);return
	var b:Dictionary=w.animals[vid]
	# Controlled initial physiology; the actual production AI, motor, combat,
	# damage, KO, death and digestion all retain their normal owners.
	w.individual.update_level(a,80);w.individual.update_level(b,5)
	a.hp=ceili(w.Vitals.maximum(a)*0.40);a.hp_residual=0.0;a.hunger=96.0;a.thirst=5.0;a.energy=95.0;a.activity="rest"
	b.hp=w.Vitals.maximum(b);b.hp_residual=0.0;b.hunger=10.0;b.thirst=5.0;b.energy=80.0;b.activity="rest"
	ck(w.Vitals.percent(a)<50 and w.Birds.hunt_ready(w,a) and w.Birds.contact_ready(w,a),"hungry injured predator can evaluate profitable prey")
	var before:float=a.hunger;var actual_hp:int=b.hp;var stock:int=w.totals.get("meat_eaten_g",0)
	var value:Dictionary=w.Birds.hunt_value(w,a,b,w.Birds.hunt_steps(w,a,b,w.Birds.hunt_reach(w,a)))
	ck(not value.is_empty() and value.viable,"risk and actual nutritional return permit manageable prey")
	print("SURVIVAL_OWNER_ESTIMATE ",value," cells=",a.cell," / ",b.cell," hp=",a.hp," / ",b.hp)
	ck(w.FoodSearch.nutrition_job(w,a) and a.get("bird_hunt",{}).get("prey","")==vid,"ordinary survival decision selects real prey")
	var contact:=false;var damage:=false;var fed:=false
	var last_minute:int=-1
	for i in range(11520):
		w.advance_realtime(w.Motor.DT)
		if w.events.any(func(e):return e.kind=="hunt_contact_started" and e.uid==uid):contact=true
		if b.hp<actual_hp:damage=true
		if int(w.totals.get("meat_eaten_g",0))>stock and a.hunger<before:fed=true;break
		if not b.alive and w.minute!=last_minute:
			last_minute=w.minute
			print("CARCASS_DIAG minute=",w.minute," hunter=",w.Motor.point3(w,a)," prey=",w.Motor.point3(w,b)," grounded=",w.Defense.grounded(a)," energy=",a.energy," hp=",a.hp," hunger=",a.hunger," job=",a.get("rt_walk",a.get("rt_space",{}))," target=",a.target," activity=",a.activity," meat=",b.get("meat",{}))
		if not a.alive:break
	ck(contact,"ordinary hunt reaches actual combat admission below former HP gate")
	ck(damage,"native combat inflicts real paid damage")
	ck(fed and not b.alive and b.has("meat"),"native kill and actual meat debit restore hunger")
	ck(w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute),"meat conservation after complete survival chain")
	var copy=S.model("4,3")
	ck(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"full native state restores after survival chain")
	print("SURVIVAL_OWNER_RESULT ",checks," failed=",failed," minute=",w.minute," hunter_hunger=",a.hunger," prey_alive=",b.alive," events=",w.events.filter(func(e):return e.uid==uid and e.kind in ["hunt_started","hunt_ended","hunt_contact_started","meat_eaten"]))
	quit(0 if failed.is_empty() else 1)
