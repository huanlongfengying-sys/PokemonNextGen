extends "res://tools/qa_fieldwork_six_native_dec12.gd"
func run():
 var w:=S.create_at_epoch("7,5",0)
 if not ck(w!=null,"native region"):done();return
 var tree:Dictionary={}
 var stance:=Vector2i(-1,-1)
 for r in w.resources.values():
  if r.kind!="tree" or r.stock<12 or not r.occupants.is_empty() or r.has("nest"):continue
  var p:Vector2i=w.pos(r.cell)
  for d in w.DIRS:
   var q:=p+d
   if w.walkable(q) and w.SpatialMotion.player_clear(w,q,q):stance=q;tree=r;break
  if not tree.is_empty():break
 if not ck(not tree.is_empty(),"real nursery tree"):done();return
 var p:Vector2i=w.pos(tree.cell)
 var mom:String=w.spawn("PIDGEY",p+Vector2i.RIGHT,"FEMALE",false,[],true)
 var dad:String=w.spawn("PIDGEY",p+Vector2i.LEFT,"MALE",false,[],true)
 var egg:String=w.spawn("PIDGEY",p+Vector2i.DOWN,"MALE",true,[mom,dad],true)
 if not ck(not [mom,dad,egg].has(""),"native inherited egg"):done();return
 var a:Dictionary=w.animals[egg]
 var n:Dictionary=w.Nests.choose(w,tree,true)
 var required:int=w.Nests.required(a)
 if not ck(w.Nests.contribute(w,tree,n,required,0) and w.attach(a,tree.id),"actual nursery and egg attachment"):done();return
 n.egg=egg;n.slot=w.branch_slot(a)
 w.die(w.animals[mom],"fixture");w.die(w.animals[dad],"fixture")
 var storm:int=w.Climate.storm_minute(w)
 w.minute=storm
 if w.minute-int(n.last_work)<360:n.last_work=w.minute-360
 var prior:int=n.materials;var loss:int=w.totals.get("nest_leaf_decay",0)
 w.Nests.hourly(w)
 ck(n.materials==prior-1 and n.weather_damage==1 and w.totals.nest_leaf_decay==loss+1,"actual climate causes material loss")
 w.Nests.hourly(w)
 ck(n.materials==prior-1,"same hour cannot damage twice")
 ck(S.restore_native("7,5",w.snapshot())!=null,"damaged occupied nest native snapshot")
 var f=F.new();var leaves:int=tree.stock
 ck(w.Nests.contribute(w,tree,n,1,0,true) and tree.stock==leaves-1 and n.materials==prior and not n.has("weather_damage"),"same paid material transfer repairs occupied nest")
 ck(n.egg==egg and a.is_egg and a.stage_age==0,"repair never creates or accelerates egg")
 ck(S.restore_native("7,5",w.snapshot())!=null,"repaired occupied nest restores")
 done()

