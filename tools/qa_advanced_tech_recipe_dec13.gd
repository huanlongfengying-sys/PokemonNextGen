extends "res://tools/qa_material_technology_dec13.gd"
const Macro=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
func run():
 w=Session.create("0,0",600,0)
 if not ck(w!=null,"native region"):done();return
 T.register(w,T.PLAYER,0);needs=S.fresh();gear=E.fresh()
 var found:=false
 for y in range(5,55):
  for x in range(5,55):
   var p:=Vector2i(x,y)
   if [p,p+Vector2i.RIGHT,p+Vector2i(2,0),p+Vector2i.DOWN,p+Vector2i(1,1),p+Vector2i(2,1)].all(func(q):return w.walkable(q) and w.resource_at(q)=="" and not w.animals.values().any(func(a):return w.distance(w.pos(a.cell),q)<2)):
    base=p;found=true;break
  if found:break
 if not ck(found,"native clear site"):done();return
 var keys:Array=["build_ball_press","build_research_lab","build_radio","build_teleporter"]
 var parts:Dictionary={"ECO_BUILD_ELECTRONICS":1,"ECO_BUILD_GENERATOR":1,"ECO_CHARCOAL":10,"REDAPRICORN":2,"ECO_RAW_METAL":2}
 for key in keys:
  for id in E.RECIPES[key]["in"]:parts[id]=int(parts.get(id,0))+int(E.RECIPES[key]["in"][id])
 grant(parts)
 var station:=place("ECO_BUILD_ELECTRONICS",base,base+Vector2i.DOWN)
 var generator:=place("ECO_BUILD_GENERATOR",base+Vector2i.RIGHT,base+Vector2i(1,1))
 if not ck(not station.is_empty() and not generator.is_empty(),"real powered assembly site"):done();return
 needs.energy=100.0;ck(B.operate(w,needs,generator,base+Vector2i(1,1),"fuel"),"finite fuel")
 w.minute+=60;B.power_hourly(w)
 for key in keys:
  if not make(key,base+Vector2i.DOWN,station.id):done();return
 var press:=place("ECO_BUILD_BALL_PRESS",base+Vector2i(2,0),base+Vector2i(2,1))
 if not ck(not press.is_empty(),"real crafted ball press"):done();return
 for id in ["REDAPRICORN","ECO_RAW_METAL"]:ck(B.transfer(w,press,base+Vector2i(2,1),id,2,true),"finite deposit "+id)
 var snap:Dictionary=w.snapshot()
 var ledger=Macro.Ledger.new(snap,"0,0");ledger.load_identity()
 ledger.minute+=60
 B.facility_hourly(ledger)
 var b:Dictionary=ledger.resources[press.id].building
 ck(b.storage.get("POKEBALL",0)==1 and b.storage.get("REDAPRICORN",0)==1 and b.storage.get("ECO_RAW_METAL",0)==1,"actual dormant ledger manufactures one ball")
 B.facility_hourly(ledger)
 ck(b.storage.get("POKEBALL",0)==1,"dormant replay does not duplicate")
 # The snapshot dictionaries are the native ledger's canonical owners.
 snap.minute=ledger.minute
 ck(Session.restore_native("0,0",snap)!=null,"dormant production native reload")
 done()
