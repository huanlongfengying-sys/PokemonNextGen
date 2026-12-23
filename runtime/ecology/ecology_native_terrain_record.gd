extends Node
## Canonical native terrain geometry. No CanvasItem, no CanvasServer
## registration, no second render material or projected geometry.
var mesh:ArrayMesh
var texture:Texture2D
var material:ShaderMaterial
var z_index:int=0
var visible:=true
func is_visible_in_tree()->bool:
 return visible and is_inside_tree() and (not get_parent() is CanvasItem or get_parent().is_visible_in_tree())
func hide()->void:visible=false
func show()->void:visible=true
