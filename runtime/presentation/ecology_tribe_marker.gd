extends Node2D
## Functional UI symbol, not a creature texture, size modifier or second identity.
var duty:=""
var leader:=false
func update_role(is_leader:bool,mission:String)->void:
	if leader==is_leader and duty==mission: return
	leader=is_leader; duty=mission; queue_redraw()
func _ready()->void:
	z_index=8
	hide()
func _draw()->void:
	if not leader and duty=="": return
	if duty!="":
		var tint:Color={"migration":Color("80d8fa"),"patrol":Color("8fe0a3"),"nursery_watch":Color("f5c4e3")}.get(duty,Color.WHITE)
		var pos:=Vector2(17,-5) if leader else Vector2(0,-5)
		draw_circle(pos,7.5,Color("263b36")); draw_circle(pos,6.0,tint)
		if duty=="migration":
			draw_polyline(PackedVector2Array([pos+Vector2(-4,0),pos+Vector2(4,0),pos+Vector2(0,-4),pos+Vector2(4,0),pos+Vector2(0,4)]),Color("263b36"),1.5)
		elif duty=="nursery_watch":
			draw_arc(pos,3.5,0,TAU,12,Color("263b36"),1.6)
		else:
			draw_line(pos+Vector2(0,-4),pos+Vector2(0,4),Color("263b36"),1.6); draw_line(pos+Vector2(-4,0),pos+Vector2(4,0),Color("263b36"),1.6)
	if not leader: return
	var crown:=PackedVector2Array([Vector2(-10,-3),Vector2(-12,-11),Vector2(-5,-7),Vector2(0,-15),Vector2(5,-7),Vector2(12,-11),Vector2(10,-3),Vector2(10,2),Vector2(-10,2)])
	draw_colored_polygon(crown,Color("f9cd58"))
	var outline:=crown.duplicate(); outline.append(crown[0])
	draw_polyline(outline,Color("43321e"),2.0)
	draw_line(Vector2(-9,-2),Vector2(9,-2),Color("fff1a9"),2.0)
	draw_circle(Vector2(0,-5),2.2,Color("fff5d1"))
