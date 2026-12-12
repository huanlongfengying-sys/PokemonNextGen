extends RefCounted
# Native Essentials/Deranged art, not generated placeholders. Load raw PNG
# to avoid editor/import races; reuse immutable textures within the process.
const ROOT="res://runtime/ecology/data/player_ui/"
static var textures:Dictionary={}
static var legacy_icons:Dictionary={}
static var legacy_icons_loaded:=false
static func legacy_icon_row(id:String)->Dictionary:
	if not legacy_icons_loaded:
		var source:Variant=JSON.parse_string(FileAccess.get_file_as_string("res://runtime/ecology/data/legacy_item_icons.json"))
		if source is Dictionary:legacy_icons=source.get("rows",{})
		legacy_icons_loaded=true
	return legacy_icons.get(id,{})
static func legacy_icon(id:String)->Texture2D:
	var row:=legacy_icon_row(id)
	var file:String=row.get("file","")
	if file=="":return null
	var key:="legacyitem:"+file
	if not textures.has(key):
		var im:=Image.load_from_file(ProjectSettings.globalize_path("res://runtime/pokemon_art/items/"+file))
		if im!=null and not im.is_empty():textures[key]=ImageTexture.create_from_image(im)
	return textures.get(key)
## Compact layout with the original Essentials/Deranged nine-patch artwork.
static func compact_frame_texture()->Texture2D:
	if not textures.has("choice_dp:half"):
		var source:=texture("choice_dp")
		if source==null:return null
		var im:=source.get_image()
		im.resize(24,24,Image.INTERPOLATE_NEAREST)
		textures["choice_dp:half"]=ImageTexture.create_from_image(im)
	return textures["choice_dp:half"]
static func compact_skin(tint:Color=Color.WHITE,padding:int=5)->StyleBoxTexture:
	var panel:=StyleBoxTexture.new()
	panel.texture=compact_frame_texture()
	panel.modulate_color=tint
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
		panel.set_texture_margin(side,8)
		panel.set_content_margin(side,maxi(8,padding))
	return panel
static func compact_theme()->Theme:
	var t:=theme(false)
	for kind in ["PanelContainer","PopupMenu","Window","AcceptDialog","ItemList"]:
		t.set_stylebox("panel",kind,compact_skin(Color.WHITE,7))
	for kind in ["Button","OptionButton","LineEdit"]:
		for state in ["normal","hover","pressed","disabled","focus"]:
			var tint:=Color("d2f5ff") if state=="hover" else Color("a7d6ef") if state=="pressed" or state=="focus" else Color("c2c2c2") if state=="disabled" else Color.WHITE
			t.set_stylebox(state,kind,compact_skin(tint,5))
		for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_hover_pressed_color"]:t.set_color(key,kind,Color("26374b"))
		t.set_color("font_disabled_color",kind,Color("8794a0"))
	for kind in ["Label","PopupMenu","ItemList","SpinBox"]:t.set_color("font_color",kind,Color("26374b"))
	t.set_color("font_selected_color","ItemList",Color("26374b"))
	t.set_color("font_hover_color","PopupMenu",Color("26374b"))
	t.set_color("font_placeholder_color","LineEdit",Color("63788a"))
	t.set_color("caret_color","LineEdit",Color("26374b"))
	t.set_color("selection_color","LineEdit",Color("a7d6ef"))
	t.set_color("font_selected_color","LineEdit",Color("26374b"))
	t.set_stylebox("hover","PopupMenu",compact_skin(Color("b9e6ff"),3))
	for key in ["selected","selected_focus"]:t.set_stylebox(key,"ItemList",compact_skin(Color("b9e6ff"),3))
	t.set_constant("v_separation","PopupMenu",4)
	t.set_constant("v_separation","ItemList",4)
	return t
static func dock_dialog(dialog:Window,extent:Vector2i)->void:
	dialog.borderless=true
	var root:=dialog.get_tree().root
	var viewport:Vector2i=root.size
	var size_hint:=Vector2i(mini(extent.x,viewport.x-24),mini(extent.y,viewport.y-72))
	var pos:=Vector2i(maxi(8,viewport.x-size_hint.x-12),54)
	if not root.gui_embed_subwindows:pos+=root.position
	dialog.popup(Rect2i(pos,size_hint))
static func texture(name:String)->Texture2D:
	if not textures.has(name):
		var im:=Image.new()
		if im.load(ProjectSettings.globalize_path(ROOT+name+".png"))!=OK:return null
		textures[name]=ImageTexture.create_from_image(im)
	return textures[name]
static func skin(dark:bool=false,tint:Color=Color.WHITE)->StyleBoxTexture:
	var box:=StyleBoxTexture.new()
	box.texture=texture("speech_dark" if dark else "choice_dp")
	var margin:=16 if dark else 10
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
		box.set_texture_margin(side,margin)
		box.set_content_margin(side,12 if side in [SIDE_LEFT,SIDE_RIGHT] else 8)
	box.modulate_color=tint
	return box
static func theme(dark:bool=false)->Theme:
	var t:=Theme.new();var ink:=Color("eff5fc") if dark else Color("26374b")
	t.default_font_size=14
	t.set_stylebox("panel","PanelContainer",skin(dark))
	t.set_stylebox("panel","PopupMenu",skin(dark))
	for type in ["Button","OptionButton"]:
		for state in ["normal","hover","pressed","disabled","focus"]:
			var tint:=Color("d2f5ff") if state=="hover" else Color("a7d6ef") if state=="pressed" else Color("c2c2c2") if state=="disabled" else Color.WHITE
			t.set_stylebox(state,type,skin(dark,tint))
		for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_hover_pressed_color"]:
			t.set_color(key,type,ink)
		t.set_color("font_disabled_color",type,Color("8794a0"))
	t.set_color("font_color","Label",ink)
	t.set_color("font_color","PopupMenu",ink)
	t.set_color("font_hover_color","PopupMenu",ink)
	return t
static func visual(parent:Node2D,name:String,at:Vector2,scale_value:float,tint:Color)->Sprite2D:
	var s:=Sprite2D.new();s.name=name;s.texture=texture(name);s.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	s.position=at;s.scale=Vector2.ONE*scale_value;s.modulate=tint;s.z_index=18;parent.add_child(s)
	return s
static func pulse(parent:Node2D,at:Vector2,accepted:bool=true)->Node2D:
	var fx:=Node2D.new();fx.name="MoveClickFX";fx.position=at;parent.add_child(fx)
	var tint:=Color("8befff") if accepted else Color("ff8676")
	var ring:=visual(fx,"ring",Vector2.ZERO,0.12,tint)
	var arrow:=visual(fx,"arrow",Vector2(0,-16),1.10,tint)
	arrow.rotation=PI/2.0
	var tween:=fx.create_tween().set_parallel(true)
	tween.tween_property(ring,"scale",Vector2(0.34,0.19),0.44).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(ring,"modulate:a",0.0,0.44)
	tween.tween_property(arrow,"position:y",-26.0,0.36)
	tween.tween_property(arrow,"modulate:a",0.0,0.30).set_delay(0.14)
	tween.chain().tween_callback(fx.queue_free)
	return fx
static func burst(parent:Node2D,at:Vector2,tint:Color,return_to:Variant=null)->Node2D:
	var fx:=Node2D.new();fx.name="BallBurstFX";fx.position=at;parent.add_child(fx)
	var ring:=visual(fx,"ring",Vector2.ZERO,0.10,tint)
	var flash:=visual(fx,"dazzle",Vector2.ZERO,0.10,Color.WHITE)
	var tween:=fx.create_tween().set_parallel(true)
	tween.tween_property(ring,"scale",Vector2.ONE*0.42,0.46).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(ring,"modulate:a",0.0,0.46)
	tween.tween_property(flash,"scale",Vector2.ONE*0.29,0.22)
	tween.tween_property(flash,"modulate:a",0.0,0.3)
	for i in range(6):
		var d:=Vector2.from_angle(TAU*float(i)/6.0)
		var star:=visual(fx,"star",d*4.0,0.12,tint)
		tween.tween_property(star,"position",d*29.0,0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(star,"modulate:a",0.0,0.34).set_delay(0.08)
	if return_to is Vector2:
		var ray:=visual(fx,"particle",Vector2.ZERO,0.22,tint)
		tween.tween_property(ray,"global_position",parent.to_global(return_to),0.42)
		tween.tween_property(ray,"scale",Vector2.ONE*0.08,0.42)
	tween.chain().tween_callback(fx.queue_free)
	return fx

static func body_snapshot(parent:Node2D,s:Sprite2D)->Dictionary:
	if not is_instance_valid(s) or s.texture==null:return {}
	return {"texture":s.texture,"hframes":s.hframes,"vframes":s.vframes,"frame":s.frame,"offset":s.offset,"position":parent.to_local(s.global_position),"scale":s.scale,"rotation":s.rotation}
static func ghost(parent:Node2D,body:Dictionary,tint:Color)->Sprite2D:
	if body.is_empty() or body.get("texture")==null:return null
	var s:=Sprite2D.new();s.name="CustodyBody";s.texture=body.texture;s.hframes=body.hframes;s.vframes=body.vframes;s.frame=body.frame
	s.offset=body.offset;s.position=body.position;s.scale=body.scale;s.rotation=body.rotation;s.modulate=tint;s.z_index=20
	s.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;parent.add_child(s)
	return s
# The ball sprite uses the actual closed/open Essentials frames; the
# ghost is only a snapshot of the real actor sprite at the recall receipt.
static func custody(parent:Node2D,spot:Vector2,hand:Vector2,recall:bool,closed:Texture2D,opened:Texture2D,body:Dictionary={})->Node2D:
	var fx:=Node2D.new();fx.name="BallBurstFX";parent.add_child(fx)
	var ball:=Sprite2D.new();ball.name="CustodyBall";ball.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;ball.z_index=21
	ball.texture=closed;ball.scale=Vector2.ONE*0.6
	var frame_count:=maxi(1,int(closed.get_width()/opened.get_width())) if closed!=null and opened!=null else 1
	ball.hframes=frame_count;ball.position=hand;fx.add_child(ball)
	var tint:=Color("ff777f") if recall else Color("b7ebff")
	if recall:
		if opened!=null:ball.hframes=1;ball.texture=opened
		burst(parent,spot,tint,hand)
		var ray:=visual(fx,"ray",(spot+hand)*0.5,1.0,tint)
		var distance:=spot.distance_to(hand)
		ray.rotation=(spot-hand).angle()-PI/2.0
		ray.scale=Vector2(0.17,maxf(0.04,distance/128.0));ray.modulate.a=0.85
		var tw:=fx.create_tween().set_parallel(true)
		tw.tween_property(ray,"scale:x",0.03,0.36);tw.tween_property(ray,"modulate:a",0.0,0.36)
		if not body.is_empty() and body.get("texture")!=null:
			var echo:=ghost(fx,body,Color("ffb4ba"))
			tw.tween_property(echo,"scale",body.scale*0.07,0.30).set_trans(Tween.TRANS_QUAD)
			tw.tween_property(echo,"position",spot,0.30);tw.tween_property(echo,"modulate:a",0.0,0.26).set_delay(0.04)
		tw.chain().tween_callback(func():
			if is_instance_valid(ball):ball.texture=closed;ball.hframes=frame_count;ball.frame=0
		)
		tw.tween_property(ball,"modulate:a",0.0,0.25)
		tw.tween_callback(fx.queue_free)
	else:
		var tw:=fx.create_tween()
		tw.tween_method(func(f:float):
			ball.position=hand.lerp(spot,f)+Vector2(0,-sin(f*PI)*18.0)
			ball.frame=mini(frame_count-1,int(f*frame_count))
		,0.0,1.0,0.23)
		tw.tween_callback(func():
			if is_instance_valid(ball):
				ball.position=spot
				if opened!=null:ball.hframes=1;ball.texture=opened
				burst(parent,spot,tint)
		)
		tw.tween_property(ball,"modulate:a",0.0,0.30)
		tw.tween_callback(fx.queue_free)
	return fx

static func party_icon(id:String)->Texture2D:
	var key:="icons/"+id
	var base:=texture(key)
	if base==null:return null
	if not textures.has(key+":frame"):
		var atlas:=AtlasTexture.new();atlas.atlas=base
		var first:=base.get_image().get_region(Rect2i(0,0,int(base.get_width()/2),base.get_height()))
		var crop:=first.get_used_rect()
		atlas.region=Rect2(crop) if crop.size.x>0 and crop.size.y>0 else Rect2(0,0,base.get_width()/2.0,base.get_height())
		textures[key+":frame"]=atlas
	return textures[key+":frame"]

const TYPE_ORDER=["NORMAL","FIGHTING","FLYING","POISON","GROUND","ROCK","BUG","GHOST","STEEL","QMARKS","FIRE","WATER","GRASS","ELECTRIC","PSYCHIC","ICE","DRAGON","DARK","FAIRY"]
static func type_icon(id:String)->Texture2D:
	var index:=TYPE_ORDER.find(id)
	if index<0:return null
	var key:="type:"+id
	if not textures.has(key):
		var base:=texture("types")
		if base==null:return null
		var atlas:=AtlasTexture.new();atlas.atlas=base;atlas.region=Rect2(0,index*28,64,28);textures[key]=atlas
	return textures[key]
static func item_icon(id:String)->Texture2D:
	var gear_rows:Dictionary=preload("res://runtime/ecology/ecology_player_equipment.gd").GOODS
	if gear_rows.has(id):
		if not textures.has(id):
			var im:=Image.load_from_file(ProjectSettings.globalize_path(str(gear_rows[id].get("asset","res://runtime/pokemon_art/items/"+str(gear_rows[id].icon)+".png"))))
			if im!=null and not im.is_empty():
				if id=="ECO_PLANK":
					# Preserve the original plank pixel shapes; only correct the donor's neon-green palette.
					for y in range(im.get_height()):
						for x in range(im.get_width()):
							var c:=im.get_pixel(x,y)
							if c.a>0 and c.g>c.r*1.2 and c.g>c.b*1.2:im.set_pixel(x,y,Color.from_hsv(0.09,0.57,c.v*0.82,c.a))
				textures[id]=ImageTexture.create_from_image(im)
		return textures.get(id)
	var mineral_icon:=preload("res://runtime/ecology/ecology_mineral_catalog.gd").icon(id)
	var raw:Dictionary={"ECO_RAW_METAL":"mineral_iron","ECO_RAW_STONE":"env3_rock","ECO_RAW_SLUDGE":"env17_mud","ECO_WOOD":"env9_log","ECO_STONE":"env3_rock","ECO_SHELL":"env17_shell"}
	if mineral_icon!="":raw[id]=mineral_icon
	if raw.has(id):
		if not textures.has(id):
			var im:=Image.load_from_file(ProjectSettings.globalize_path("res://runtime/ecology/data/"+str(raw[id])+".png"))
			if im!=null and not im.is_empty():textures[id]=ImageTexture.create_from_image(im)
		return textures.get(id)
	if not legacy_icon_row(id).is_empty():return legacy_icon(id)
	var local:="res://runtime/pokemon_art/items/"+id+".png"
	if FileAccess.file_exists(local):
		if not textures.has(id):
			var im:=Image.load_from_file(ProjectSettings.globalize_path(local))
			if im!=null and not im.is_empty():textures[id]=ImageTexture.create_from_image(im)
		if textures.has(id):return textures[id]
	var base:=texture("items/"+id)
	return base if base!=null else texture("ball_icon")
static func stamina_texture()->Texture2D:
	if not textures.has("stamina_tinted"):
		var im:=texture("hp").get_image().get_region(Rect2i(0,0,96,6))
		for y in range(im.get_height()):
			for x in range(im.get_width()):
				var c:=im.get_pixel(x,y)
				im.set_pixel(x,y,Color.from_hsv(0.53,c.s,c.v,c.a))
		textures["stamina_tinted"]=ImageTexture.create_from_image(im)
	return textures["stamina_tinted"]
static func status_texture(hue:float)->Texture2D:
	var key:="player_status:"+str(hue)
	if not textures.has(key):
		var im:=texture("hp").get_image().get_region(Rect2i(0,0,96,6))
		for y in range(im.get_height()):
			for x in range(im.get_width()):
				var c:=im.get_pixel(x,y)
				im.set_pixel(x,y,Color.from_hsv(maxf(0.0,hue),0.12 if hue<0 else c.s*0.8,c.v*0.38 if hue<0 else c.v,c.a))
		textures[key]=ImageTexture.create_from_image(im)
	return textures[key]
