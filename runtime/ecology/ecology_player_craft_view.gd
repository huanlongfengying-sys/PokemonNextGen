extends AcceptDialog
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
const UI=preload("res://runtime/ecology/ecology_player_ui.gd")
var game
var world
var recipes:ItemList
var selected:=""
var info:Label
var icon:TextureRect
var make_button:Button
var equip_button:Button
var repair_button:Button
var place_button:Button
var cancel_button:Button
var progress:ProgressBar
var status:Label
var slots:Dictionary={}
var elapsed:=0.0
var stamp:=""
const B=preload("res://runtime/ecology/ecology_buildings.gd")
const GROUPS=["全部","材料与食物","装备与工具","结构与通路","家具与生活","水务","能源与机关","生产与其他","特殊战斗"]
const SPECIAL_GROUP=8
var page:="craft"
var category:OptionButton
var material_filter:OptionButton
var search:LineEdit
var equip_strip:GridContainer
var body:VBoxContainer
var detail_box:VBoxContainer
var job_row:HBoxContainer
var empty_label:Label
var catalog_rows:Array=[]
var mode_tabs:Dictionary={}
func recipe_group(id:String)->int:
	var out:String=E.RECIPES[id].out
	if id.begins_with("special_"):return SPECIAL_GROUP
	if not B.TYPES.has(out):return 2 if E.gear(out) else 1
	var r:Dictionary=B.TYPES[out]
	if r.has("power") or r.has("transmission") or r.has("sensor") or r.has("actuator") or r.has("work_capacity") or r.has("mechanical_output"):return 6
	if r.has("water_capacity") or r.has("pipe") or r.has("drain") or r.has("well") or r.has("water_collect"):return 5
	if r.get("support",false) or r.has("layer") or r.has("deck") or r.has("access") or r.has("boundary") or r.has("roof_cover"):return 3
	if r.has("storage_capacity") or r.has("sleep_bonus") or r.has("rest_bonus") or r.has("inspect_actor") or r.has("inspect_local"):return 4
	return 7
func recipe_name(id:String)->String:
	var r:Dictionary=E.RECIPES[id]
	return str(r.get("name",E.GOODS.get(r.out,{}).get("name","加工遗骸石料")))
func rebuild()->void:
	if not is_instance_valid(recipes):return
	var wanted:=category.get_selected_id()
	var material:String=str(material_filter.get_item_metadata(material_filter.selected)) if page=="build" and is_instance_valid(material_filter) and material_filter.selected>=0 else ""
	var query:=search.text.strip_edges().to_lower()
	recipes.clear()
	for row in catalog_rows:
		if page=="build" and (row.group<3 or row.group==SPECIAL_GROUP):continue
		if page=="craft" and row.group>=3 and row.group!=SPECIAL_GROUP:continue
		if page=="gear" and row.group!=2:continue
		if wanted!=0 and wanted!=row.group:continue
		if material!="" and B.TYPES.get(E.RECIPES[row.id].out,{}).get("material","")!=material:continue
		if query!="" and not (str(row.name).to_lower().contains(query) or str(row.id).to_lower().contains(query)):continue
		recipes.add_item(row.name,UI.item_icon(E.RECIPES[row.id].out));recipes.set_item_metadata(recipes.item_count-1,row.id)
	var idx:=-1
	for i in range(recipes.item_count):
		if recipes.get_item_metadata(i)==selected:idx=i;break
	if idx<0 and recipes.item_count>0:idx=0
	selected=str(recipes.get_item_metadata(idx)) if idx>=0 else ""
	if idx>=0:recipes.select(idx)
	detail_box.visible=idx>=0;empty_label.visible=idx<0
	refresh(true)
func configure_mode(next:String)->void:
	page=next;title={"craft":"制作","build":"建造","gear":"装备"}.get(page,"制作")
	for key in mode_tabs:mode_tabs[key].set_pressed_no_signal(key==page)
	equip_strip.visible=page=="gear"
	material_filter.visible=page=="build";material_filter.select(0)
	category.clear()
	for i in range(GROUPS.size()):
		if i==0 or (page=="build" and i>=3 and i!=SPECIAL_GROUP) or (page=="craft" and i in [1,2,SPECIAL_GROUP]) or (page=="gear" and i==2):category.add_item(GROUPS[i],i)
	category.select(1 if page=="build" else 0)
	search.text="";selected="build_floor" if page=="build" else "plank" if page=="craft" else "";rebuild()
func select_recipe(id:String)->void:
	if not E.RECIPES.has(id):return
	var group:=recipe_group(id)
	configure_mode("build" if group>=3 and group!=SPECIAL_GROUP else "craft")
	category.select(category.get_item_index(group))
	selected=id
	rebuild()
	for i in range(recipes.item_count):
		if recipes.get_item_metadata(i)==id:recipes.select(i);recipes.ensure_current_is_visible();break
	refresh(true)
func _ready()->void:
	title="制作";ok_button_text="关闭";theme=UI.compact_theme()
	var shell:=PanelContainer.new();shell.add_theme_stylebox_override("panel",UI.compact_skin());add_child(shell)
	var scroll:=ScrollContainer.new();scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL;shell.add_child(scroll)
	var box:=VBoxContainer.new();box.size_flags_horizontal=Control.SIZE_EXPAND_FILL;box.size_flags_vertical=Control.SIZE_EXPAND_FILL;box.add_theme_constant_override("separation",5);scroll.add_child(box)
	var modes:=HBoxContainer.new();box.add_child(modes)
	for pair in [["制作","craft"],["建造","build"],["装备","gear"]]:
		var tab:=Button.new();tab.text=pair[0];tab.toggle_mode=true;tab.size_flags_horizontal=Control.SIZE_EXPAND_FILL;modes.add_child(tab)
		var target:String=pair[1];mode_tabs[target]=tab;tab.pressed.connect(func():configure_mode(target))
	equip_strip=GridContainer.new();equip_strip.columns=2;box.add_child(equip_strip)
	var strip:=equip_strip
	for slot in E.SLOTS:
		var panel:=PanelContainer.new();panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL;strip.add_child(panel)
		var col:=HBoxContainer.new();panel.add_child(col)
		var label:=Label.new();label.text=E.SLOT_NAMES[slot];label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;col.add_child(label)
		var art:=TextureRect.new();art.custom_minimum_size=Vector2(22,22);art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;art.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;col.add_child(art)
		var button:=Button.new();button.text="空";button.tooltip_text="点击卸下装备";button.pressed.connect(func():game.queue_gear("unequip",slot));col.add_child(button)
		var bar:=ProgressBar.new();bar.custom_minimum_size=Vector2(20,8);bar.size_flags_vertical=Control.SIZE_SHRINK_CENTER;bar.show_percentage=false;col.add_child(bar)
		slots[slot]={"art":art,"button":button,"bar":bar,"label":label}
	var filters:=HBoxContainer.new();box.add_child(filters)
	category=OptionButton.new();category.size_flags_horizontal=Control.SIZE_EXPAND_FILL;filters.add_child(category);category.item_selected.connect(func(_i):rebuild())
	material_filter=OptionButton.new();filters.add_child(material_filter)
	for pair in [["全部材质",""],["木材","wood"],["石材","stone"],["砖材","brick"],["铁材","iron"],["钢铁","steel"],["玻璃","glass"]]:
		material_filter.add_item(pair[0]);material_filter.set_item_metadata(material_filter.item_count-1,pair[1])
	material_filter.select(0);material_filter.item_selected.connect(func(_i):rebuild())
	search=LineEdit.new();search.placeholder_text="搜索";search.custom_minimum_size.x=80;filters.add_child(search)
	search.text_changed.connect(func(v):
		if v.strip_edges()!="":category.select(0)
		rebuild()
	)
	body=VBoxContainer.new();body.size_flags_vertical=Control.SIZE_EXPAND_FILL;body.add_theme_constant_override("separation",5);box.add_child(body)
	recipes=ItemList.new();recipes.custom_minimum_size=Vector2(180,148);recipes.fixed_icon_size=Vector2i(24,24);recipes.size_flags_vertical=Control.SIZE_EXPAND_FILL;body.add_child(recipes)
	recipes.add_theme_stylebox_override("panel",UI.compact_skin(Color("dde8f0"),3))
	recipes.item_selected.connect(func(i):selected=str(recipes.get_item_metadata(i));refresh(true))
	for id in E.RECIPES:
		catalog_rows.append({"id":id,"name":recipe_name(id),"group":recipe_group(id)})
	catalog_rows.sort_custom(func(a,b):return a.name<b.name)
	empty_label=Label.new();empty_label.text="没有匹配配方";body.add_child(empty_label)
	detail_box=VBoxContainer.new();body.add_child(detail_box)
	var right:=detail_box
	icon=TextureRect.new();icon.custom_minimum_size=Vector2(26,26);icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;icon.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;right.add_child(icon)
	info=Label.new();info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;info.custom_minimum_size.y=0;info.add_theme_font_size_override("font_size",13);right.add_child(info)
	make_button=Button.new();make_button.text="开始制作";make_button.pressed.connect(func():game.queue_gear("craft",selected));right.add_child(make_button)
	var buttons:=HBoxContainer.new();right.add_child(buttons)
	equip_button=Button.new();equip_button.text="装备";equip_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;equip_button.pressed.connect(func():game.queue_gear("equip",E.RECIPES[selected].out));buttons.add_child(equip_button)
	repair_button=Button.new();repair_button.text="修理";repair_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;repair_button.pressed.connect(func():game.queue_gear("repair",E.RECIPES[selected].out));buttons.add_child(repair_button)
	place_button=Button.new();place_button.text="放置建筑";place_button.pressed.connect(func():hide();game.begin_build(E.RECIPES[selected].out));right.add_child(place_button)
	status=Label.new();status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;box.add_child(status)
	job_row=HBoxContainer.new();box.add_child(job_row);var job:=job_row;progress=ProgressBar.new();progress.size_flags_horizontal=Control.SIZE_EXPAND_FILL;progress.custom_minimum_size.y=15;job.add_child(progress)
	cancel_button=Button.new();cancel_button.text="取消工作";cancel_button.pressed.connect(func():game.cancel_craft("已取消制作，未扣除材料"));job.add_child(cancel_button)
	get_ok_button().focus_mode=Control.FOCUS_ALL
	hide()
func open_for(g,next:String="craft")->void:
	game=g;world=g.ecology;stamp=""
	configure_mode(next)
	UI.dock_dialog(self,Vector2i(340,470))
func refresh(force:bool=false)->void:
	if game==null or world==null:return
	var state:Dictionary=game.player_equipment;var needs:Dictionary=game.player_survival;var counts:=E.counts(world)
	var job:Dictionary=game.craft_job
	var key:=str(counts)+str(state)+str(int(needs.energy))+str(job)+str(world.minute)+str(game.gear_pending)
	if not force and stamp==key:return
	stamp=key
	for slot in E.SLOTS:
		var row:=E.equipped(world,state,slot);var s:Dictionary=slots[slot]
		s.art.texture=UI.item_icon(row.id) if not row.is_empty() else null
		s.art.visible=not row.is_empty()
		s.label.text=E.SLOT_NAMES[slot]+(" · 空" if row.is_empty() else "")
		s.button.visible=not row.is_empty()
		s.button.text="空" if row.is_empty() else "卸下"
		s.button.tooltip_text="空装备槽" if row.is_empty() else row.name+" · 点击卸下"
		s.art.tooltip_text=s.button.tooltip_text
		s.button.disabled=row.is_empty() or not job.is_empty() or game.human_fight.active()
		s.bar.max_value=row.get("durability",1);s.bar.value=row.get("remaining",0)
		s.bar.tooltip_text="%d / %d"%[s.bar.value,s.bar.max_value]
		s.bar.visible=not row.is_empty()
	var r:Dictionary=E.RECIPES.get(selected,{})
	if r.is_empty():
		status.text="" if job.is_empty() else "正在工作";status.visible=not job.is_empty();job_row.visible=not job.is_empty()
		return
	var out:String=r.out;var row:Dictionary=E.GOODS.get(out,{})
	var lines:Array[String]=[]
	lines.append("%s ×%d"%[world.individual.catalog.display_name("items",out),r.quantity])
	if B.TYPES.has(out) and B.TYPES[out].has("material"):
		var spec:Dictionary=B.TYPES[out]
		lines.append("耐久 %d · 隔热 %.0f%%"%[spec.hp,float(spec.insulation)*100.0])
		if spec.has("move_cost"):lines.append("移动消耗 %.0f%%"%(float(spec.move_cost)*100.0))
		if spec.has("daylight") or spec.has("roof_daylight"):lines.append("透光材质")
	if r.get("powered",false):lines.append("需要持续供电的电子工作台")
	if selected.begins_with("special_"):
		lines.append("共鸣装配 · 石英矿与太晶洞穴提供原料")
		lines.append("进化石由对应伙伴携带" if selected.begins_with("special_stone_") else "原背包持有即可使用，不随发动消耗")
	for id in r["in"]:
		lines.append("%s %d/%d"%[world.individual.catalog.display_name("items",id),counts.get(id,0),r["in"][id]])
	var duration:int=E.station_duration(world,game.cell,r)
	if duration<int(r.minutes):lines.append("工作台加速")
	lines.append("体力 %.0f · %d 游戏分钟"%[r.energy,duration])
	if E.gear(out) and state.wear.has(out):lines.append("耐久 %d/%d"%[state.wear[out],row.durability])
	icon.texture=UI.item_icon(out)
	info.text="\n".join(lines)
	info.tooltip_text=str(row.get("description",""))
	var busy:bool=not job.is_empty() or not game.gear_pending.is_empty() or game.human_fight.active()
	var why:=E.can_work(world,state,needs,selected)
	if why=="" and not E.heat_remaining(world,game.cell,r):why="燃料剩余时间不足"
	make_button.disabled=busy or why!=""
	make_button.tooltip_text=why if why!="" else str(row.get("description","加工材料"))
	place_button.visible=game.Buildings.TYPES.has(out)
	place_button.disabled=busy or int(counts.get(out,0))<=0
	equip_button.visible=E.gear(out);equip_button.disabled=busy or not state.wear.has(out)
	equip_button.text="卸下" if E.gear(out) and state.slots.get(row.slot)==out else "装备"
	repair_button.visible=E.gear(out);repair_button.disabled=busy or E.can_work(world,state,needs,out,true)!=""
	if E.gear(out):
		var parts:Array[String]=[]
		for id in row.repair:parts.append("%s ×%d"%[world.individual.catalog.display_name("items",id),row.repair[id]])
		repair_button.tooltip_text="修理： "+"、".join(parts)+" / 5 体力 / 15分钟"
	job_row.visible=not job.is_empty();progress.visible=not job.is_empty();cancel_button.visible=not job.is_empty()
	if not job.is_empty():
		progress.max_value=maxi(1,int(job.duration));progress.value=clampi(world.minute-int(job.started),0,int(job.duration))
		status.text="正在"+("修理" if job.repair else "制作")+" "+world.individual.catalog.display_name("items",E.recipe(job.id,job.repair).out)+" · %d/%d 分钟"%[int(progress.value),int(progress.max_value)]
	else:status.text=why
	status.visible=status.text!=""
func _process(delta:float)->void:
	if not visible:return
	if game==null or world!=game.ecology or not game.region_pending.is_empty():hide();return
	elapsed+=delta
	if elapsed>=0.25:elapsed=0.0;refresh()
