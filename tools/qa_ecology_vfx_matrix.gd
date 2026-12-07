extends SceneTree
const FX=preload("res://runtime/ecology/ecology_battle_vfx.gd")
const A=preload("res://runtime/ecology/ecology_animator.gd")
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
var failures:Array[String]=[]
var count:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,what:String)->void:
	count+=1; print("PASS " if ok else "FAIL ",what)
	if not ok: failures.append(what)
func run()->void:
	var animator:=A.new()
	var parent:=Node2D.new(); root.add_child(parent)
	var anchor:=Sprite2D.new(); parent.add_child(anchor); anchor.scale=Vector2(0.3,1.6); anchor.rotation=0.7
	var shapes:=["line","ball","net","cloud","part_contact","body_contact","self_boost"]
	var stages:=["charge","flight","impact","field","release","fusion","guard","status"]
	var rng:=RandomNumberGenerator.new(); rng.seed=42421
	var types:Array=P.TYPES.duplicate()
	var tested:=0; var assets:=true; var layers:=true; var geometry:=true; var seen:Dictionary={}
	for type in types:
		for stage in stages:
			var mix:Dictionary={type:55}
			var secondary:String=types[posmod(types.find(type)+rng.randi_range(1,types.size()-1),types.size())]; mix[secondary]=45
			var shape:String=shapes[rng.randi_range(0,shapes.size()-1)]
			FX.sync(anchor,animator,{"mix":mix},shape,stage,Vector2(5,-4),rng.randf_range(24,70),Vector2.RIGHT.rotated(rng.randf_range(-PI,PI)),rng.randi_range(0,32),rng.randf_range(0.7,2.1),str(tested))
			var f=anchor.get_node("BattleVFX")
			assets=assets and f.art.texture!=null and f.halo.texture!=null and f.accent.texture!=null and f.streams.all(func(x):return x.texture!=null)
			layers=layers and f.active and f.streams.size()==3 and f.streams.all(func(x):return x.amount>=12 and x.amount<=55 and x.emitting)
			geometry=geometry and f.global_position.distance_to(anchor.to_global(Vector2(5,-4)))<0.002 and f.global_scale.distance_to(Vector2.ONE)<0.002
			tested+=1; seen[shape]=true
	check(tested==types.size()*stages.size() and seen.size()==shapes.size(),"all elements x lifecycle, random carrier geometry: "+str(tested))
	check(assets,"all selected atlas cells and particle textures present")
	check(layers,"three independent emitting layers with bounded particle amounts")
	check(geometry,"world-size and anchor invariance under stretched parent")
	anchor.hide(); await process_frame
	check(FX.active_count==0,"hidden owner disables particles")
	for i in range(FX.MAX_ACTIVE+8):
		var n:=Node2D.new(); parent.add_child(n)
		FX.sync(n,animator,{"mix":{"ELECTRIC":60,"ICE":40}},"cloud","field",Vector2.ZERO,48.0,Vector2.RIGHT,i,1.3)
	check(FX.active_count==FX.MAX_ACTIVE,"global budget caps excess visible effects")
	parent.free(); await process_frame
	check(FX.active_count==0,"all pooled visual owners freed without leaked active effects")
	print("COMPOSED_VFX_MATRIX ",count," cases=",tested," failed=",failures)
	quit(0 if failures.is_empty() else 1)
