extends "res://tools/qa_fieldwork_six_native_dec12.gd"
func run():
 var w:=S.create_at_epoch("7,5",0)
 if not ck(w!=null,"native region"):done();return
 var at:=Vector2i(-1,-1)
 for y in range(12,75):
  for x in range(12,75):
   var p:=Vector2i(x,y)
   if not [p,p+Vector2i.RIGHT,p+Vector2i.DOWN*2,p+Vector2i.LEFT*3,p+Vector2i.RIGHT*12].all(func(q):return w.walkable(q) and w.resource_at(q)=="" and w.region_id(q)==w.region_id(p)):continue
   if w.animals.values().any(func(a):return w.distance(w.pos(a.cell),p)<12):continue
   at=p;break
  if at.x>=0:break
 if not ck(at.x>=0,"clear witnessed death site"):done();return
 var hid:String=w.spawn("HUMAN",at+Vector2i.RIGHT,"MALE",false,[],true)
 var mom:String=w.spawn("RATTATA",at+Vector2i.DOWN*2,"FEMALE",false,[],true)
 var dad:String=w.spawn("RATTATA",at+Vector2i.RIGHT*12,"MALE",false,[],true)
 var unrelated:String=w.spawn("RATTATA",at+Vector2i.LEFT*3,"MALE",false,[],true)
 var child:String=w.spawn("RATTATA",at,"MALE",false,[mom,dad],true)
 var egg:String=w.spawn("RATTATA",at+Vector2i.UP*2,"FEMALE",true,[mom,dad],true)
 if not ck(not [hid,mom,dad,unrelated,child,egg].has(""),"real inherited egg and kin"):done();return
 var h:Dictionary=w.animals[hid];var a:Dictionary=w.animals[child];var m:Dictionary=w.animals[mom];var f=F.new()
 var e:Dictionary=w.animals[egg];var who:String=w.HumanNPC.owner(h)
 ck(not f.exposed_egg(w,e),"live parents prevent abandoned egg lead")
 w.motion_grid.clear();w.motion_index_cache={}
 ck(w.Defense.human_visible(w,m,h),"actual mother sees attacker")
 ck(w.hit(h,a,int(a.hp),true,{"hostile":true}),"actual lethal contact")
 ck(not a.alive and w.Relations.interaction_record(m,who,w.minute).get("data",{}).get("reason")=="kin_killed","witnessing parent remembers real kin death")
 ck(w.Relations.interaction_record(w.animals[dad],who,w.minute).is_empty(),"distant parent no telepathy")
 ck(w.Relations.interaction_record(w.animals[unrelated],who,w.minute).is_empty(),"unrelated witness no family vendetta")
 w.die(m,"fixture");w.die(w.animals[dad],"fixture")
 ck(f.exposed_egg(w,e),"only confirmed loss of both living parents")
 var p:Vector2i=w.pos(e.cell);var lead:Dictionary={}
 for d in w.DIRS:
  var q:=p+d
  if not w.walkable(q) or not w.SpatialMotion.player_clear(w,q,q):continue
  h.cell=w.xy(q);h.erase("rt_position");w.motion_grid.clear();w.motion_index_cache={}
  lead=row(f,w,q,"exposed_egg",egg,who)
  if not lead.is_empty():break
 ck(not lead.is_empty(),"actual orphan egg is visible without revealing genotype")
 if not lead.is_empty():
  h.energy=100.0;var before:int=e.stage_age;var iv:Dictionary=e.iv.duplicate(true)
  var r:Dictionary=f.perform(w,h,lead)
  ck(r.ok and e.stage_age==before and e.iv==iv and e.is_egg,"egg observation preserves inheritance and incubation")
 # Controlled rare colour, reveal only on actual hatch.
 h.cell=w.xy(at+Vector2i.RIGHT*4);h.erase("rt_position");w.motion_grid.clear();w.motion_index_cache={}
 e.shiny=true
 e.stage_age=w.Reproduction.incubation(e)-5;e.age=e.stage_age
 print("EGG_SPACE ",w.SpatialMotion.stage_clear(w,e,e.species_id,false)," ",e.cell," ",e.get("size_value")," ",h.cell)
 w.tick_animal(e)
 ck(not e.is_egg and w.recent_events("hatch").any(func(row):return row.uid==egg),"native hatch occurs at actual incubation time")
 ck(f.exposed_egg(w,e)==false,"stale egg action refused")
 var visible:=false
 for d in w.DIRS:
  var q:=p+d*2
  if w.walkable(q) and not row(f,w,q,"rare_hatch",egg,who).is_empty():visible=true;break
 ck(visible,"shiny hatch now discoverable")
 ck(S.restore_native("7,5",w.snapshot())!=null,"kin loss and actual hatch restore")
 done()

