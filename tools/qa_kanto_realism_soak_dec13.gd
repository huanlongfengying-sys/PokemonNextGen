extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
func _initialize():call_deferred("run")
func run():
 var id:="6,4"
 var w=S.create(id,0,0)
 if w==null:print("SOAK_ERROR create");quit(2);return
 S.configure_remote_habitat(w)
 var initial:Dictionary=w.snapshot()
 var start:=Time.get_ticks_msec()
 var rows:Array=[];var errors:Array=[]
 var target:=3*1440
 var severe:=0;var observed:=0
 while w.minute<target and Time.get_ticks_msec()-start<85000:
  var goal:=S.clock(w)+480
  while not S.advance_remote_toward(w,goal,0,2):pass
  if w.minute%60==0:
   var s:Dictionary=w.snapshot()
   var live:=0
   for a in s.animals.values():
    if not a.alive or a.is_egg:continue
    live+=1;observed+=1;severe+=int(a.hunger>=95 or a.thirst>=95)
   var row:Dictionary={"minute":w.minute,"live":live,"births":w.totals.births,"deaths":w.totals.deaths,"severe":severe,"observed":observed}
   if not w.Entities.Basins.conserved(w,w.resources,w.animals,w.caves,w.totals,w.water_cells):errors.append("water "+str(w.minute));break
   rows.append(row)
   if w.minute%360==0:print("REALISM_SOAK_HOUR ",JSON.stringify(row))
   await process_frame
 var snap:Dictionary=w.snapshot()
 var restored=S.restore_native(id,snap)
 var obstructed:=0
 H.base_grid(w)
 for p in w.get_meta("planned_road_index",{}):
  if not w.walkable(p):obstructed+=1
 if obstructed>0:errors.append("road blocked")
 if restored==null:errors.append("restore")
 var report:Dictionary={"region":id,"minute":w.minute,"target":target,"completed":w.minute>=target,"initial":initial.animals.size(),"births":w.totals.births,"deaths":w.totals.deaths,"severe":severe,"observed":observed,"road_obstructions":obstructed,"restore":restored!=null,"wall_ms":Time.get_ticks_msec()-start,"errors":errors}
 print("REALISM_SOAK_RESULT ",JSON.stringify(report))
 quit(0 if errors.is_empty() else 1)
