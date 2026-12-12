extends "res://tools/qa_physical_atlas_dec11.gd"
const Strip=preload("res://runtime/ecology/ecology_region_surface.gd")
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
 d.transparent_shader=Shader.new();d.transparent_shader.code=D.ShaderSource.code;d.additive_shader=d.transparent_shader
 var tex:Texture2D=load("res://runtime/ecology/data/mature_tree.png")
 if tex==null:quit(2);return
 var strip:=Strip.new();owner.add_child(strip);strip.world=Strip.SurfaceData.new()
 strip.world.set_meta("presentation_continuous",true)
 strip.mesh=Strip.MeshView.new();strip.add_child(strip.mesh);strip.seam=Strip.MeshView.new();strip.add_child(strip.seam)
 for i in range(24):
  var s:=Sprite2D.new();strip.add_child(s);s.texture=tex;s.hframes=4;s.vframes=4;s.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;s.scale=Vector2.ONE*(0.8+float(i%4)*0.25);s.rotation=float(i%5)*0.02
  var raw:=Vector2(1000+i*13,2000-i*19);var h:=float(i%6)*16.0
  if i<12:
   strip.decor.append({"node":s,"plane":raw,"lift":h+absf(s.scale.y)*s.get_rect().size.y*0.5})
  else:
   s.offset.y=-tex.get_height()/8.0
   strip.bodies.append({"node":s,"raw":raw,"support":h,"height":float(i%3)*20.0,"direction":2})
 var pixels:=[0,0];var bad:=[0,0];var opaque:=[0,0];var cases:=0;var unchanged:=0;var native_count:=0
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
  var shots:Dictionary={}
  # Retain actual compatibility positions at a different pose. Native
  # submission must not move these donor nodes to match the new camera.
  strip.pose(d.yaw+0.17,d.pitch,false)
  var old_positions:Array=[]
  for row in strip.decor+strip.bodies:old_positions.append(row.node.position)
  d.world_billboards_enabled=true;d.seen.clear();d.submit_region(strip);d.finish_frame()
  shots[true]=await shot(d)
  for k in range(24):
   var row:Dictionary=(strip.decor+strip.bodies)[k]
   unchanged+=int(row.node.position==old_positions[k])
   native_count+=int(d.proxies[row.node.get_instance_id()].world_billboard)
  d.world_billboards_enabled=false;d.seen.clear();d.submit_region(strip);d.finish_frame()
  shots[false]=await shot(d)
  for j in range(2):
   var a:Image=shots[false][j];var b:Image=shots[true][j]
   for y in range(0,a.get_height(),4):
    for x in range(0,a.get_width(),4):
     var c:=a.get_pixel(x,y);var e:=b.get_pixel(x,y)
     pixels[j]+=1;opaque[j]+=int(c.a>0.5)
     if absf(c.r-e.r)+absf(c.g-e.g)+absf(c.b-e.b)+absf(c.a-e.a)>0.08:bad[j]+=1
  cases+=1
 print("REMOTE_WORLD_RESULT ",JSON.stringify({"cases":cases,"pixels":pixels,"bad":bad,"opaque":opaque,"display":DisplayServer.get_name(),"unchanged":unchanged,"native_count":native_count}))
 var ok:bool=cases==12 and unchanged==288 and native_count==288 and opaque[0]>0 and opaque[1]>0 and float(bad[0])/pixels[0]<0.001 and float(bad[1])/pixels[1]<0.001
 root.remove_child(owner);owner.free();quit(0 if ok else 1)

