extends "res://tools/qa_ecology_active_search_raid.gd"
const F=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
func run()->void:
 var w:=large()
 var at:=Vector2i(32,32)
 var actors:Array=[]
 for y in range(12,58):
  for x in range(12,58):
   if actors.size()>=100:break
   var p:=Vector2i(x,y)
   if (x+y)%3!=0 or not w.inside(p) or not w.walkable(p) or w.resource_at(p)!="":continue
   var a:=native_actor(w,["CATERPIE","RATTATA","PIDGEY"][actors.size()%3],p)
   if a.is_empty():continue
   if actors.size()%7==0:a.hp=maxi(1,Vitals.maximum(a)/2)
   if actors.size()%19==0:a.shiny=true
   actors.append(a)
  if actors.size()>=100:break
 check(actors.size()>=80,"dense native actors")
 if actors.is_empty():quit(1);return
 # Controlled saturated receipt fixture. Use actual actor UIDs and native
 # scene queries; no claim that all these events arose naturally.
 w.events.clear()
 for i in range(500):
  var a:Dictionary=actors[i%actors.size()]
  var kind:String=["evolution","hatch","courtship_completed","bird_emergency_landed","tribe_split","hunt_contact_started","pack_hunt_started","wound_received"][i%8]
  w.events.append({"kind":kind,"uid":a.uid,"minute":w.minute-int((499-i)/10),"data":{"session":"expired","prey":"missing"}})
 w.motion_grid.clear();w.motion_index_cache={}
 var old=F.new();old.exact_scan_context=false
 var fast=F.new()
 var poses:Array=[]
 for y in range(-2,3):
  for x in range(-2,3):
   var p:=at+Vector2i(x*3,y*3)
   if w.inside(p) and w.walkable(p):poses.append(p)
 check(poses.size()>=8,"multiple local observer positions")
 var same:=true;var contacts_same:=true
 var before:Array=[];var after:Array=[]
 for i in range(3):
  var a_us:=0;var b_us:=0
  for p in poses:
   var a_rows:Array;var b_rows:Array;var t:int
   if i%2==0:
    t=Time.get_ticks_usec();a_rows=old.scan(w,p);a_us+=Time.get_ticks_usec()-t
    t=Time.get_ticks_usec();b_rows=fast.scan(w,p);b_us+=Time.get_ticks_usec()-t
   else:
    t=Time.get_ticks_usec();b_rows=fast.scan(w,p);b_us+=Time.get_ticks_usec()-t
    t=Time.get_ticks_usec();a_rows=old.scan(w,p);a_us+=Time.get_ticks_usec()-t
   same=same and a_rows==b_rows
   contacts_same=contacts_same and old.scan_contacts==fast.scan_contacts
  before.append(a_us);after.append(b_us)
 before.sort();after.sort()
 check(same,"all dense results identical, ordering included")
 check(contacts_same,"same number of perception queries")
 check(not fast.scan_context_active and fast.scan_cell_scores.is_empty() and fast.scan_contact_rows.is_empty(),"no cross-scan retained visibility")
 # Nonempty cooldown and explicit focus parity.
 var rows:Array=old.scan(w,poses[0])
 if not rows.is_empty():
  var row:Dictionary=rows[0]
  old.state.recent[old.key(row,w)]=w.minute+60
  fast.state=old.state.duplicate(true)
  old.focus=row.duplicate();fast.focus=row.duplicate()
  old.owner=w.get_instance_id();fast.owner=w.get_instance_id()
  check(old.scan(w,poses[0])==fast.scan(w,poses[0]),"cooldown and focused priority parity")
 print("SCAN_DENSE_PERF ",JSON.stringify({"native_population":w.animals.size(),"added":actors.size(),"events":w.events.size(),"poses":poses.size(),"old_us":before,"new_us":after,"old_median_us":before[1],"new_median_us":after[1],"same":same}))
 print("SCAN_DENSE_QA ",checks," failures=",failures)
 quit(0 if failures.is_empty() else 1)
