extends SceneTree
func _initialize():call_deferred("run")
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame;g.orbit_set_pose(0.0,0.74)
 for i in range(4):await process_frame
 g.set_process(false);g.set_physics_process(false)
 var v=g.ecology_view;var w=g.ecology
 var fails:=0;var times:=[0,0];var added:=0;var full_before:int=v.soil_index_full_builds
 var append_before:int=v.soil_index_appends
 var areas:Array=[Rect2i(g.cell-Vector2i.ONE*32,Vector2i.ONE*64),Rect2i(0,0,50,50),Rect2i(140,70,65,65)]
 v.indexed_soil_keys(areas[0])
 for i in range(8):
  var p:=Vector2i(-1,-1)
  for y in range(10,100):
   for x in range(10,100):
    var q:=Vector2i(x,y)
    if not w.soil.has(w.key(q)) and not w.water_cells.has(w.key(q)):p=q;break
   if p.x>=0:break
  if p.x<0:break
  w.Entities.soil_at(w,p);added+=1
  var signatures:Array=[]
  for mode in [true,false]:
   v.soil_append_index_enabled=mode
   # Rewind only the legacy reference index size to force a rebuild.
   if not mode:v.soil_index_size=-1
   var t:=Time.get_ticks_usec();var out:Array=[]
   for area in areas:out.append(v.indexed_soil_keys(area))
   times[int(mode)]+=Time.get_ticks_usec()-t;signatures.append(out)
  if signatures[0]!=signatures[1]:fails+=1
  v.soil_append_index_enabled=true
 print("SOIL_APPEND_AB ",JSON.stringify({"added":added,"fails":fails,"times_us":times,"full_builds":v.soil_index_full_builds-full_before,"appends":v.soil_index_appends-append_before,"soil_cells":w.soil.size()}))
 root.remove_child(g);g.free();quit(0 if fails==0 and added==8 else 1)

