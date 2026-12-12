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
 var first:PackedFloat32Array;var stable:=true;var errors:=0;var samples:=0;var duplicates:=0;var buffer_changes:=0
 # Keep the same immutable resource rows resident through every yaw/pitch.
 for i in range(12):
  d.yaw=float(i)*0.51;d.pitch=[0.74,0.35,0.12][i%3];d.depth_y=maxf(0.25,sqrt(maxf(0.0,1.0-d.pitch*d.pitch)))
  owner.world.set_meta("presentation_yaw",d.yaw);owner.world.set_meta("presentation_pitch",d.pitch)
  for entry in rows:
   var n:Node2D=entry.sprite.get_parent();var r:Vector2=entry.raw.rotated(d.yaw)
   n.position=Vector2(r.x+16.0,r.y*d.pitch+16.0+D.H.foot_offset(owner.world)-entry.h)
  submit(d,rows,true)
  var data:PackedFloat32Array=d.batch.groups.values()[0].data
  if i==0:first=data.duplicate()
  elif data!=first:stable=false;buffer_changes+=1
  for j in range(rows.size()):
   var entry:Dictionary=rows[j];var r:Dictionary=d.proxies[entry.sprite.get_instance_id()];var k:=j*12
   if not r.world_billboard or r.node!=null or r.material!=null:duplicates+=1
   var raw:=Vector2(data[k+2],data[k+6]).rotated(d.yaw);var h:=data[k+10];var anchor:=data[k+11]*minf(1.0,d.pitch/0.58)
   for v in [0,1,2,5]:
    var uv:=Vector2(1,0) if v==1 else Vector2.ONE if v==2 else Vector2(0,1) if v==5 else Vector2.ZERO
    var offset:=Vector2(data[k+8]+uv.x*data[k]+uv.y*data[k+1],data[k+9]+uv.x*data[k+4]+uv.y*data[k+5])
    var point:=Vector3(raw.x+16.0+offset.x,raw.y*d.pitch+16.0+anchor-h+offset.y,raw.y*d.depth_y+h*d.pitch+anchor/d.pitch*d.depth_y-offset.y*d.pitch)
    if point.distance_to(d.pick_vertex(r.vertices[v],true,r))>0.003:errors+=1
    # Legacy projected source geometry, calculated independently.
    var s:Sprite2D=entry.sprite;var rect:=s.get_rect();var corner:=rect.position+uv*rect.size
    var expected_xy:Vector2=s.get_parent().position+s.transform*corner
    var expected_z:float=d.depth_at(entry.raw,entry.h)+D.H.foot_offset(owner.world)/d.pitch*d.depth_y+(s.get_parent().position.y-expected_xy.y)*d.pitch
    if point.distance_to(Vector3(expected_xy.x,expected_xy.y,expected_z))>0.003:errors+=1
    samples+=1
 ck(stable and d.batch.groups.values()[0].rebuilds==1,"all 24 physical instances retain byte-identical GPU buffer and only one rebuild through 12 poses")
 ck(errors==0,"1152 corners match legacy projection and CPU picking")
 ck(duplicates==0,"only one GPU owner for each physical record")
 # Switching to the old path must retain exact picking geometry.
 d.world_billboards_enabled=false;submit(d,rows,true)
 ck(d.batch.instances==24 and not d.proxies[rows[0].sprite.get_instance_id()].world_billboard,"reference mode remains available for A/B")
 print("PHYSICAL_ATLAS_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"samples":samples,"errors":errors,"buffer_changes":buffer_changes,"duplicates":duplicates}))
 root.remove_child(owner);owner.free();quit(0 if failures.is_empty() else 1)

