extends "res://tools/qa_fieldwork_six_native_dec12.gd"
const MaterialContact=preload("res://runtime/ecology/ecology_skill_material.gd")
const A=preload("res://runtime/ecology/ecology_ambient_transport.gd")
func run():
 var w:=S.create_at_epoch("7,5",0)
 if not ck(w!=null,"native region"):done();return
 var source:Dictionary={};var neighbor:Dictionary={}
 for r in w.resources.values():
  if r.kind not in ["grass","shrub","flower","tree"] or int(r.stock)<20 or r.get("environment",{}).get("health",0)<=10:continue
  var p:Vector2i=w.pos(r.cell)
  for d in w.DIRS:
   var q:Vector2i=p+d
   var other:Dictionary=w.resources.get(w.resource_at(q),{})
   if other.get("kind") not in ["grass","shrub","flower","tree"] or int(other.stock)<12 or other.get("environment",{}).get("health",0)<=10:continue
   source=r;neighbor=other;break
  if not source.is_empty():break
 if not ck(not source.is_empty(),"adjacent native fuel stocks"):done();return
 var p:Vector2i=w.pos(source.cell);var q:Vector2i=w.pos(neighbor.cell)
 var dry_day:=-1
 for day in range(1,120):
  if w.Climate.daily(w,day*1440).weather=="clear":dry_day=day*1440+720;break
 if not ck(dry_day>=0,"actual dry weather day"):done();return
 w.minute=dry_day
 w.Entities.soil_at(w,p).moisture=10;w.Entities.soil_at(w,q).moisture=10
 var initial:int=source.stock;var neighbor_stock:int=neighbor.stock
 var loss_key:String=A.FUEL_LOSSES[source.kind]
 var before_loss:int=w.totals.get(loss_key,0)
 # Controlled contact at the actual material settlement boundary. The
 # paid carrier proof remains covered by the separate native combat suite.
 var contact:=MaterialContact.apply_effect(w,{"kind":"scorch","resource":source.id,"cell":source.cell.duplicate(),"energy":720})
 ck(not contact.is_empty() and source.stock<initial and A.amount(w,p,"heat")>0,"actual material contact consumes fuel")
 ck(int(w.totals.get(loss_key,0))-before_loss==initial-source.stock,"native biomass loss ledger")
 var f=F.new()
 var e:Dictionary=w.recent_events("vegetation_burned").back()
 ck(not f.site_row(w,"fire",e).is_empty(),"real hot burned site becomes clue")
 ck(S.restore_native("7,5",w.snapshot())!=null,"ignition and conserved energy restore")
 for i in range(20):
  if neighbor.stock<neighbor_stock:break
  w.minute+=5;A.advance(w)
 ck(neighbor.stock<neighbor_stock,"actual sparse heat reaches adjacent fuel")
 var receipts:Array=w.recent_events("vegetation_burned")
 var fuel:int=0
 for r in receipts:fuel+=int(r.data.fuel)
 ck(int(w.totals.ambient_heat_input)==fuel*A.FUEL_HEAT,"finite fuel exactly supplies heat")
 ck(S.restore_native("7,5",w.snapshot())!=null,"spread state restores")
 # Wet substrate cannot sustain a new ignition even under high heat.
 w.Entities.soil_at(w,q).moisture=90
 var wet_stock:int=neighbor.stock
 ck(not A.ignite(w,q,999) and neighbor.stock==wet_stock,"wet fuel rejects ignition")
 # Hot cell escape uses native movement; locate a real legal clear
 # nearby surface cell and put only a controlled finite thermal deposit.
 var pos:=Vector2i(-1,-1)
 for d in w.DIRS:
  var t:Vector2i=p+d
  if w.inside(t) and w.walkable(t) and w.resource_at(t)=="" and w.SpatialMotion.player_clear(w,t,t):pos=t;break
 if pos.x>=0:
  var uid:String=w.spawn("RATTATA",pos,"MALE",false,[],true)
  if uid!="":
   var a:Dictionary=w.animals[uid];a.energy=100.0
   var here:Vector2i=w.pos(a.cell)
   A.add(w,here,"heat",600);w.ambient_minute=w.minute;w.totals.ambient_heat_input+=600
   # Isolated controlled heat fixture, not saved with fabricated source.
   w.motion_grid.clear();w.motion_index_cache={}
   var moved:bool=w.Entities.Thermal.fire_escape(w,a)
   ck(moved and (a.has("rt_walk") or a.has("rt_space")),"actual heat escape motor admitted")
   if moved:
    for i in range(240):
     if a.has("rt_walk"):w.Motor.advance_walk(w,a)
     elif a.has("rt_space"):w.Motor.advance_space(w,a)
     else:break
    ck(w.pos(a.cell)!=here and A.amount(w,w.pos(a.cell),"heat")<600,"native escape reaches cooler location")
 done()

