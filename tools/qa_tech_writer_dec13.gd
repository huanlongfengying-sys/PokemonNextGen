extends "res://tools/qa_material_technology_dec13.gd"
const X=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
func run():
 w=Session.create("0,0",600,0)
 if not ck(w!=null,"native source region"):done();return
 T.register(w,T.PLAYER,0);needs=S.fresh();gear=E.fresh()
 var found:=false
 for y in range(5,55):
  for x in range(5,55):
   var p:=Vector2i(x,y)
   if [p,p+Vector2i.RIGHT,p+Vector2i(2,0),p+Vector2i(3,0),p+Vector2i.DOWN,p+Vector2i(1,1),p+Vector2i(2,1),p+Vector2i(3,1)].all(func(q):return w.walkable(q) and w.resource_at(q)=="" and not w.animals.values().any(func(a):return w.distance(w.pos(a.cell),q)<2)):
    base=p;found=true;break
  if found:break
 if not ck(found,"actual connected building site"):done();return
 grant({"ECO_BUILD_BENCH":1,"ECO_BUILD_ELECTRONICS":1,"ECO_BUILD_GENERATOR":1,"ECO_BUILD_PC":1,"ECO_CHARCOAL":10})
 var parts:Dictionary={}
 for id in ["tm_blank","tm_blank","build_tm_writer","build_generator_components","build_pump_components","build_sensor_components","build_actuator_components","build_fan_components"]:
  for k in E.RECIPES[id]["in"]:parts[k]=int(parts.get(k,0))+int(E.RECIPES[id]["in"][k])
 grant(parts)
 var bench:=put("ECO_BUILD_BENCH")
 var electric:=place("ECO_BUILD_ELECTRONICS",base,base+Vector2i.DOWN)
 var generator:=place("ECO_BUILD_GENERATOR",base+Vector2i.RIGHT,base+Vector2i(1,1))
 if not ck(not bench.is_empty() and not electric.is_empty() and not generator.is_empty(),"real workstations"):done();return
 ck(B.texture(B.TYPES["ECO_BUILD_TM_WRITER"].art)!=null,"real donor machine sprite")
 ck(not E.complete(w,gear,needs,"build_tm_writer",false,T.PLAYER,base+Vector2i.DOWN,electric.id).ok,"unpowered electronics rejected")
 needs.energy=100.0;ck(B.operate(w,needs,generator,base+Vector2i(1,1),"fuel"),"finite fuel")
 w.minute+=60;B.power_hourly(w)
 for id in ["tm_blank","tm_blank","build_tm_writer","build_sensor_components","build_actuator_components"]:
  if not make(id,base+Vector2i.DOWN,electric.id):done();return
 for id in ["build_generator_components","build_pump_components","build_fan_components"]:
  if not make(id,bench.at,bench.r.id):done();return
 var writer:=place("ECO_BUILD_TM_WRITER",base+Vector2i(2,0),base+Vector2i(2,1))
 var pc:=place("ECO_BUILD_PC",base+Vector2i(3,0),base+Vector2i(3,1))
 if not ck(not writer.is_empty() and not pc.is_empty(),"real writer and PC"):done();return
 var uid:String=""
 for d in w.DIRS:
  var p:Vector2i=base+Vector2i(2,1)+d
  if not w.walkable(p):continue
  uid=w.spawn("PIKACHU",p,"FEMALE",false,[],true)
  if uid!="":break
 if not ck(uid!="","actual partner"):done();return
 var a:Dictionary=w.animals[uid];T.bind(w,a,T.PLAYER,"POKEBALL",false,false)
 var options:Array=T.writable_machines(w,a)
 if options.is_empty():
  var tutor:Array=w.individual.species(a).get("tutor_moves",[])
  var machine:String=""
  for id in w.individual.catalog.tables.items:
   var row:Dictionary=w.individual.catalog.tables.items[id]
   if row.get("move","") in tutor and int(row.get("field_use",0)) in [3,5] and not row.has("legacy_requirements"):
    machine=id;break
  if ck(machine!="","original compatible teaching item"):
   grant({machine:1});ck(T.use_party_item(w,T.PLAYER,uid,machine).ok,"actual partner learns original machine")
  options=T.writable_machines(w,a)
 if not ck(not options.is_empty(),"known move has imported original recording item"):done();return
 var item:String=options[0];var stock:=E.counts(w)
 ck(not B.operate(w,needs,writer,base+Vector2i(2,1),"service:"+item+":"+uid) and E.counts(w)==stock,"no unpowered writing")
 w.minute+=60;B.power_hourly(w)
 ck(B.power_active(w,writer) and B.power_active(w,pc),"powered writer and PC")
 ck(not B.operate(w,needs,writer,base+Vector2i(2,1),"service:POKEBALL:"+uid) and E.counts(w)==stock,"cannot create unrelated items")
 var energy:float=a.energy
 ck(B.operate(w,needs,writer,base+Vector2i(2,1),"service:"+item+":"+uid),"actual move recording "+item)
 var after:=E.counts(w)
 ck(int(after.get(item,0))==int(stock.get(item,0))+1 and int(after.get("ECO_TM_BLANK",0))==int(stock.get("ECO_TM_BLANK",0))-1 and a.energy<energy,"blank chip and partner energy consumed")
 ck(not B.operate(w,needs,writer,base+Vector2i(2,1),"service:"+item+":"+uid) and E.counts(w)==after,"one write per power cycle")
 # A boxed original and an active partner move via the exact same atomic
 # regional ownership transaction, without rewarding the boxed member.
 if not ck(T.recall(w,T.PLAYER,base+Vector2i(2,1),uid),"actual recall"):done();return
 ck(B.operate(w,needs,pc,base+Vector2i(3,1),"service:deposit:"+uid),"actual powered deposit")
 var other:String=""
 for d in w.DIRS:
  var p:Vector2i=base+Vector2i(2,1)+d
  if not w.walkable(p):continue
  other=w.spawn("PIKACHU",p,"MALE",false,[],true)
  if other!="":break
 if not ck(other!="","second actual actor"):done();return
 T.bind(w,w.animals[other],T.PLAYER,"POKEBALL",true,false)
 var boxed_id:int=a.personal_id;var travel:int=X.Partner.count(a,T.PLAYER,"travel")
 var d=Session.create("1,0",w.minute,0)
 if not ck(d!=null,"actual neighbor region"):done();return
 var entry:=Vector2i(-1,-1)
 for y in range(3,d.map_height-3):
  var p:=Vector2i(0,y)
  if d.walkable(p):entry=p;break
 if not ck(entry.x>=0,"legal adjacent entry"):done();return
 var tx:=X.prepare(w,d,"0,0","1,0","trainer","",entry,base+Vector2i(3,1))
 if not ck(tx.ok,"native atomic box transfer "+str(tx.get("reason",""))):done();return
 var src=tx.source;var dst=tx.destination
 ck(not src.animals.has(uid) and dst.animals.has(uid) and dst.animals[uid].personal_id==boxed_id and T.stored(dst.animals[uid]),"single boxed identity transferred")
 ck(uid not in T.team(dst,T.PLAYER) and uid in T.boxed(dst,T.PLAYER) and other in T.team(dst,T.PLAYER),"slots retain active/box membership")
 ck(X.Partner.count(dst.animals[uid],T.PLAYER,"travel")==travel,"boxed individual does not get travel reward")
 ck(dst.trainers[T.PLAYER]==w.trainers[T.PLAYER] and not src.trainers.has(T.PLAYER),"single original wallet and bag")
 var states:Dictionary={"0,0":src.snapshot(),"1,0":dst.snapshot()}
 var directory:=Session.identity_directory(states)
 ck(directory.get("ok",false) and Session.restore_native("0,0",states["0,0"],directory.known)!=null and Session.restore_native("1,0",states["1,0"],directory.known)!=null,"both original native regions reload")
 done()
