extends RefCounted
## Original FA_Caves atlas, transported losslessly as base64 text. No
## generated replacement art; the build script can materialize its PNG.
const SOURCE="res://runtime/ecology/data/cave_native_atlas.b64.txt"
static var atlas:Texture2D
static var ice:Texture2D
static func ice_floor()->Texture2D:
	if ice==null:
		var im:=Image.load_from_file(ProjectSettings.globalize_path("res://runtime/ecology/data/ice_cave_tiles.png"))
		if im!=null and not im.is_empty():ice=ImageTexture.create_from_image(im)
	return ice
static func load_atlas()->Texture2D:
	if atlas!=null: return atlas
	var packed:String=FileAccess.get_file_as_string(SOURCE).replace("\n","").replace("\r","").strip_edges()
	if packed.is_empty(): return null
	var im:=Image.new()
	if im.load_png_from_buffer(Marshalls.base64_to_raw(packed))!=OK or im.get_width()!=256 or im.get_height()!=6368: return null
	atlas=ImageTexture.create_from_image(im)
	return atlas
static func tile(rect:Rect2i)->Texture2D:
	var texture:=load_atlas()
	if texture==null: return null
	var out:=AtlasTexture.new(); out.atlas=texture; out.region=Rect2(rect); out.filter_clip=true
	return out
static func portal(kind:String)->Texture2D:
	return tile(Rect2i(128,544,32,64) if kind=="mountain" else Rect2i(160,640,32,32))
