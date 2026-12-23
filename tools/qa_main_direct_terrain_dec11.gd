extends "res://tools/qa_direct_strip_dec11.gd"
func capture(v)->Dictionary:
 var out:Dictionary={}
 for k in v.orbit_mesh.chunks:out[k]=describe(v.orbit_mesh.chunks[k])
 return out
func packed_top_proof():
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.input_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 var w=g.ecology;w.set_meta("native_packed_top",false)
 g.orbit_set_pose(0.0,0.74)
 for i in range(5):await process_frame
 g.set_process(false);g.set_physics_process(false)
 var v=g.ecology_view;var mesh=v.orbit_mesh
 if not is_instance_valid(mesh) or not mesh.native_records:root.remove_child(g);g.free();quit(2);return
 var state:Dictionary=w.snapshot()
 var ref:=capture(v);var times:Array=[]
 for mode in [false,true]:
  w.set_meta("native_packed_top",mode);mesh.clear_chunks()
  var started:=Time.get_ticks_usec();mesh.sync(v);times.append(Time.get_ticks_usec()-started)
  if capture(v)!=ref:ck(false,"exact native packed full region "+str(mode))
  var exact_signatures:=true
  for k in mesh.chunks:
   if mesh.chunk_signatures.get(k,[])!=mesh.chunk_signature(v,k,v.get_node("Terrain").tile_set):exact_signatures=false;break
  ck(exact_signatures,"inline native chunk signatures identical to independent row scan "+str(mode))
 var same:bool=state==w.snapshot()
 ck(same,"authoritative world unchanged")
 ck(not ref.is_empty() and mesh.top_template_hits>0,"real full region templates reused")
 print("PACKED_TOP_PROOF ",JSON.stringify({"times_us":times,"chunks":ref.size(),"hits":mesh.top_template_hits,"misses":mesh.top_template_misses,"failures":failures,"snapshot_same":same}))
 root.remove_child(g);g.free();quit(0 if failures.is_empty() else 1)
func run():
 if "--packed-top-proof" in OS.get_cmdline_user_args():await packed_top_proof();return
 if "--ground-read-proof" in OS.get_cmdline_user_args():ground_read_proof();return
 var totals:={"chunks":0,"vertices":0,"falls":0,"snow":0,"reference_us":0,"direct_us":0,"flat_cells":0,"native_cells":0}
 for scene in ["fall","snow"]:
  var snow_id:=""
  if scene=="snow":
   for y in range(-25,0):
    for x in range(-20,21):
     var id:=S.Atlas.key(Vector2i(x,y))
     var climate:=S.Atlas.tile(id)
     if climate.get("biome","")=="snow" and climate.get("marine_fraction",1.0)==0.0:snow_id=id;break
    if snow_id!="":break
   print("SNOW_LAND_REGION ",snow_id)
   if snow_id=="":quit(2);return
  var w:=S.model(S.Atlas.ANCHOR) if scene=="fall" else S.create_at_epoch(snow_id,78*1440*96)
  if scene=="fall":w.setup();w.minute=720
  else:
   var chosen:=-1
   for day in range(365):
    var at:=day*1440
    if w.Climate.daily(w,at).weather in ["snow","blizzard"] and w.Climate.air_temperature(w,at)<=0.0:chosen=at;break
   if chosen<0:print("NO_SNOW_DAY ",w.get_meta("regional_climate",{}));quit(2);return
   if w.soil.is_empty():
    var center:=Vector2i(w.map_width/2,w.map_height/2)
    for dy in range(-12,13):
     for dx in range(-12,13):
      var q:=center+Vector2i(dx,dy)
      if w.inside(q) and w.walkable(q):w.Entities.soil_at(w,q)
   w.minute=chosen;w.Entities.hourly(w)
   print("SNOW_FIXTURE ",w.minute," ",w.Climate.daily(w)," soil=",w.soil.size()," snowy=",w.soil.values().filter(func(q):return q.get("snowpack",0)>0).size())
  var bank:=Vector2i(-1,-1)
  if scene=="fall":
   for value in w.water_cells.values():
    var q:Vector2i=w.pos(value)
    if T.fall_direction(w,q)==Vector2i.ZERO:continue
    for dy in range(-4,5):
     for dx in range(-4,5):
      var p:=q+Vector2i(dx,dy)
      if w.inside(p) and w.walkable(p):bank=p;break
     if bank.x>=0:break
    if bank.x>=0:break
  else:
   for k in w.soil:
    if w.soil[k].get("snowpack",0)<=0:continue
    var p:=Vector2i(int(str(k).get_slice(",",0)),int(str(k).get_slice(",",1)))
    for dy in range(-4,5):
     for dx in range(-4,5):
      var q:=p+Vector2i(dx,dy)
      if w.inside(q) and w.walkable(q):bank=q;break
     if bank.x>=0:break
    if bank.x>=0:break
  if bank.x<0:print("NO_BANK ",scene);quit(2);return
  w.set_meta("presentation_continuous",true);w.set_meta("presentation_pitch",0.74);w.set_meta("presentation_yaw",0.29)
  var v=load("res://runtime/ecology/caterpie_lab.tscn").instantiate();v.world=w;v.embedded=true;v.save_enabled=false;v.simulation_enabled=false;v.player_cell=bank;v.render_region=Rect2i(0,0,w.map_width,w.map_height)
  v.direct_terrain_enabled=false
  root.add_child(v);await process_frame
  v.player.position=v.feet(bank)
  v.orbit_mesh.native_batches=true
  var before:Dictionary=w.snapshot()
  var t:=Time.get_ticks_usec();v.reorient_view();v.sync_water_state();v.sync_soil();v.sync_orbit_mesh();totals.reference_us+=Time.get_ticks_usec()-t
  var reference:=capture(v);var old_falls:Dictionary=v.waterfall_candidates.duplicate();var old_snow:Dictionary=v.snow_drawn.duplicate();var old_tiles:TileMapLayer=v.get_node("Terrain")
  totals.flat_cells+=old_tiles.get_used_cells().size()
  var tile_records:Dictionary={}
  for p in old_tiles.get_used_cells():tile_records[p]=[old_tiles.get_cell_source_id(p),old_tiles.get_cell_atlas_coords(p).x,old_tiles.get_cell_alternative_tile(p)]
  v.direct_terrain_enabled=true
  t=Time.get_ticks_usec();v.reorient_view();v.sync_water_state();v.sync_soil();v.sync_orbit_mesh();totals.direct_us+=Time.get_ticks_usec()-t
  var actual:=capture(v)
  ck(old_tiles.get_used_cells().is_empty() and v.snow_layer.get_used_cells().is_empty(),"no hidden terrain or snow cells "+scene)
  ck(reference==actual and not actual.is_empty(),"all native geometry, UV, tint, animation and materials exact "+scene)
  var mismatch:=0
  for p in tile_records:
   if v.spec_at(p).slice(0,3)!=tile_records[p]:mismatch+=1
  ck(mismatch==0 and old_falls==v.waterfall_candidates and old_snow.keys()==v.snow_drawn.keys(),"all original material and water/snow specifications exact "+scene)
  totals.chunks+=actual.size();totals.falls+=v.waterfall_candidates.size();totals.snow+=v.snow_drawn.size();totals.native_cells+=v.native_ground_specs.size()
  for rows in actual.values():
   for row in rows:totals.vertices+=row[7].size()
  ck(w.snapshot()==before,"no physics state mutation "+scene)
  # Restore the legacy flat representation from the same live world.
  w.set_meta("presentation_continuous",false);w.set_meta("presentation_turn",0);v.reorient_view()
  ck(not old_tiles.get_used_cells().is_empty() and v.native_ground_specs.is_empty(),"flat camera returns to native TileMap "+scene)
  root.remove_child(v);v.free();await process_frame
 ck(totals.falls>0 and totals.snow>0 and totals.vertices>0,"actual waterfall and natural snow fixture coverage")
 print("MAIN_DIRECT_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"totals":totals}))
 quit(0 if failures.is_empty() else 1)


func ground_read_proof():
 var times:Array=[0,0];var tested:=0;var bad:=0;var wet:=0;var coastal:=0;var unchanged:=true
 for region in [S.Atlas.ANCHOR,"7,5","4,3","-1,-1"]:
  var w:=S.model(region) if region==S.Atlas.ANCHOR else S.create_at_epoch(region,720*96)
  if region==S.Atlas.ANCHOR:w.setup();w.minute=720
  if w==null or not w.initialized:print("GROUND_READ_WORLD_FAIL ",region);quit(2);return
  w.set_meta("presentation_continuous",true)
  var base:=H.grid(w) if H.enabled(w) else PackedByteArray();var state:Dictionary=w.snapshot()
  var area:=Rect2i(0,0,w.map_width,w.map_height);var first:Array=[];var second:Array=[]
  for mode in ([false,true] if tested==0 else [true,false]):
   var stamp:=Time.get_ticks_usec();var read:Dictionary=T.ground_read(w,true) if mode else {};var specs:Array=[]
   for y in range(area.size.y):
    for x in range(area.size.x):
     var p:=Vector2i(x,y);var r:Array=T.ground_spec(w,p,true,true,true,base,{},read)
     specs.append(r)
   times[int(mode)]+=Time.get_ticks_usec()-stamp
   if mode:second=specs
   else:first=specs
  for i in range(first.size()):
   tested+=1;bad+=int(first[i]!=second[i]);wet+=int(first[i][0]==0 and first[i][1]>=2);coastal+=int(first[i][0]==2)
  unchanged=unchanged and w.snapshot()==state
 print("GROUND_READ_PROOF ",JSON.stringify({"tested":tested,"bad":bad,"wet":wet,"coastal":coastal,"times_us":times,"same":unchanged}))
 quit(0 if tested>100000 and wet>0 and coastal>0 and bad==0 and unchanged else 1)
