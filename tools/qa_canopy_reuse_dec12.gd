extends "res://tools/qa_physical_atlas_dec11.gd"
func shot(d)->Array:
 await process_frame;await RenderingServer.frame_post_draw
 await process_frame;await RenderingServer.frame_post_draw
 return [d.buffer.get_texture().get_image(),d.solar.buffer.get_texture().get_image()]
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var owner:=Owner.new();root.add_child(owner);owner.world.set_meta("presentation_continuous",true)
 var d:=D.new();owner.add_child(d);d.view=owner;d.space=owner;d.active=true
 d.buffer=SubViewport.new();d.buffer.size=Vector2i(480,360);d.buffer.own_world_3d=true;d.buffer.transparent_bg=true;d.buffer.render_target_update_mode=SubViewport.UPDATE_ALWAYS;d.add_child(d.buffer)
 d.camera=Camera3D.new();d.camera.projection=Camera3D.PROJECTION_ORTHOGONAL;d.camera.near=0.1;d.camera.far=32768.0;d.camera.size=360;d.buffer.add_child(d.camera);d.camera.make_current()
 d.solar=D.Solar.new();d.add_child(d.solar);d.solar.initialize()
 var direction:=Vector3(0.35,-0.4,0.85).normalized()
 d.solar.state={"strength":0.8,"direction":direction,"color":Color.WHITE}
 d.solar.center=Vector3(1150,1800,0);d.solar.right=Vector3(-direction.y,direction.x,0).normalized();d.solar.up=direction.cross(d.solar.right).normalized();d.solar.span=1152.0;d.solar.camera.size=d.solar.span
 d.batch=D.Batch.new();d.add_child(d.batch)
 d.pose_image=Image.create(4,1,false,Image.FORMAT_RGBAF);d.pose_packet=ImageTexture.create_from_image(d.pose_image)
 d.transparent_shader=Shader.new();d.transparent_shader.code=D.ShaderSource.code.replace("depth_draw_opaque","depth_draw_never").replace("if (c.a<0.35) discard;","if (c.a<0.01) discard;").replace("ALBEDO=c.rgb;","ALBEDO=c.rgb; ALPHA=c.a;");d.additive_shader=d.transparent_shader
 var tex:Texture2D=load("res://runtime/ecology/data/mature_tree.png")
 if tex==null:quit(2);return
 var rows:Array=[]
 for i in range(24):
  var node:=Node2D.new();owner.add_child(node);var s:=Sprite2D.new();node.add_child(s);s.texture=tex;s.hframes=4;s.vframes=4;s.frame=0;s.position=Vector2(-i%3,-32-i);s.scale=Vector2.ONE*(0.8+float(i%4)*0.25);s.rotation=float(i%5)*0.02
  if i%3!=0:
   var canopy:=ShaderMaterial.new();canopy.shader=preload("res://runtime/ecology/ecology_canopy.gdshader");canopy.set_shader_parameter("bend",0.018*float(i%4));canopy.set_shader_parameter("branch",0.4);s.material=canopy
  if i%3==2:s.modulate.a=0.42
  rows.append({"sprite":s,"raw":Vector2(1000+i*13,2000-i*19),"h":float(i%6)*16.0})
 var old_us:=0;var new_us:=0;var pixels:=[0,0];var bad:=[0,0];var opaque:=[0,0];var cases:=0;var world_count:=0;var mismatched:=0;var old_anchor:Dictionary={};var changed:=0
 for i in range(12):
  d.yaw=float(i)*0.51;d.pitch=[0.74,0.35,0.12][i%3];d.depth_y=maxf(0.25,sqrt(maxf(0.0,1.0-d.pitch*d.pitch)))
  owner.world.set_meta("presentation_yaw",d.yaw);owner.world.set_meta("presentation_pitch",d.pitch)
  var half:=Vector2(d.buffer.size)*0.5;var focus:=Vector2(1150,1800).rotated(d.yaw)
  var screen_origin:=half-Vector2(focus.x,focus.y*d.pitch)
  d.focus_depth=focus.y*d.depth_y
  d.pose_image.set_pixel(0,0,Color(cos(d.yaw),sin(d.yaw),d.pitch,d.depth_y))
  d.pose_image.set_pixel(1,0,Color(1,0,0,1))
  d.pose_image.set_pixel(2,0,Color(screen_origin.x,screen_origin.y,half.x,half.y))
  d.pose_image.set_pixel(3,0,Color(d.focus_depth,0,0,0));d.pose_packet.update(d.pose_image)
  for entry in rows:
   var n:Node2D=entry.sprite.get_parent();var r:Vector2=entry.raw.rotated(d.yaw)
   n.position=Vector2(r.x+16.0,r.y*d.pitch+16.0+D.H.foot_offset(owner.world)-entry.h)
  var changed_sprite:Sprite2D=rows[(i*2+1)%rows.size()].sprite
  if changed_sprite.material is ShaderMaterial:changed_sprite.material.set_shader_parameter("bend",float(i%4)*0.023)
  changed_sprite.frame=i%16
  var shots:Dictionary={}
  for native in ([false,true] if i%2==0 else [true,false]):
   d.world_billboards_enabled=true;d.native_source_reuse_enabled=native;submit(d,rows,true)
   var t:=Time.get_ticks_usec();submit(d,rows,true)
   if native:new_us+=Time.get_ticks_usec()-t
   else:old_us+=Time.get_ticks_usec()-t
   shots[native]=await shot(d)
   if native:
    for entry in rows:
     var r:Dictionary=d.proxies[entry.sprite.get_instance_id()]
     world_count+=int(r.world_billboard)
     mismatched+=int(r.batched!=(entry.sprite.material==null))
     if not r.batched:
      var k:int=entry.sprite.get_instance_id()
      var sig:Array=[r.vertices,r.params.billboard_anchor,r.params.billboard_origin,r.params.effect_kind]
      if old_anchor.has(k) and old_anchor[k]!=sig and entry.sprite!=changed_sprite:changed+=1
      old_anchor[k]=sig
  for j in range(2):
   var a:Image=shots[false][j];var b:Image=shots[true][j]
   for y in range(0,a.get_height(),4):
    for x in range(0,a.get_width(),4):
     var c:=a.get_pixel(x,y);var e:=b.get_pixel(x,y)
     pixels[j]+=1;opaque[j]+=int(c.a>0.5)
     if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.08:bad[j]+=1
  cases+=1
 print("CANOPY_REUSE_RESULT ",JSON.stringify({"cases":cases,"pixels":pixels,"bad":bad,"opaque":opaque,"display":DisplayServer.get_name(),"world_count":world_count,"mismatched":mismatched,"pose_independent":changed==0,"old_us":old_us,"new_us":new_us,"reuse_hits":d.native_source_reuses}))
 var ok:bool=cases==12 and world_count==288 and mismatched==0 and d.native_source_reuses>100 and opaque[0]>0 and opaque[1]>0 and float(bad[0])/pixels[0]<0.001 and float(bad[1])/pixels[1]<0.001
 root.remove_child(owner);owner.free();quit(0 if ok else 1)

