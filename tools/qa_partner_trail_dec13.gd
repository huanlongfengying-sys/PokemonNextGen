extends "res://tools/qa_fieldwork_six_native_dec12.gd"
func run():
 var w:=S.create_at_epoch("7,5",0)
 if not ck(w!=null,"native region"):done();return
 var at:=Vector2i(-1,-1)
 for y in range(10,mini(75,w.map_height-10)):
  for x in range(10,mini(75,w.map_width-12)):
   var p:=Vector2i(x,y)
   if not [p,p+Vector2i.RIGHT*2,p+Vector2i.RIGHT*4,p+Vector2i.RIGHT*6].all(func(q):return w.walkable(q) and w.resource_at(q)==""):continue
   if w.animals.values().any(func(a):return w.distance(w.pos(a.cell),p)<12):continue
   at=p;break
  if at.x>=0:break
 if not ck(at.x>=0,"fixture clear terrain"):done();return
 var uid:String=w.spawn("CATERPIE",at+Vector2i.RIGHT*2,"FEMALE",false,[],true)
 if not ck(uid!="","fixture native species"):done();return
 var a:Dictionary=w.animals[uid];a.size_value=0.005
 var f=F.new();var who:String=w.Trainer.PLAYER
 var lead:=row(f,w,at,"talented",uid,who)
 if not ck(not lead.is_empty(),"actual visible rare appearance"):done();return
 f.remember_sighting(w,lead)
 var original:Vector2i=lead.p
 var p:=at+Vector2i.RIGHT*4
 var far:=Vector2i(-1,-1)
 for y in range(2,w.map_height-2):
  for x in range(2,w.map_width-2):
   var q:=Vector2i(x,y)
   if w.distance(q,at)>30 and w.walkable(q) and w.SpatialMotion.landing_clear(w,a,q):far=q;break
  if far.x>=0:break
 if not ck(far.x>=0,"fixture distant legal site"):done();return
 # Controlled position change isolates the visibility contract, not a natural encounter.
 a.cell=w.xy(far);a.erase("rt_position");w.motion_grid.clear();w.motion_index_cache={}
 w.minute+=5
 var stale:Dictionary=f.pursuit_row(w,at,who)
 ck(stale.get("stale",false) and stale.p==original and stale.p!=far,"loss of sight preserves only last known point")
 var rid:="qa:rare_footprint"
 w.add_resource(rid,"mud",p,10);w.resources[rid].environment={}
 # Record contact at this exact substrate, then move the fixture away again.
 a.cell=w.xy(p);a.direction=6;w.Entities.Thermal.track(w,a,w.resources[rid]);a.cell=w.xy(far)
 w.motion_grid.clear();w.motion_index_cache={}
 var trace:Dictionary=w.resources[rid].environment.track
 ck(trace.get("size_mark","")=="small" and w.Entities.Thermal.track_valid(w,w.resources[rid],w.minute),"actual footprint size mark and schema")
 var follow:Dictionary=f.pursuit_row(w,at,who)
 print("FOLLOW ",JSON.stringify(follow))
 ck(follow.get("stale",false) and follow.p==p and follow.p!=far,"visible footprint advances stale position, not hidden body")
 w.minute+=31
 ck(f.pursuit_row(w,at,who).is_empty(),"bounded clue expiry")
 ck(f.state.practice==[0,0,0],"following cannot award discovery XP")
 done()
