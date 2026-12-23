extends SceneTree
# Small isolated submission fixture, deliberately no world generation or save.
const D=preload("res://runtime/ecology/ecology_orbit_depth.gd")
const W=preload("res://runtime/ecology/caterpie_world.gd")
class Owner extends Node2D:
	var world:=W.new()
var failures:Array[String]=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->void:
	checks+=1
	print("PASS " if ok else "FAIL ",label)
	if not ok:failures.append(label)
func submit(d,sprites:Array)->void:
	d.seen.clear()
	for s in sprites:
		if not s.visible:continue
		d.billboard(s,s.position-Vector2(16,32),0.0,s.position,16.0,true)
	d.finish_frame()
func run()->void:
	var owner:=Owner.new();root.add_child(owner)
	owner.world.set_meta("presentation_continuous",true);owner.world.set_meta("presentation_pitch",0.74)
	var d:=D.new();owner.add_child(d);d.view=owner;d.space=owner;d.active=true;d.pitch=0.74
	d.buffer=SubViewport.new();d.buffer.size=Vector2i(320,240);d.buffer.own_world_3d=true;d.add_child(d.buffer)
	d.solar=D.Solar.new();d.add_child(d.solar);d.solar.initialize();d.solar.state={"strength":0.8,"direction":Vector3.UP}
	d.batch=D.Batch.new();d.add_child(d.batch);d.batch.retain_idle_groups=false
	d.pose_image=Image.create(4,1,false,Image.FORMAT_RGBAF);d.pose_packet=ImageTexture.create_from_image(d.pose_image)
	d.transparent_shader=Shader.new();d.transparent_shader.code=D.ShaderSource.code
	d.additive_shader=d.transparent_shader
	var tex:Texture2D=load("res://runtime/ecology/data/mature_tree.png")
	ck(tex!=null,"real original atlas loaded")
	var sprites:Array=[]
	for i in range(24):
		var s:=Sprite2D.new();s.texture=tex;s.hframes=4;s.vframes=4;s.frame=0;s.position=Vector2(32+i*5,100+i*2);owner.add_child(s);sprites.append(s)
	await process_frame
	submit(d,sprites)
	ck(d.proxies.size()==24 and d.batch.instances==24 and d.batch.groups.size()==1,"24 ordinary atlas submissions share one group")
	var direct:Dictionary={}
	for s in sprites:
		var r:Dictionary=d.proxies[s.get_instance_id()]
		ck(r.batched and r.node==null and r.material==null and not d.solar.casters.has(s.get_instance_id()),"no individual GPU owner "+str(s.get_instance_id()))
		direct[s.get_instance_id()]=[r.vertices,r.uv,r.params.billboard_anchor]
	var g:Dictionary=d.batch.groups.values()[0]
	ck(g.main.multimesh==g.shadow.multimesh and g.mesh.visible_instance_count==24,"camera and shadow share exact instance buffer")
	var data:PackedFloat32Array=g.data
	var errors:=0;var samples:=0
	for i in range(sprites.size()):
		var r:Dictionary=d.proxies[sprites[i].get_instance_id()];var k:=i*12
		for j in [0,1,2,5]:
			var uv:=Vector2(1,0) if j==1 else Vector2.ONE if j==2 else Vector2(0,1) if j==5 else Vector2.ZERO
			var p:=Vector3(data[k+3]+uv.x*data[k]+uv.y*data[k+1],data[k+7]+uv.x*data[k+4]+uv.y*data[k+5],data[k+11]-(uv.x*data[k+4]+uv.y*data[k+5])*d.pitch)
			errors+=int(p.distance_to(d.pick_vertex(r.vertices[j],true,r))>0.001);samples+=1
	ck(errors==0,"all packed instance corners match pick geometry")
	d.batch_enabled=false;submit(d,sprites)
	ck(d.batch.groups.is_empty() and d.solar.casters.size()==24,"reference mode uses only individual meshes")
	var bad:=0
	for s in sprites:
		var r:Dictionary=d.proxies[s.get_instance_id()]
		if r.batched or not is_instance_valid(r.node) or r.material==null or direct[s.get_instance_id()]!=[r.vertices,r.uv,r.params.billboard_anchor]:bad+=1
	ck(bad==0,"reference geometry and direct records identical")
	d.batch_enabled=true;sprites[0].modulate.a=0.5
	var additive:=CanvasItemMaterial.new();additive.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD;sprites[1].material=additive
	submit(d,sprites)
	ck(d.batch.instances==22 and not d.proxies[sprites[0].get_instance_id()].batched and not d.proxies[sprites[1].get_instance_id()].batched,"transparent and additive submissions retain their own route")
	for i in range(2,23):sprites[i].hide()
	submit(d,sprites)
	ck(d.batch.instances==1 and d.batch.groups.size()==1 and d.proxies.size()==3,"singleton and removals use the same exclusive route")
	sprites[23].hide();submit(d,sprites)
	ck(d.batch.groups.is_empty() and d.proxies.size()==2,"empty groups removed, no hidden resident mesh")
	d.batch.retain_idle_groups=true;sprites[23].show();submit(d,sprites)
	var resident:Dictionary=d.batch.groups.values()[0];var resident_id:int=resident.main.get_instance_id()
	sprites[23].hide();submit(d,sprites)
	ck(d.batch.instances==0 and not resident.main.visible and not resident.shadow.visible,"resident empty group draws neither main nor shadow")
	sprites[23].show();submit(d,sprites)
	ck(d.batch.instances==1 and d.batch.groups.values()[0].main.get_instance_id()==resident_id,"resident group reentry reuses sole GPU owner")
	await process_frame
	print("DIRECT_OWNER_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"corner_samples":samples,"corner_errors":errors,"reference_errors":bad,"display":DisplayServer.get_name()}))
	root.remove_child(owner);owner.free();quit(0 if failures.is_empty() else 1)

