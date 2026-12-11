extends Node2D
## Functional UI symbol, not a creature texture, size modifier or second identity.
var duty:=""
var leader:=false
var alpha:=false
const GOLD=preload("res://runtime/pokemon_art/items/IN_C_GOLDENCROWN.png")
const SILVER=preload("res://runtime/pokemon_art/items/IN_C_SILVERCROWN.png")
static var gold_rect:=Rect2()
static var silver_rect:=Rect2()
func update_role(is_leader:bool,mission:String,is_alpha:bool=false)->void:
	if leader==is_leader and duty==mission and alpha==is_alpha: return
	leader=is_leader; duty=mission; alpha=is_alpha; queue_redraw()
static func bind_role(w,node:Node2D,a:Dictionary,tribe:Dictionary)->void:
	node.set_meta("tribe_leader",tribe.get("leader","")==a.uid)
	node.set_meta("tribe_mission",tribe.get("mission",{}).get("kind","") if tribe.get("mission",{}).get("slots",{}).has(a.uid) else "")
	node.set_meta("regional_alpha",a.has("strategic_self") and w.Tribes.Strategy.influence(w,a).active)
func _ready()->void:
	z_index=8
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	if not gold_rect.has_area():gold_rect=Rect2(GOLD.get_image().get_used_rect())
	if not silver_rect.has_area():silver_rect=Rect2(SILVER.get_image().get_used_rect())
	hide()
func _draw()->void:
	if not leader and not alpha and duty=="": return
	if duty!="":
		var tint:Color={"migration":Color("80d8fa"),"patrol":Color("8fe0a3"),"nursery_watch":Color("f5c4e3")}.get(duty,Color.WHITE)
		var pos:=Vector2(23,-5) if leader or alpha else Vector2(0,-5)
		draw_circle(pos,7.5,Color("263b36")); draw_circle(pos,6.0,tint)
		if duty=="migration":
			draw_polyline(PackedVector2Array([pos+Vector2(-4,0),pos+Vector2(4,0),pos+Vector2(0,-4),pos+Vector2(4,0),pos+Vector2(0,4)]),Color("263b36"),1.5)
		elif duty=="nursery_watch":
			draw_arc(pos,3.5,0,TAU,12,Color("263b36"),1.6)
		else:
			draw_line(pos+Vector2(0,-4),pos+Vector2(0,4),Color("263b36"),1.6); draw_line(pos+Vector2(-4,0),pos+Vector2(4,0),Color("263b36"),1.6)
	if alpha:
		draw_texture_rect_region(GOLD,Rect2(-16,-25,32,30),gold_rect)
		if leader:draw_texture_rect_region(SILVER,Rect2(-23,-8,13,12),silver_rect)
	elif leader:
		draw_texture_rect_region(SILVER,Rect2(-10,-15,20,19),silver_rect)
