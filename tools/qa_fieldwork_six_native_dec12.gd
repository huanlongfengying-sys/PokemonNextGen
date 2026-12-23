extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const F=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
var failed:Array=[]
var checks:=0
func ck(ok:bool,label:String)->bool:
 checks+=1;print("SIX ",label," ",ok)
 if not ok:failed.append(label)
 return ok
func _initialize():call_deferred("run")
func done():
 print("SIX_RESULT ",JSON.stringify({"checks":checks,"failures":failed}))
 quit(0 if failed.is_empty() else 1)
func row(f,w,at:Vector2i,k:String,id:String,who:String)->Dictionary:
 for r in f.scan(w,at,who):
  if r.kind==k and r.id==id:return r
 return {}
func run():
 var w:=S.create_at_epoch("7,5",0)
 if not ck(w!=null,"real model"):done();return
 var at:=Vector2i(-1,-1)
 for y in range(10,mini(80,w.map_height-10)):
  for x in range(10,mini(80,w.map_width-12)):
   var p:=Vector2i(x,y)
   if not [p,p+Vector2i.RIGHT*2,p+Vector2i.RIGHT*8,p+Vector2i.RIGHT*9,p+Vector2i.DOWN*8].all(func(q):return w.walkable(q) and w.resource_at(q)=="" and w.region_id(q)==w.region_id(p)):continue
   if w.animals.values().any(func(a):return w.distance(w.pos(a.cell),p)<12):continue
   at=p;break
  if at.x>=0:break
 if not ck(at.x>=0,"real open ground"):done();return
 var uid:String=w.spawn("HUMAN",at,"MALE",false,[],true)
 var mom:String=w.spawn("BUTTERFREE",at+Vector2i.RIGHT*9,"FEMALE",false,[],true)
 var dad:String=w.spawn("BUTTERFREE",at+Vector2i.DOWN*8,"MALE",false,[],true)
 var kid:String=w.spawn("CATERPIE",at+Vector2i.RIGHT*2,"MALE",true,[mom,dad],true)
 if not ck(not [uid,mom,dad,kid].has(""),"real egg and parents"):done();return
 var h:Dictionary=w.animals[uid];var a:Dictionary=w.animals[kid];var who:String=w.HumanNPC.owner(h)
 h.energy=100.0
 a.stage_age=w.Reproduction.incubation(a);a.age=a.stage_age;w.tick_animal(a)
 ck(not a.is_egg and a.parents==[mom,dad],"native hatching")
 w.motion_grid.clear()
 var f=F.new()
 var lead:=row(f,w,at,"stray",kid,who)
 ck(f.visible_stray(w,a,at) and not lead.is_empty(),"actual separated juvenile is a lead")
 w.animals[mom].cell=w.xy(at+Vector2i.RIGHT*3)
 ck(not f.visible_stray(w,a,at),"nearby living parent cancels stray")
 w.animals[mom].cell=w.xy(at+Vector2i.RIGHT*9)
 # Guard observation at a real standoff distance, never fake gratitude.
 var observer:Vector2i=at+Vector2i.RIGHT*8
 h.cell=w.xy(observer);h.erase("rt_position");w.motion_grid.clear()
 var view:Dictionary={"kind":"stray","id":kid,"p":w.pos(a.cell),"token":""}
 var r:Dictionary=f.perform(w,h,view)
 print("STRAY ",r)
 ck(r.ok and f.insight("nest")==1 and w.Trainer.relation(a,who).trust==0,"safe observation earns knowledge not automatic trust")
 # Strategic influence from two distinct real territorial withdrawals.
 var leader:String=w.spawn("ARBOK",at,"MALE",false,[],true)
 var x:String=w.spawn("PINSIR",at+Vector2i.RIGHT*2,"MALE",false,[],true)
 var y:String=w.spawn("SCYTHER",at+Vector2i.DOWN*8,"MALE",false,[],true)
 if not ck(not [leader,x,y].has(""),"real territorial subjects"):done();return
 var boss:Dictionary=w.animals[leader];var left:Dictionary=w.animals[x];var right:Dictionary=w.animals[y]
 boss.ecology_home=w.xy(at);boss.nature="BRAVE";boss.energy=100.0;w.individual.update_level(boss,60);boss.hp=w.Vitals.maximum(boss)
 w.Competition.yield_to(w,left,boss,{"kind":"territory","resource":"","center":w.xy(at)})
 ck(not w.Tribes.Strategy.influence(w,boss).active,"one withdrawal insufficient")
 w.minute+=720
 w.Competition.yield_to(w,right,boss,{"kind":"territory","resource":"","center":w.xy(at+Vector2i.DOWN*8)})
 ck(w.Tribes.Strategy.influence(w,boss).active,"distinct native territorial withdrawals qualify influence")
 h.cell=w.xy(at+Vector2i.RIGHT*8);h.erase("rt_position");w.motion_grid.clear()
 var bossrow:=row(f,w,w.pos(h.cell),"overlord",leader,who)
 ck(not bossrow.is_empty(),"real influence produces overlord lead")
 if not bossrow.is_empty():
  ck(f.perform(w,h,bossrow).ok,"distant overlord observation")
 h.cell=w.xy(at+Vector2i.LEFT*2);h.erase("rt_position");w.motion_grid.clear();h.energy=100.0
 var challenge:Dictionary={"kind":"challenge","id":leader,"p":at,"token":""}
 var fight:Dictionary=f.perform(w,h,challenge)
 ck(fight.ok and w.duel_of(leader)!="" and w.duel_of(uid)==w.duel_of(leader),"explicit challenge starts real combat")
 # Separate weather fixture: actual atlas rainy/storm day and an
 # exposed insect with controlled body temperature, not invented storm.
 var w2:=S.create_at_epoch("7,5",0)
 var storm:=w2.Climate.storm_minute(w2)
 if not ck(storm>=0,"native scheduled storm"):done();return
 w2.minute=storm
 var tree:Dictionary={}
 var spot:=Vector2i(-1,-1)
 for t in w2.resources.values():
  if t.kind!="tree" or t.stock<=0 or not t.occupants.is_empty():continue
  var p:Vector2i=w2.pos(t.cell)
  for d in w2.DIRS:
   var q:Vector2i=p+d*2
   if not w2.inside(q) or not w2.walkable(q) or w2.resource_at(q)!="" or w2.region_id(q)!=w2.region_id(p):continue
   if not w2.walkable(q-d) or not w2.SpatialMotion.player_clear(w2,q,q):continue
   spot=q;tree=t;break
  if spot.x>=0:break
 if not ck(spot.x>=0,"actual local refuge tree"):done();return
 var cold:String=w2.spawn("CATERPIE",spot,"MALE",false,[],true)
 if not ck(cold!="","actual exposed insect"):done();return
 var c:Dictionary=w2.animals[cold]
 c.body_temperature=0.0;c.energy=100.0;c.hunger=30.0;c.thirst=20.0;c.personal_id=posmod(int(w2.minute/5),12)
 w2.motion_grid.clear();w2.motion_index_cache={}
 ck(w2.Entities.Thermal.weather_risk(w2,c),"real storm and measured thermal deviation")
 var moved:bool=w2.Entities.Thermal.weather_escape(w2,c)
 ck(moved and (c.has("rt_walk") or c.has("rt_space") or c.attached!=""),"native weather refuge admitted")
 var events:Array=w2.recent_events("weather_escape_started")
 if not ck(not events.is_empty(),"receipt only after actual path admission"):done();return
 var e:Dictionary=events.back()
 var f2=F.new()
 ck(f2.event_live(w2,"weather_escape",c,e,spot),"live weather escape proof")
 # Use native physical motion and final arrival, never teleport to tree.
 for i in range(900):
  if c.attached==e.data.resource:break
  if c.has("rt_walk"):w2.Motor.advance_walk(w2,c)
  elif c.has("rt_space"):w2.Motor.advance_space(w2,c)
  else:break
 print("REFUGE ",c.attached," ",c.get("rt_space",{})," ",w2.pos(c.cell)," ",e.data)
 ck(c.attached==e.data.resource,"actual refuge route attaches to refuge")
 done()

