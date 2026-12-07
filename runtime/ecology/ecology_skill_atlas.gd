extends RefCounted
## Original RPG battle-animation cells, no authored replacement sprites.
var catalog:Dictionary={}
var audio:Dictionary={}
var atlases:Dictionary={}
var cells:Dictionary={}
func _init()->void:
	var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/skill_atlas/manifest.json"))
	if raw is Dictionary: catalog=raw
	raw=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/skill_atlas/audio_manifest.json"))
	if raw is Dictionary: audio=raw
func ordered(p:Dictionary)->Array:
	var types:Array=p.get("mix",{}).keys()
	types.sort_custom(func(a,b):return p.mix[a]>p.mix[b] if p.mix[a]!=p.mix[b] else a<b)
	return types
func frame(kind:String,tick:int)->Texture2D:
	# The legacy NORMAL sheet contains rainbow scan-line discs, not
	# readable impacts. Reuse the original donor's neutral light cells.
	if kind=="NORMAL" and catalog.has("VFX_FLASH"): kind="VFX_FLASH"
	if not catalog.has(kind): return null
	var row:Dictionary=catalog[kind]; var ids:Array=row.frames
	var index:int=int(ids[posmod(tick/4,ids.size())]); var key:=kind+":"+str(index)
	if cells.has(key): return cells[key]
	if not atlases.has(kind):
		var im:=Image.new()
		if im.load(ProjectSettings.globalize_path("res://runtime/ecology/data/skill_atlas/"+kind+".png"))!=OK: return null
		atlases[kind]=im
	var im:Image=atlases[kind]
	var cols:=im.get_width()/192
	var tile:=im.get_region(Rect2i((index%cols)*192,(index/cols)*192,192,192))
	var used:=tile.get_used_rect()
	if used.size.x<=0 or used.size.y<=0: return null
	var tex:=ImageTexture.create_from_image(tile.get_region(used)); cells[key]=tex
	return tex
func apply_sprite(sprite:Sprite2D,kind:String,tick:int,point:Vector2,span:float,stretch:Vector2=Vector2.ONE,angle:float=0.0,alpha:float=1.0)->bool:
	var tex:=frame(kind,tick)
	if tex==null: sprite.hide(); return false
	sprite.texture=tex; sprite.position=point; sprite.scale=stretch*span/maxf(tex.get_width(),tex.get_height()); sprite.rotation=angle; sprite.modulate=Color(1,1,1,alpha); sprite.show()
	return true
