extends Control
const UI=preload("res://runtime/ecology/ecology_player_ui.gd")
const Training=preload("res://runtime/ecology/ecology_trainer.gd")
const LABELS=["道具","回复","精灵球","招式学习器","树果","材料","战斗道具","重要道具","Mega石"]
var world
var pocket:=3
var selected:=""
var displayed_counts:Dictionary={}
var displayed_pocket:=-1
var elapsed:=0.0
var frame:Control
var background:TextureRect
var bag_art:TextureRect
var title:Label
var list:ItemList
var detail:Label
var item_art:TextureRect
var action:Button
var close_button:Button
var tabs:Array[Button]=[]
signal closed
signal ball_selected(id:String)
func put(n:Control,p:Vector2,s:Vector2)->void:
	frame.add_child(n);n.position=p;n.size=s
func art(p:Vector2,s:Vector2)->TextureRect:
	var n:=TextureRect.new();n.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;n.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;n.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;n.mouse_filter=Control.MOUSE_FILTER_IGNORE;put(n,p,s);return n
func label(p:Vector2,s:Vector2,ink:Color,fs:int=14)->Label:
	var n:=Label.new();n.add_theme_color_override("font_color",ink);n.add_theme_font_size_override("font_size",fs);n.mouse_filter=Control.MOUSE_FILTER_IGNORE;put(n,p,s);return n
func button(p:Vector2,s:Vector2,caption:String,fn:Callable)->Button:
	var n:=Button.new();n.text=caption;n.focus_mode=Control.FOCUS_NONE;n.pressed.connect(fn)
	for state in ["normal","hover","pressed","focus","disabled"]:
		var skin:=StyleBoxTexture.new();skin.texture=UI.texture("bag/cursor")
		skin.set_texture_margin(SIDE_LEFT,10);skin.set_texture_margin(SIDE_RIGHT,10)
		skin.set_texture_margin(SIDE_TOP,5);skin.set_texture_margin(SIDE_BOTTOM,5)
		for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:skin.set_content_margin(side,3)
		skin.modulate_color=Color("d8c0d2") if state=="pressed" else Color.WHITE
		n.add_theme_stylebox_override(state,skin)
	n.add_theme_color_override("font_color",Color("42243e"));n.add_theme_color_override("font_hover_color",Color("42243e"))
	put(n,p,s);return n
func _ready()->void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	theme=UI.theme(false)
	var shade:=ColorRect.new();shade.color=Color(0,0,0,0.7);add_child(shade);shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);shade.mouse_filter=Control.MOUSE_FILTER_STOP
	frame=Control.new();add_child(frame);frame.size=Vector2(512,384);frame.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	background=art(Vector2.ZERO,Vector2(512,384))
	bag_art=art(Vector2(24,37),Vector2(128,128))
	var head:=label(Vector2(10,6),Vector2(155,24),Color.WHITE,16);head.text="背包"
	title=label(Vector2(10,177),Vector2(156,40),Color.WHITE,15);title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;title.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	for i in range(8):
		var n:=button(Vector2(8+i*20,229),Vector2(20,24),"",func():set_pocket(i+1))
		n.flat=true;n.tooltip_text=LABELS[i];tabs.append(n)
	# Ninth pocket uses the existing eighth skin; no invented bitmap.
	var mega:=button(Vector2(9,249),Vector2(76,22),"Mega石",func():set_pocket(9));mega.add_theme_font_size_override("font_size",10)
	close_button=button(Vector2(90,249),Vector2(80,22),"Tab 关闭",func():closed.emit());close_button.add_theme_font_size_override("font_size",10)
	for small in [mega,close_button]:
		for color_key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:small.add_theme_color_override(color_key,Color.WHITE)
		small.add_theme_color_override("font_outline_color",Color("42243e"));small.add_theme_constant_override("outline_size",2)
	list=ItemList.new();list.fixed_icon_size=Vector2i(24,24);list.add_theme_font_size_override("font_size",15)
	list.add_theme_constant_override("v_separation",4)
	list.add_theme_color_override("font_color",Color("42243e"));list.add_theme_color_override("font_selected_color",Color("42243e"))
	list.add_theme_stylebox_override("panel",StyleBoxEmpty.new());list.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	var cursor:=StyleBoxTexture.new();cursor.texture=UI.texture("bag/cursor");cursor.set_texture_margin(SIDE_LEFT,8);cursor.set_texture_margin(SIDE_RIGHT,8)
	list.add_theme_stylebox_override("selected",cursor);list.add_theme_stylebox_override("selected_focus",cursor)
	put(list,Vector2(185,18),Vector2(285,234));list.item_selected.connect(func(i:int):selected=str(list.get_item_metadata(i));show_detail())
	item_art=art(Vector2(11,287),Vector2(44,44))
	detail=label(Vector2(65,283),Vector2(433,65),Color("42243e"),14);detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;detail.vertical_alignment=VERTICAL_ALIGNMENT_TOP
	action=button(Vector2(353,348),Vector2(145,27),"设为投掷球",func():
		var b=Training.bag(world,Training.PLAYER)
		if b!=null and b.quantity(selected)>0 and selected in Training.Capture.BALLS:ball_selected.emit(selected)
	)
	resized.connect(layout);layout();hide();set_process(false)
func layout()->void:
	var s:=minf(size.x/512.0,size.y/384.0)*0.94
	frame.scale=Vector2.ONE*maxf(0.1,s);frame.position=(size-frame.size*frame.scale)*0.5
func open_with(w)->void:
	world=w;displayed_counts.clear();displayed_pocket=-1;elapsed=0.0
	show();layout();refresh(true);list.grab_focus();set_process(true)
func close()->void:
	set_process(false);hide();world=null;displayed_counts.clear();displayed_pocket=-1
func set_pocket(id:int)->void:
	pocket=wrapi(id,1,10);selected="";refresh(true)
func icon(id:String)->Texture2D:
	var key:="bagitem:"+id
	if not UI.textures.has(key):
		var local:String=UI.ROOT+"items/"+id+".png"
		if FileAccess.file_exists(local):return UI.texture("items/"+id)
		var path:="res://runtime/pokemon_art/items/"+id+".png"
		if not FileAccess.file_exists(path):return null
		var im:=Image.new()
		if im.load(ProjectSettings.globalize_path(path))!=OK:return null
		UI.textures[key]=ImageTexture.create_from_image(im)
	return UI.textures[key]
func refresh(force:bool=false)->void:
	if world==null:return
	# Read the authority first; unchanged frames need no bag restore, sort or texture work.
	var counts:Dictionary=world.trainers.get(Training.PLAYER,{}).get("bag",{})
	if not force and displayed_pocket==pocket and displayed_counts==counts:return
	var b=Training.bag(world,Training.PLAYER)
	displayed_counts=counts.duplicate()
	displayed_pocket=pocket
	var skin:=mini(pocket,8)
	background.texture=UI.texture("bag/bg_"+str(skin));bag_art.texture=UI.texture("bag/bag_"+str(skin))
	title.text=LABELS[pocket-1]
	list.clear()
	var rows:Array=b.pocket(pocket) if b!=null else []
	var index:=-1
	for r in rows:
		var i:=list.item_count
		list.add_item("%s  ×%d"%[r.name,r.quantity],icon(r.id));list.set_item_metadata(i,r.id)
		if selected==r.id:index=i
	if index<0 and list.item_count>0:index=0
	if index>=0:list.select(index);selected=str(list.get_item_metadata(index))
	else:selected=""
	show_detail()
func show_detail()->void:
	if world==null:return
	var b=Training.bag(world,Training.PLAYER)
	item_art.texture=icon(selected) if selected!="" else null
	action.visible=b!=null and selected in Training.Capture.BALLS and b.quantity(selected)>0
	if selected=="":
		detail.text="这个分类没有道具。"
		return
	var item:Dictionary=world.individual.catalog.get_record("items",selected)
	detail.text=str(item.get("real_description",""))
	if detail.text.is_empty():detail.text=str(item.get("real_name",selected))
func _process(delta:float)->void:
	if not visible or world==null:return
	elapsed+=delta
	if elapsed>=0.25:elapsed=0.0;refresh()
