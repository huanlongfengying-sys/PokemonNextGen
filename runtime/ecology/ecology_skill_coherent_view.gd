extends RefCounted
const VisualScope=preload("res://runtime/ecology/ecology_visual_scope.gd")
## Presentation only: original RPG atlas, exactly one sprite per live
## physical carrier partition. Energy attribution stays in the runtime.
static func sync_group(w,layer:Node2D,views:Dictionary,wanted:Dictionary,animator,group:Array,offset:Vector2=Vector2(16,22))->void:
	var at0:Vector3=group[0].segment.to
	var H=w.Entities.Heightfield
	var cave:bool=str(group[0].region).begins_with("cave:")
	var projected:Vector2=H.cave_project(w,Vector2(at0.x,at0.y)+offset,offset)-Vector2(0,at0.z) if cave else H.project(w,at0,offset)
	if not VisualScope.intersects(layer,layer.to_global(projected),Vector2.ONE*64.0):return
	var key:String=w.Realtime.EntityRuntime.Dynamic.runner_key(group)
	wanted[key]=true
	if not views.has(key):
		var sprite:=Sprite2D.new(); sprite.z_index=2; layer.add_child(sprite); views[key]=sprite
	var sprite:Sprite2D=views[key]
	var row:Dictionary=group[0]; var at:Vector3=row.segment.to
	sprite.set_meta("depth_point",at)
	var point:=projected
	var mix:Dictionary={}; var materials:Dictionary={}; var budget:=0
	for member in group:
		var units:int=member.units; budget+=units
		var recipe:Dictionary=member.get("recipe",member.m.attack.program)
		var chem=w.Realtime.EntityRuntime.Dynamic.Collision.Chemistry
		var current:Dictionary=chem.remaining(member,recipe.mix,recipe.get("materialize",false))
		for kind in current: materials[kind]=int(materials.get(kind,0))+int(current[kind])
	var chem=w.Realtime.EntityRuntime.Dynamic.Collision.Chemistry
	mix=chem.impact_mix(materials)
	var program:Dictionary={"mix":mix,"visual_materials":materials}
	var shape:String=row.segment.shape
	var span:float=42.0 if shape=="net" else 36.0 if shape=="ball" else 46.0 if shape=="cloud" else 40.0
	var h:Vector3=row.segment.heading
	var heading:Vector2=H.plane_project(w,Vector2(h.x,h.y))-Vector2(0,h.z)
	var angle:=heading.angle()
	if shape=="net":
		sprite.texture=animator.texture("skill_net"); sprite.position=point; sprite.rotation=0
		if sprite.texture!=null:
			sprite.scale=Vector2.ONE*span/maxf(sprite.texture.get_width(),sprite.texture.get_height())
			sprite.modulate=Color.WHITE; sprite.show()
	else:
		var visual:Dictionary=animator.BattleVFX.Semantics.describe(program,shape,"flight")
		if not mix.is_empty(): animator.skill_atlas.apply_sprite(sprite,visual.art,int(row.age),point,span,Vector2(1.5,0.65) if shape=="line" else Vector2.ONE,angle if shape=="line" else 0.0)
	sprite.set_meta("coherent_sources",w.Realtime.EntityRuntime.Dynamic.keys(group))
	sprite.set_meta("coherent_units",budget)
	animator.BattleVFX.sync(sprite,animator,program,shape,"field" if group.size()>1 else "flight",Vector2.ZERO,span,heading,int(row.age),minf(1.8,1.0+0.2*float(group.size()-1)))
