extends SceneTree
const D=preload("res://runtime/ecology/ecology_orbit_depth.gd")
const W=preload("res://runtime/ecology/caterpie_world.gd")
class Owner extends Node2D:
 var world:=W.new()
var failures:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1;print("PASS " if ok else "FAIL ",label)
 if not ok:failures.append(label)
func submit(d,rows:Array,canonical:bool):
 d.seen.clear()
 for entry in rows:
  var sprite:Sprite2D=entry.sprite;var raw:Vector2=entry.raw;var support:float=entry.h
  d.billboard(sprite,raw,support,sprite.get_parent().position,16.0,true,canonical)
 d.finish_frame()
func run():
 var owner:=Owner.new();root.add_child(owner);owner.world.set_meta("presentation_continuous",true)
 var d:=D.new();owner.add_child(d);d.view=owner;d.space=owner;d.active=true
 d.buffer=SubViewport.new();d.buffer.size=Vector2i(320,240);d.buffer.own_world_3d=true;d.add_child(d.buffer)
 d.solar=D.Solar.new();d.add_child(d.solar);d.solar.initialize();d.solar.state={"strength":0.8,"direction":Vector3.UP}
 d.batch=D.Batch.new();d.add_child(d.batch)
 d.pose_image=Image.create(4,1,false,Image.FORMAT_RGBAF);d.pose_packet=ImageTexture.create_from_image(d.pose_image)
 d.transparent_shader=Shader.new();d.transparent_shader.code=D.ShaderSource.code;d.additive_shader=d.transparent_shader
 var tex:Texture2D=load("res://runtime/ecology/data/mature_tree.png")
 if tex==null:quit(2);return
 var rows:Array=[]
 for i in range(24):
  var node:=Node2D.new();owner.add_child(node);var s:=Sprite2D.new();node.add_child(s);s.texture=tex;s.hframes=4;s.vframes=4;s.frame=0;s.position=Vector2(-i%3,-32-i);s.scale=Vector2.ONE*(0.8+float(i%4)*0.25);s.rotation=float(i%5)*0.02
  rows.append({"sprite":s,"raw":Vector2(1000+i*13,2000-i*19),"h":float(i%6)*16.0})
 await process_frame
 var samples:=0;var bad:=0;var old_us:=0;var new_us:=0;var cached:=0;var same:=true
 d.yaw=0.0;d.pitch=0.74;d.depth_y=sqrt(1.0-d.pitch*d.pitch)
 owner.world.set_meta("presentation_yaw",d.yaw);owner.world.set_meta("presentation_pitch",d.pitch)
 submit(d,rows,true)
 for i in range(120):
  d.yaw=float(i)*0.11;d.pitch=[0.74,0.35,0.12][i%3];d.depth_y=maxf(0.25,sqrt(1.0-d.pitch*d.pitch))
  for entry in rows:
   var node:Node2D=entry.sprite.get_parent()
   var r:Vector2=entry.raw.rotated(d.yaw)
   node.position=Vector2(r.x+16.0,r.y*d.pitch+16.0+D.H.foot_offset(owner.world)-entry.h)
  # Exercise real asset input changes before each ninth submission.
  if i%9==0:
   var entry:Dictionary=rows[(i/9)%rows.size()];var s:Sprite2D=entry.sprite
   match int(i/9)%8:
    0:s.frame=1
    1:s.flip_h=not s.flip_h
    2:s.position+=Vector2(1,-2)
    3:s.scale*=1.1
    4:entry.raw+=Vector2(8,16)
    5:entry.h+=16
    6:s.modulate=Color(0.9,0.8,0.7,1)
    7:s.offset+=Vector2(2,1)
  var t:=Time.get_ticks_usec();submit(d,rows,true);new_us+=Time.get_ticks_usec()-t
  var snap:Dictionary={}
  for entry in rows:
   var r:Dictionary=d.proxies[entry.sprite.get_instance_id()]
   cached+=int(r.has("native_source_key"))
   snap[entry.sprite.get_instance_id()]=[r.vertices,r.uv,r.params.duplicate(true),r.batch_revision,r.signature]
   r.erase("native_source_key")
  var buffers:Dictionary={}
  for key in d.batch.groups:buffers[key]=d.batch.groups[key].data.duplicate()
  t=Time.get_ticks_usec();submit(d,rows,true);old_us+=Time.get_ticks_usec()-t
  for entry in rows:
   var id:int=entry.sprite.get_instance_id();var r:Dictionary=d.proxies[id]
   if snap[id]!=[r.vertices,r.uv,r.params,r.batch_revision,r.signature]:bad+=1
   samples+=1
  for key in d.batch.groups:
   if not buffers.has(key) or buffers[key]!=d.batch.groups[key].data:same=false
 ck(samples==2880 and bad==0 and same,"all changed and static atlas inputs match complete submission")
 ck(cached==samples,"native reuse actually admitted compressed local assets")
 print("STATIC_NATIVE_SUBMIT_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"samples":samples,"cached":cached,"bad":bad,"old_us":old_us,"new_us":new_us,"buffers_same":same}))
 root.remove_child(owner);owner.free();quit(0 if failures.is_empty() else 1)
