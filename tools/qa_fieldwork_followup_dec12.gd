extends SceneTree
# Small contract fixture: real fieldwork and nest transactions, controlled
# observations instead of loading a second entire region on a busy machine.
const F=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
const N=preload("res://runtime/ecology/ecology_nests.gd")
class DefenseStub:
	const HUMAN_SIGHT=8
	func grounded(a):return not a.get("air",false)
	func human_reaction(_w,_a,_h):return {}
	func human_contact_allowed(_w,a,_who,_at):return a.get("permit",false)
class VitalsStub:
	func percent(a):return a.get("hp",100)
class TrainerStub:
	func physical_contact(_w,_at,a,_radius):return a.get("visible",true)
	func orphan_egg(_w,a):return a.get("orphan",false)
class ProfilesStub:
	func name_of(k):return k
class WorldFixture extends RefCounted:
	var Defense=DefenseStub.new()
	var Vitals=VitalsStub.new()
	var Trainer=TrainerStub.new()
	var Profiles=ProfilesStub.new()
	var Nests=N
	var minute=100
	var animals={}
	var tribes={}
	var events=[]
	var motion_grid={}
	var totals={}
	func pos(a):return Vector2i(a[0],a[1])
	func distance(a,b):return absi(a.x-b.x)+absi(a.y-b.y)
	func region_id(_p):return "local"
	func recent_events(k):return events.filter(func(e):return e.kind==k)
	func event(k,uid,data):events.append({"kind":k,"uid":uid,"minute":minute,"data":data})
var failed=[]
var checks=0
func ck(ok,label):
	checks+=1
	print("FOLLOWUP ",label," ",ok)
	if not ok:failed.append(label)
func body(uid:String,cell:Array)->Dictionary:
	return {"uid":uid,"cell":cell,"alive":true,"hp":100,"is_egg":false,"species_id":"PIDGEY","custody":"wild"}
func _initialize():call_deferred("run")
func run():
	var w=WorldFixture.new()
	var f=F.new()
	var hero={"uid":"hero","species_id":"HUMAN"}
	var a=body("bird",[5,0])
	var p=body("parent",[6,0])
	w.animals={a.uid:a,p.uid:p}
	a.hp=40
	w.event("bird_emergency_landed",a.uid,{"cell":a.cell,"knockout":false})
	var best={}
	f.scan_events(w,Vector2i.ZERO,18,best)
	ck(best.has("forced_landing"),"injured grounded bird is visible lead")
	if best.has("forced_landing"):
		var outcome=f.witness({"w":w,"row":best.forced_landing,"target":a,"at":Vector2i.ZERO,"hero":hero})
		ck(outcome.ok and outcome.next.kind=="aid" and outcome.next.id==a.uid,"same animal becomes aid lead")
		a.hp=100
		ck(not f.witness({"w":w,"row":best.forced_landing,"target":a,"at":Vector2i.ZERO,"hero":hero}).ok,"recovered bird cancels stale lead")
	a.bird_home="tree:1"
	a.bird_fledge={"phase":"follow","parent":p.uid}
	w.event("chick_first_flight",a.uid,{"tree":a.bird_home})
	best={}
	f.scan_events(w,Vector2i.ZERO,18,best)
	ck(best.has("first_flight"),"active first flight")
	if best.has("first_flight"):
		var c={"w":w,"row":best.first_flight,"target":a,"at":Vector2i.ZERO,"hero":hero}
		ck(f.witness(c).next.id==p.uid,"visible parent becomes followup")
		p.visible=false
		ck(f.witness(c).next.is_empty(),"hidden parent not revealed")
		a.erase("bird_fledge")
		ck(not f.witness(c).ok,"finished training cancels lead")
	p.visible=true
	w.tribes={"old":{"members":{p.uid:0,"old2":0},"leader":p.uid},"new":{"members":{a.uid:0,"new2":0}}}
	w.event("tribe_split",a.uid,{"tribe":"old","new_tribe":"new","members":[a.uid,"new2"]})
	best={}
	f.scan_events(w,Vector2i.ZERO,18,best)
	ck(best.has("fission"),"two existing factions generate lead")
	if best.has("fission"):
		var c={"w":w,"row":best.fission,"target":a,"at":Vector2i.ZERO,"hero":hero}
		ck(f.witness(c).next.id==p.uid,"visible original leader becomes followup")
		w.tribes.erase("new")
		ck(not f.witness(c).ok,"dissolved faction cancels lead")
	var egg=body("egg",[1,0])
	egg.is_egg=true;egg.parents=[p.uid];egg.attached="tree:1"
	w.animals[egg.uid]=egg
	var nest={"id":"nest:1","egg":egg.uid,"materials":N.required(egg)-1,"weather_damage":1,"legacy":false}
	var tree={"id":egg.attached,"kind":"tree","stock":10,"environment":{"products":{"branch":2}},"nest":nest}
	var c={"w":w,"hero":hero,"trainer":"npc:1","at":Vector2i.ZERO,"target":tree,"row":{"kind":"storm_nursery","id":tree.id,"token":nest.id}}
	f.state.recent[f.key({"kind":"nest","id":tree.id,"token":nest.id},w)]=w.minute+1440
	ck(not f.cooling(w,c.row),"new storm damage bypasses ordinary nest observation cooldown")
	ck(not f.work_nest(c).ok and nest.weather_damage==1 and tree.environment.products.branch==2,"stranger cannot repair occupied nest")
	p.permit=true
	var out=f.work_nest(c)
	ck(out.ok and out.rep==1 and nest.materials==N.required(egg) and not nest.has("weather_damage"),"native nest maintenance repairs actual material damage")
	ck(tree.environment.products.branch==1 and tree.stock==10 and egg.is_egg and nest.egg==egg.uid,"debits original branch and preserves original egg")
	ck(not f.work_nest(c).ok and tree.environment.products.branch==1,"stale repair cannot debit twice")
	w.minute+=1000
	best={}
	f.scan_events(w,Vector2i.ZERO,18,best)
	ck(not best.has("forced_landing") and not best.has("first_flight") and not best.has("fission"),"expired events disappear")
	print("FOLLOWUP_RESULT ",JSON.stringify({"checks":checks,"failures":failed}))
	quit(0 if failed.is_empty() else 1)
