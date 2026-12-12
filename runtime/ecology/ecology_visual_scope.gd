extends RefCounted
## Rendering-only visibility. Actual visible footprint, not ecology radius.
static func rect(node:CanvasItem)->Rect2:
	return node.get_canvas_transform().affine_inverse()*node.get_viewport_rect()
static func intersects(node:CanvasItem,at:Vector2,half:Vector2=Vector2.ZERO)->bool:
	if not node.is_inside_tree():return false
	var area:=rect(node)
	if half==Vector2.ZERO:return area.has_point(at)
	return area.intersects(Rect2(at-half,half*2.0))
static func body_rect(w,a:Dictionary,foot:Vector2)->Rect2:
	var v:Vector3=w.SpatialMotion.volume(a)
	var width:=maxf(12.0,v.x+3.0)
	var height:=maxf(22.0,v.z+8.0)
	return Rect2(foot-Vector2(width,height),Vector2(width*2.0,height+8.0))
## Conservative swept footprint: a caster may be outside the viewport while
## its shadow or light is still visible. Keep that influence, not the entire
## buffered section. The rectangle stays presentation-only.
static func swept_rect(bounds:Rect2,offset:Vector2)->Rect2:
	return bounds.merge(Rect2(bounds.position+offset,bounds.size))
static func sprite_rect(sprite:Sprite2D,space:Node2D,inverse:Variant=null)->Rect2:
	var local:Transform2D=space.global_transform.affine_inverse() if inverse==null else inverse
	return local*sprite.global_transform*sprite.get_rect()
static func stop_actor(node:Node2D)->void:
	var motion:Variant=node.get_meta("motion") if node.has_meta("motion") else null
	if motion is Tween and motion.is_running():motion.kill()
	for name in ["ActionParticles","MaterialHit"]:
		var fx=node.get_node_or_null(name)
		if fx!=null:fx.emitting=false
	for name in ["ActionSound","ImpactSound"]:
		var sound=node.get_node_or_null(name)
		if sound!=null:sound.stop()
	for anchor in node.get_children():
		var fx=anchor.get_node_or_null("BattleVFX")
		if fx!=null:fx.stop()
