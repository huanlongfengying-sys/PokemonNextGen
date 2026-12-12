extends "res://tools/qa_physical_atlas_dec11.gd"
class BodyOwner extends Owner:
 var actor_layer:=Node2D.new()
func shot(d)->Array:
 await process_frame;await RenderingServer.frame_post_draw
 await process_frame;await RenderingServer.frame_post_draw
 return [d.buffer.get_texture().get_image(),d.solar.buffer.get_texture().get_image()]
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var owner:=BodyOwner.new();root.add_child(owner);owner.add_child(owner.actor_layer);owner.world.set_meta("presentation_continuous",true)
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
 var rows:Array=[]
 for i in range(24):
  var tex:Texture2D=load("res://runtime/ecology/data/"+["CATERPIE","METAPOD","PIDGEY","BUTTERFREE"][i%4]+".png")
  if tex==null:quit(2);return
  var node:=Node2D.new();owner.actor_layer.add_child(node);node.set_meta("depth_target",{"actor":"test"+str(i)});node.set_meta("render_elevation",true)
  var s:=Sprite2D.new();s.name="Sprite";node.add_child(s);s.texture=tex;s.hframes=4;s.vframes=4;s.frame=i%16
  var lift:float=[-12.0,0.0,20.0,64.0][i%4]
  s.position=Vector2(-i%3,-12-lift);s.scale=Vector2.ONE*(0.8+float(i%4)*0.25);s.rotation=float(i%5)*0.02
  if i%3==2:s.modulate.a=0.72
  if i%3==1:
   var deform:=ShaderMaterial.new();deform.shader=preload("res://runtime/ecology/ecology_body_deform.gdshader")
   deform.set_shader_parameter("frame_uv",Vector4(float(i%4)*0.25,float(i%16/4)*0.25,0.25,0.25))
   deform.set_shader_parameter("opaque_min",Vector2.ZERO);deform.set_shader_parameter("opaque_size",Vector2.ONE)
   deform.set_shader_parameter("crawl_compress",0.04);deform.set_shader_parameter("wing_flex",0.03);s.material=deform
  rows.append({"sprite":s,"raw":Vector2(1000+i*13,2000-i*19),"h":float(i%6)*16.0+lift,"lift":lift})
 var pixels:=[0,0];var bad:=[0,0];var opaque:=[0,0];var cases:=0;var world_count:=0;var mismatched:=0;var old_anchor:Dictionary={};var changed:=0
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
   n.position=Vector2(r.x+16.0,r.y*d.pitch+16.0+D.H.foot_offset(owner.world)-entry.h+entry.lift)
  var shots:Dictionary={}
  for native in [false,true]:
   d.world_billboards_enabled=native;d.seen.clear()
   for entry in rows:d.submit_body(entry.sprite.get_parent(),entry.raw,entry.h,entry.lift)
   d.finish_frame()
   shots[native]=await shot(d)
   if native:
    for entry in rows:
     var r:Dictionary=d.proxies[entry.sprite.get_instance_id()]
     world_count+=int(r.world_billboard)
     mismatched+=int(r.batched!=(entry.sprite.material==null and entry.sprite.modulate.a>=0.99))
     if not r.batched:
      var k:int=entry.sprite.get_instance_id()
      var sig:Array=[r.vertices,r.params.billboard_anchor,r.params.billboard_origin,r.params.effect_kind]
      if old_anchor.has(k) and old_anchor[k]!=sig:changed+=1
      old_anchor[k]=sig
  for j in range(2):
   var a:Image=shots[false][j];var b:Image=shots[true][j]
   for y in range(0,a.get_height(),4):
    for x in range(0,a.get_width(),4):
     var c:=a.get_pixel(x,y);var e:=b.get_pixel(x,y)
     pixels[j]+=1;opaque[j]+=int(c.a>0.5)
     if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.08:bad[j]+=1
  cases+=1
 print("NATIVE_BODY_RESULT ",JSON.stringify({"cases":cases,"pixels":pixels,"bad":bad,"opaque":opaque,"display":DisplayServer.get_name(),"world_count":world_count,"mismatched":mismatched,"pose_independent":changed==0}))
 var ok:bool=cases==12 and world_count==288 and mismatched==0 and changed==0 and opaque[0]>0 and opaque[1]>0 and float(bad[0])/pixels[0]<0.001 and float(bad[1])/pixels[1]<0.001
 root.remove_child(owner);owner.free();quit(0 if ok else 1)

