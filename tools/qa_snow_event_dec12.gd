extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_climate.gd")
func _initialize():call_deferred("run")
func run():
 var site:Dictionary={}
 for y in range(-4,3):
  for x in range(-5,12):
   var id:=S.Atlas.key(Vector2i(x,y));var spec:=S.Atlas.tile(id)
   if spec.elevation<0.58:continue
   for day in range(75,106):
    var row:=C.day_data(spec,int(spec.seed),day)
    if row.weather in ["snow","blizzard"] and row.temperature<=-3.0:site={"id":id,"day":day};break
   if not site.is_empty():break
  if not site.is_empty():break
 if site.is_empty():quit(2);return
 var w:=S.create_at_epoch(site.id,int(site.day)*1440*96)
 if w==null:quit(2);return
 var keys:Array=w.soil.keys().slice(0,32)
 if keys.size()<32:quit(2);return
 var entry:=Vector2i(-1,-1)
 for k in keys:
  var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
  if w.walkable(p):entry=p;break
 if entry.x<0:quit(2);return
 w.set_meta("presentation_continuous",true);w.set_meta("presentation_pitch",0.74);w.set_meta("presentation_yaw",0.29)
 var v=load("res://runtime/ecology/caterpie_lab.tscn").instantiate();v.world=w;v.embedded=true;v.save_enabled=false;v.simulation_enabled=false;v.player_cell=entry;v.render_region=Rect2i(0,0,w.map_width,w.map_height)
 root.add_child(v);await process_frame;v.set_process(false)
 var errors:=0;var visits:=[0,0];var times:=[0,0];var sizes:Array=[]
 for i in range(3):
  if i==1:
   for k in keys:w.Entities.soil_hourly_one(w,k)
  elif i==2:
   var warm:int=w.minute+1440
   while warm<w.minute+30*1440 and C.air_temperature(w,warm+720)<=0:warm+=1440
   w.minute=warm+720
   for k in keys:
    w.soil[k].moisture=0
    for n in range(60):
     if w.soil[k].get("snowpack",0)<=0:break
     w.soil[k].moisture=0;w.Entities.soil_hourly_one(w,k)
  var before:Dictionary=w.snapshot();var masks:Array=[]
  for mode in [true,false]:
   v.sparse_snow_enabled=mode;v.snow_hour=-1
   var n:int=v.snow_candidate_visits;var t:=Time.get_ticks_usec();v.sync_snow()
   times[int(mode)]+=Time.get_ticks_usec()-t;visits[int(mode)]+=v.snow_candidate_visits-n
   masks.append(v.snow_drawn.duplicate())
  sizes.append(masks[0].size())
  if masks[0]!=masks[1] or before!=w.snapshot():errors+=1
  v.sparse_snow_enabled=true
 print("SNOW_EVENT_AB ",JSON.stringify({"errors":errors,"sizes":sizes,"visits":visits,"times_us":times,"soil":w.soil.size()}))
 var ok:bool=errors==0 and sizes[1]>sizes[0] and sizes[2]<sizes[1] and visits[1]<visits[0]
 root.remove_child(v);v.free();quit(0 if ok else 1)

