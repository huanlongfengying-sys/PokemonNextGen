extends Control
const UI=preload("res://runtime/ecology/ecology_player_ui.gd")
const Training=preload("res://runtime/ecology/ecology_trainer.gd")
const Equipment=preload("res://runtime/ecology/ecology_player_equipment.gd")
const LABELS=["道具","回复","精灵球","招式学习器","树果","材料","战斗道具","重要道具","Mega石"]
var world
var pocket:=3
var selected:=""
var displayed_counts:Dictionary={}
var equipment_state:Dictionary={}
var displayed_equipment:Dictionary={}
var displayed_pocket:=-1
var elapsed:=0.0
var frame:Control
var background:TextureRect
var tabs:Array[Button]=[]
var bag_art:TextureRect
var title:Label
var list:ItemList
var detail:Label
var item_art:TextureRect
var action:Button
var plant_action:Button
var eat_action:Button
var close_button:Button
var item_targets:PopupMenu
signal closed
signal ball_selected(id:String)
signal eat_selected(id:String)
signal equip_selected(id:String)
signal build_selected(id:String)
signal sow_selected(id:String)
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
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	theme=UI.theme(false)
	frame=Control.new();add_child(frame);frame.size=Vector2(512,384);frame.mouse_filter=Control.MOUSE_FILTER_STOP;frame.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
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
	detail=label(Vector2(65,283),Vector2(433,65),Color("42243e"),14);detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;detail.vertical_alignment=VERTICAL_ALIGNMENT_TOP;detail.max_lines_visible=3;detail.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	action=button(Vector2(353,348),Vector2(145,27),"设为投掷球",func():
		var b=Training.bag(world,Training.PLAYER)
		if b!=null and b.quantity(selected)>0 and Training.throw_supported(selected):ball_selected.emit(selected)
		elif selected in world.Realtime.TransformSkill.SpecialBattle.ORBS:
			var result:Dictionary=world.Realtime.TransformSkill.SpecialBattle.recharge(world,Training.PLAYER)
			refresh(true)
			detail.text+="\n"+("太晶珠已充能" if result.ok else "需要通电治疗设备或已勘探的太晶洞穴晶核")
		elif selected=="CROSSSEED":
			if world.Entities.Berries.convert_crossseed(world,Training.PLAYER):refresh(true)
		elif Equipment.gear(selected):equip_selected.emit(selected)
		elif selected.begins_with("ECO_BUILD_"):build_selected.emit(selected)
		elif not Training.pack_rule(world,selected).is_empty():
			var result:=Training.open_machine_pack(world,Training.PLAYER,selected)
			refresh(true)
			if result.ok:
				var labels:Array[String]=[]
				for id in result.outputs:labels.append(world.individual.catalog.display_name("items",id)+" x"+str(result.outputs[id]))
				detail.text="获得："+", ".join(labels);detail.tooltip_text=detail.text
			else:detail.text+="\n"+result.reason
		else:choose_item_target()
	)
	plant_action=button(Vector2(191,348),Vector2(155,27),"选择土地种植",func():sow_selected.emit(selected))
	plant_action.hide()
	eat_action=button(Vector2(9,348),Vector2(175,27),"训练家食用",func():eat_selected.emit(selected))
	eat_action.hide()
	item_targets=PopupMenu.new();item_targets.theme=UI.compact_theme();add_child(item_targets)
	item_targets.id_pressed.connect(func(i:int):
		if world==null:return
		var data:Dictionary=item_targets.get_item_metadata(i)
		var result:Dictionary
		if data.mode=="feed":
			result={"ok":world.Entities.Berries.feed_from_bag(world,data.item,data.uid,Training.PLAYER),"reason":"no_effect"}
		elif data.mode=="dynamax_candy":result=world.Realtime.TransformSkill.SpecialBattle.candy(world,Training.PLAYER,data.uid,data.item)
		elif data.mode=="max_soup":result=world.Realtime.TransformSkill.SpecialBattle.max_soup(world,Training.PLAYER,data.uid)
		elif data.mode=="tera_shard":result=world.Realtime.TransformSkill.SpecialBattle.change_type(world,Training.PLAYER,data.uid,data.item)
		else:result=Training.use_party_item(world,Training.PLAYER,data.uid,data.item,data.mode)
		refresh(true)
		if not result.ok:detail.text+="\n"+("暂时忙碌，请重试" if result.reason=="biology_busy" else "无法使用：目标不兼容、无效果或条件不足")
	)
	resized.connect(layout);layout();hide();set_process(false)
func choose_item_target()->void:
	var mode:=Training.party_item_mode(world,selected)
	var shard:String=world.Realtime.TransformSkill.SpecialBattle.shard_type(world,selected)
	var berry:bool=world.Entities.Berries.wild_food(selected)
	item_targets.clear()
	for uid in Training.team(world,Training.PLAYER):
		var a:Dictionary=world.animals[uid]
		if a.is_egg:continue
		var name:String=world.individual.catalog.display_name("species",a.species_id)+" Lv."+str(a.level)
		var actions:Array=[]
		if world.Realtime.TransformSkill.SpecialBattle.CANDIES.has(selected) and int(a.get("dynamax_level",0))<10:actions.append(["dynamax_candy","提升极巨等级 %d/10"%int(a.get("dynamax_level",0))])
		if selected=="MAXSOUP" and world.Realtime.TransformSkill.SpecialBattle.gmax_form(a)!="":actions.append(["max_soup","移除超极巨因子" if a.get("gigantamax_factor",false) else "获得超极巨因子"])
		if shard!="" and world.Realtime.TransformSkill.SpecialBattle.tera_type(world,a)!=shard:actions.append(["tera_shard","改变太晶属性（50枚）"])
		if mode=="evolve":
			var target:=Training.item_evolution_target(world,a,selected)
			if target!="":actions.append(["evolve","进化为 "+world.individual.catalog.display_name("species",target)])
		elif mode!="" and mode!="held":actions.append([mode,"使用"])
		if berry:actions.append(["feed","喂食"])
		if Training.can_hold(world,selected):actions.append(["held","携带" if world.Realtime.Items.has_effect(selected) else "携带（特殊效果未接入）"])
		if a.held_item!="":actions.append(["take","取回 "+world.individual.catalog.display_name("items",a.held_item)])
		for pair in actions:
			var i:=item_targets.item_count
			item_targets.add_item(name+" : "+pair[1],i)
			item_targets.set_item_metadata(i,{"uid":uid,"item":selected,"mode":pair[0]})
	if item_targets.item_count>0:item_targets.popup(Rect2i(Vector2i(get_global_mouse_position()),Vector2i(220,1)))
	else:detail.text+="\n没有合适队员（进化需先收回球内）"
func layout()->void:
	var s:=minf(0.90,minf(size.x*0.45/512.0,(size.y-76.0)/384.0))
	frame.scale=Vector2.ONE*maxf(0.1,s)
	frame.position=Vector2(maxf(8.0,size.x-frame.size.x*frame.scale.x-12.0),54.0)
func open_with(w,equipment:Dictionary={})->void:
	world=w;displayed_counts.clear();displayed_pocket=-1;elapsed=0.0
	equipment_state=equipment;displayed_equipment={}
	show();layout();refresh(true);list.grab_focus();set_process(true)
func close()->void:
	if is_instance_valid(item_targets):item_targets.hide()
	set_process(false);hide();world=null;displayed_counts.clear();displayed_pocket=-1;equipment_state={};displayed_equipment={}
func set_pocket(id:int)->void:
	pocket=wrapi(id,1,10);selected="";refresh(true)
func icon(id:String)->Texture2D:
	if Equipment.GOODS.has(id):return UI.item_icon(id)
	if id in ["ECO_WOOD","ECO_STONE","ECO_RAW_STONE","ECO_RAW_METAL","ECO_RAW_SLUDGE"] or preload("res://runtime/ecology/ecology_mineral_catalog.gd").icon(id)!="":return UI.item_icon(id)
	if world!=null and id in ["CROSSSEED","SACREDAQUA","CROSSROSE"]:return world.Entities.Berries.texture({"kind":"berry","berry_id":id})
	if world!=null and world.Entities.Berries.known(id):return world.Entities.Berries.texture({"kind":"berry","berry_id":id})
	if not UI.legacy_icon_row(id).is_empty():return UI.legacy_icon(id)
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
	if not force and displayed_pocket==pocket and displayed_counts==counts and displayed_equipment==equipment_state:return
	var b=Training.bag(world,Training.PLAYER)
	displayed_counts=counts.duplicate()
	displayed_equipment=equipment_state.duplicate(true)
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
	action.visible=b!=null and Training.throw_supported(selected) and b.quantity(selected)>0
	var crop:bool=world.Entities.Berries.known(selected) and b!=null and b.quantity(selected)>0
	var berry:bool=crop and world.Entities.Berries.wild_food(selected)
	plant_action.visible=b!=null and b.quantity(selected)>0 and world.Entities.Berries.plantable(selected)
	eat_action.visible=berry or (Equipment.usable(selected) and b!=null and b.quantity(selected)>0)
	eat_action.text="使用" if Equipment.usable(selected) else "食用"
	if b!=null and b.quantity(selected)>0 and not Training.pack_rule(world,selected).is_empty():
		action.visible=true;action.text="打开盲盒"
	elif berry and not Training.team(world,Training.PLAYER).is_empty():action.visible=true;action.text="喂食队员"
	elif b!=null and b.quantity(selected)>0 and selected in world.Realtime.TransformSkill.SpecialBattle.ORBS:
		action.visible=not world.Realtime.TransformSkill.SpecialBattle.charged(world,Training.PLAYER);action.text="太晶珠充能"
	elif b!=null and b.quantity(selected)>=world.Realtime.TransformSkill.SpecialBattle.SHARD_COST and world.Realtime.TransformSkill.SpecialBattle.shard_type(world,selected)!="" and not Training.team(world,Training.PLAYER).is_empty():
		action.visible=true;action.text="改变太晶属性"
	elif b!=null and b.quantity(selected)>0 and world.Realtime.TransformSkill.SpecialBattle.CANDIES.has(selected) and not Training.team(world,Training.PLAYER).is_empty():
		action.visible=true;action.text="提升极巨等级"
	elif selected=="MAXSOUP" and b!=null and b.quantity(selected)>0 and not Training.team(world,Training.PLAYER).is_empty():
		action.visible=true;action.text="培养超极巨因子"
	elif selected=="CROSSSEED" and b!=null and b.quantity(selected)>0:
		action.visible=true;action.text="圣水转化"
	elif Equipment.gear(selected) and b!=null and b.quantity(selected)>0:
		action.visible=true;action.text="卸下装备" if selected in equipment_state.get("slots",{}).values() else "装备到"+str(Equipment.SLOT_NAMES[Equipment.GOODS[selected].slot])
	elif selected.begins_with("ECO_BUILD_") and b!=null and b.quantity(selected)>0:
		action.visible=true;action.text="放置建筑"
	elif b!=null and b.quantity(selected)>0 and (Training.party_item_mode(world,selected)!="" or Training.can_hold(world,selected)) and not Training.team(world,Training.PLAYER).is_empty():
		action.visible=true;action.text="选择队员"
	else:action.text="设为投掷球"
	if not action.visible and Training.team(world,Training.PLAYER).any(func(uid):return world.animals[uid].held_item!=""):
		action.visible=true;action.text="取回携带道具"
	if selected=="":
		detail.text="这个分类没有道具。"
		layout()
		return
	var item:Dictionary=world.individual.catalog.get_record("items",selected)
	detail.text=str(item.get("real_description",""))
	if selected in world.Realtime.TransformSkill.SpecialBattle.ORBS:detail.text+="\n"+("已充能" if world.Realtime.TransformSkill.SpecialBattle.charged(world,Training.PLAYER) else "能量耗尽")
	elif world.Realtime.TransformSkill.SpecialBattle.shard_type(world,selected)!="":detail.text+="\n需要同属性碎块50枚。"
	if item.has("legacy_requirements"):detail.text+="\n专属学习条件与招式执行器尚未完成；不可学习。"
	var icon_row:=UI.legacy_icon_row(selected)
	if not icon_row.is_empty() and item_art.texture==null:detail.text+="\n???????????"
	if not icon_row.is_empty() and not action.visible and not eat_action.visible and not plant_action.visible and not Training.throw_supported(selected):
		detail.text+="\n已导入；当前尚无对应使用入口或合适队员。"
	if Equipment.gear(selected) and equipment_state.get("wear",{}).has(selected):
		detail.text+="\n耐久 %d/%d%s"%[equipment_state.wear[selected],Equipment.GOODS[selected].durability," · 已装备" if selected in equipment_state.slots.values() else ""]
	if selected=="CROSSSEED":detail.text+="\n不可食用；1种子 + 1圣水 → 1十字玫瑰"
	if crop and world.Entities.Berries.apricorn(selected):
		detail.text+="\n制球材料 · 可种植 · 不可直接食用"
	elif berry:
		var d:Dictionary=world.Entities.Berries.rows()[selected]
		detail.text+="\n%s\n营养 %.1f · 水分 %.1f · 果肉约 %.1fg"%[world.Entities.Berries.taste_text(selected),d.nutrition,d.hydration,d.edible_mass_g]
	if detail.text.is_empty():detail.text=str(item.get("real_name",selected))
	detail.tooltip_text=detail.text
	layout()
func _process(delta:float)->void:
	if not visible or world==null:return
	elapsed+=delta
	if elapsed>=0.25:elapsed=0.0;refresh()
