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
 var pixels:=0;var bad:=0;var skipped:=0;var dirty_cases:=0;var visible_changes:=0;var prior:Image;var idle_draws:=0;var live_draws:=0
 d.yaw=0.0;d.pitch=0.74;d.depth_y=sqrt(1.0-d.pitch*d.pitch)
 d.pose_image.set_pixel(0,0,Color(1,0,d.pitch,d.depth_y))
 d.pose_image.set_pixel(1,0,Color(1,0,0,1));d.pose_image.set_pixel(2,0,Color(-910,-1152,240,180));d.pose_image.set_pixel(3,0,Color(1800*d.depth_y,0,0,0));d.pose_packet.update(d.pose_image)
 for i in range(12):
  d.solar.dirty_updates_enabled=true
  match i:
   1:rows[0].sprite.frame=1
   2:rows[1].sprite.material.set_shader_parameter("bend",0.1)
   3:rows[0].raw+=Vector2(32,0)
   4:rows[1].sprite.scale*=1.2
   5:rows[2].sprite.hide()
   6:rows[2].sprite.show()
   7:d.solar.center+=Vector3(32,0,0)
   8:rows[3].h+=32
   9:rows[4].sprite.rotation+=0.3
   10:rows[5].sprite.frame=3
   11:rows[6].sprite.flip_h=true
  submit(d,rows,true)
  var fresh:Image=(await shot(d))[1]
  if prior!=null and prior.get_data()!=fresh.get_data():visible_changes+=1
  prior=fresh
  var requests:int=d.solar.capture_requests
  for j in range(3):
   submit(d,rows,true);await process_frame;await RenderingServer.frame_post_draw
   idle_draws+=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
  if d.solar.capture_requests==requests:skipped+=1
  var cached:Image=(await shot(d))[1]
  d.solar.dirty_updates_enabled=false;submit(d,rows,true)
  var reference:Image=(await shot(d))[1]
  for j in range(3):
   submit(d,rows,true);await process_frame;await RenderingServer.frame_post_draw
   live_draws+=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
  for y in range(0,reference.get_height(),4):
   for x in range(0,reference.get_width(),4):
    var c:=reference.get_pixel(x,y);var e:=cached.get_pixel(x,y);pixels+=1
    if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.08:bad+=1
  dirty_cases+=1
 d.solar.dirty_updates_enabled=true;submit(d,rows,true);prior=(await shot(d))[1]
 var successive:=0
 for i in range(4):
  rows[0].raw+=Vector2(32,0)
  submit(d,rows,true);var fresh:Image=(await shot(d))[1]
  successive+=int(fresh.get_data()!=prior.get_data());prior=fresh
 d.solar.dirty_updates_enabled=false;submit(d,rows,true)
 var final_reference:Image=(await shot(d))[1]
 ck(successive==4 and prior.get_data()==final_reference.get_data(),"successive once requests update actual GPU map without switching modes")
 ck(dirty_cases==12 and skipped==12 and visible_changes>=6 and idle_draws<live_draws,"static frames do not redraw; real mutations change shadow")
 ck(bad==0 and pixels>0,"every on-demand shadow matches full native redraw")
 print("SHADOW_DIRTY_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"cases":dirty_cases,"skipped":skipped,"visible_changes":visible_changes,"pixels":pixels,"bad":bad,"idle_draws":idle_draws,"live_draws":live_draws,"successive":successive}))
 root.remove_child(owner);owner.free();quit(0 if failures.is_empty() else 1)
