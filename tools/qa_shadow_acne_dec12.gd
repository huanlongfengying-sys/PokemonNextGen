extends SceneTree
const SRC=preload("res://runtime/ecology/ecology_orbit_depth.gdshader")
var checks:=0
var failures:Array=[]
func ck(ok:bool,label:String):
 checks+=1;print("PASS " if ok else "FAIL ",label)
 if not ok:failures.append(label)
func _initialize():call_deferred("run")
func viewport(size:int,far:float,span:float)->SubViewport:
 var v:=SubViewport.new();v.own_world_3d=true;v.transparent_bg=true;v.size=Vector2i.ONE*size;v.render_target_update_mode=SubViewport.UPDATE_ALWAYS;root.add_child(v)
 var c:=Camera3D.new();c.projection=Camera3D.PROJECTION_ORTHOGONAL;c.size=span;c.near=0.1;c.far=far;v.add_child(c);c.make_current()
 return v
func mesh(v:SubViewport,pts:PackedVector3Array,m:ShaderMaterial)->MeshInstance3D:
 var arr:Array=[];arr.resize(Mesh.ARRAY_MAX);arr[Mesh.ARRAY_VERTEX]=pts
 var uv:=PackedVector2Array();uv.resize(pts.size());uv.fill(Vector2(0.5,0.5));arr[Mesh.ARRAY_TEX_UV]=uv
 var col:=PackedColorArray();col.resize(pts.size());col.fill(Color.WHITE);arr[Mesh.ARRAY_COLOR]=col
 var a:=ArrayMesh.new();a.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr)
 var n:=MeshInstance3D.new();n.mesh=a;n.material_override=m;n.custom_aabb=AABB(Vector3(-100000,-100000,-100000),Vector3(200000,200000,200000));v.add_child(n)
 return n
func material(shader:Shader,tex:Texture2D,light:Vector3,span:float,capture:bool)->ShaderMaterial:
 var m:=ShaderMaterial.new();m.shader=shader
 var right:=Vector3(-light.y,light.x,0).normalized();var up:=light.cross(right).normalized()
 for pair in [["source_tex",tex],["solar_enabled",true],["shadow_capture",capture],["solar_direction",light],["solar_right",right],["solar_up",up],["solar_span",span],["solar_strength",0.82],["solar_texel",1.0/1536.0],["surface_kind",1],["face_normal",Vector3(0,0,1)],["pitch",0.74],["depth_y",sqrt(1.0-0.74*0.74)],["canvas_origin",Vector2(112,112)],["screen_half",Vector2(128,128)]]:
  m.set_shader_parameter(pair[0],pair[1])
 return m
func read(v:SubViewport)->Image:
 await process_frame;await RenderingServer.frame_post_draw
 await process_frame;await RenderingServer.frame_post_draw
 return v.get_texture().get_image()
func compare(base:Image,on:Image)->Dictionary:
 var dark:=0;var visible:=0;var excess:=0.0
 for y in range(8,248):
  for x in range(8,248):
   var a:=base.get_pixel(x,y);var b:=on.get_pixel(x,y)
   if a.a<0.9 or b.a<0.9:continue
   visible+=1
   var d:=a.get_luminance()-b.get_luminance()
   if d>0.025:dark+=1;excess+=d
 return {"dark":dark,"visible":visible,"excess":excess}
func quad(x:float,y:float,xx:float,yy:float,z:float)->PackedVector3Array:
 return PackedVector3Array([Vector3(x,y,z),Vector3(xx,y,z),Vector3(xx,yy,z),Vector3(x,y,z),Vector3(xx,yy,z),Vector3(x,yy,z)])
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var old:=Shader.new()
 var code:String=SRC.code
 var begin:=code.find("float shadow_tap(");var end:=code.find("// Shared native physical placement",begin)
 old.code=code.substr(0,begin)+"""float shadow_tap(vec2 uv,float depth){
 vec4 sample_data=texture(solar_map,uv);
 float recorded=(sample_data.r+sample_data.g/255.0)*4096.0-2048.0;
 return sample_data.a>0.5 && recorded>depth+3.0 ? 1.0 : 0.0;
}
float shadow_amount(vec3 p){
 vec2 uv=vec2(0.5)+light_xy(p)*vec2(1.0,-1.0)/solar_span;
 if(any(lessThan(uv,vec2(0.003)))||any(greaterThan(uv,vec2(0.997))))return 0.0;
 float d=light_depth(p);vec2 step=vec2(solar_texel*1.15,0.0);
 return (shadow_tap(uv,d)*2.0+shadow_tap(uv+step,d)+shadow_tap(uv-step,d)+shadow_tap(uv+step.yx,d)+shadow_tap(uv-step.yx,d))/6.0;
}
"""+code.substr(end).replace("shadow_amount(solar_world,n)","shadow_amount(solar_world)")
 var im:=Image.create(1,1,false,Image.FORMAT_RGBA8);im.fill(Color.WHITE)
 var tex:=ImageTexture.create_from_image(im)
 var main:=viewport(256,32768,256)
 var light:=viewport(1536,4096,1800)
 var direction:=Vector3(1,0.17,0.13).normalized()
 var cap:=material(SRC,tex,direction,1800,true)
 var ground:=quad(-110,-142,142,174,0)
 mesh(light,ground,cap)
 var oldmat:=material(old,tex,direction,1800,false);oldmat.set_shader_parameter("solar_map",light.get_texture())
 var newmat:=material(SRC,tex,direction,1800,false);newmat.set_shader_parameter("solar_map",light.get_texture())
 var n:=mesh(main,ground,newmat)
 # Baseline: same incidence/tint and an empty capture, not unlit color.
 var black:=Image.create(1,1,false,Image.FORMAT_RGBA8);black.fill(Color(0,0,0,0))
 newmat.set_shader_parameter("solar_map",ImageTexture.create_from_image(black))
 var base:=await read(main)
 newmat.set_shader_parameter("solar_map",light.get_texture())
 n.material_override=oldmat
 var prior:=await read(main)
 n.material_override=newmat
 var fixed:=await read(main)
 var a:=compare(base,prior);var b:=compare(base,fixed)
 print("ACNE_COMPARE ",JSON.stringify({"old":a,"new":b}))
 ck(a.visible>10000 and a.dark>100,"actual GPU reproduces low-sun self-shadow stripes")
 ck(b.dark<a.dark*0.1,"receiver-plane correction removes at least 90 percent of false shadow pixels")
 prior.save_png("res://qa_reports/shadow_acne_before_dec12.png");fixed.save_png("res://qa_reports/shadow_acne_after_dec12.png")
 # One real elevated opaque receiver-independent caster.
 mesh(light,quad(55,-30,95,45,12),cap)
 var occluded:=await read(main)
 var cast:=compare(fixed,occluded)
 print("REAL_CAST ",JSON.stringify(cast))
 ck(cast.dark>30,"real elevated occluder still casts a visible shadow")
 occluded.save_png("res://qa_reports/shadow_acne_occluder_dec12.png")
 print("SHADOW_ACNE_RESULT ",JSON.stringify({"checks":checks,"failures":failures}))
 main.queue_free();light.queue_free();await process_frame;quit(0 if failures.is_empty() else 1)

