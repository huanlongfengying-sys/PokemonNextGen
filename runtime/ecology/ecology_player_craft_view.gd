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
func _ready()->void:
	title="制作与装备";ok_button_text="关闭";theme=UI.theme(false)
	var shell:=PanelContainer.new();shell.add_theme_stylebox_override("panel",UI.skin(false,Color("e8f0f8")));add_child(shell)
	var scroll:=ScrollContainer.new();scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL;shell.add_child(scroll)
	var box:=VBoxContainer.new();box.size_flags_horizontal=Control.SIZE_EXPAND_FILL;box.add_theme_constant_override("separation",5);scroll.add_child(box)
	var heading:=Label.new();heading.text="训练家装备";heading.add_theme_font_size_override("font_size",17);box.add_child(heading)
	var strip:=HBoxContainer.new();box.add_child(strip)
	for slot in E.SLOTS:
		var panel:=PanelContainer.new();panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL;strip.add_child(panel)
		var col:=VBoxContainer.new();panel.add_child(col)
		var label:=Label.new();label.text=E.SLOT_NAMES[slot];label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;col.add_child(label)
		var art:=TextureRect.new();art.custom_minimum_size=Vector2(28,28);art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;art.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;col.add_child(art)
		var button:=Button.new();button.text="空";button.tooltip_text="点击卸下装备";button.pressed.connect(func():game.queue_gear("unequip",slot));col.add_child(button)
		var bar:=ProgressBar.new();bar.custom_minimum_size.y=10;bar.show_percentage=false;col.add_child(bar)
		slots[slot]={"art":art,"button":button,"bar":bar}
	var line:=HSeparator.new();box.add_child(line)
	var body:=HBoxContainer.new();body.add_theme_constant_override("separation",10);box.add_child(body)
	recipes=ItemList.new();recipes.custom_minimum_size=Vector2(205,168);recipes.fixed_icon_size=Vector2i(24,24);recipes.size_flags_vertical=Control.SIZE_EXPAND_FILL;body.add_child(recipes)
	recipes.add_theme_color_override("font_color",Color("26374b"));recipes.add_theme_color_override("font_selected_color",Color("26374b"));recipes.add_theme_stylebox_override("panel",UI.skin(false,Color("dde8f0")))
	recipes.item_selected.connect(func(i):selected=str(recipes.get_item_metadata(i));refresh(true))
	for id in E.RECIPES:
		var r:Dictionary=E.RECIPES[id]
		recipes.add_item(r.get("name",E.GOODS.get(r.out,{}).get("name","加工遗骸石料")),UI.item_icon(r.out));recipes.set_item_metadata(recipes.item_count-1,id)
	var right:=VBoxContainer.new();right.custom_minimum_size.x=220;right.size_flags_horizontal=Control.SIZE_EXPAND_FILL;body.add_child(right)
	icon=TextureRect.new();icon.custom_minimum_size=Vector2(34,34);icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;icon.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;right.add_child(icon)
	info=Label.new();info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;info.custom_minimum_size.y=85;info.add_theme_font_size_override("font_size",13);right.add_child(info)
	make_button=Button.new();make_button.text="开始制作";make_button.pressed.connect(func():game.queue_gear("craft",selected));right.add_child(make_button)
	var buttons:=HBoxContainer.new();right.add_child(buttons)
	equip_button=Button.new();equip_button.text="装备";equip_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;equip_button.pressed.connect(func():game.queue_gear("equip",E.RECIPES[selected].out));buttons.add_child(equip_button)
	repair_button=Button.new();repair_button.text="修理";repair_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;repair_button.pressed.connect(func():game.queue_gear("repair",E.RECIPES[selected].out));buttons.add_child(repair_button)
	place_button=Button.new();place_button.text="放置建筑";place_button.pressed.connect(func():hide();game.begin_build(E.RECIPES[selected].out));right.add_child(place_button)
	status=Label.new();status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;box.add_child(status)
	var job:=HBoxContainer.new();box.add_child(job);progress=ProgressBar.new();progress.size_flags_horizontal=Control.SIZE_EXPAND_FILL;progress.custom_minimum_size.y=15;job.add_child(progress)
	cancel_button=Button.new();cancel_button.text="取消工作";cancel_button.pressed.connect(func():game.cancel_craft("已取消制作，未扣除材料"));job.add_child(cancel_button)
	get_ok_button().focus_mode=Control.FOCUS_ALL
	hide()
func open_for(g)->void:
	game=g;world=g.ecology;stamp=""
	if selected=="":selected="plank";recipes.select(0)
	refresh(true);popup_centered(Vector2i(540,470));call_deferred("resize_dialog")
func resize_dialog()->void:
	var avail:Vector2i=get_tree().root.size
	size=Vector2i(mini(550,maxi(320,avail.x-40)),mini(500,maxi(230,avail.y-64)))
	if visible and get_tree().root.gui_embed_subwindows:position=(avail-size)/2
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
		s.button.text="空" if row.is_empty() else "卸下"
		s.button.tooltip_text="空装备槽" if row.is_empty() else row.name+" · 点击卸下"
		s.art.tooltip_text=s.button.tooltip_text
		s.button.disabled=row.is_empty() or not job.is_empty() or game.human_fight.active()
		s.bar.max_value=row.get("durability",1);s.bar.value=row.get("remaining",0)
		s.bar.tooltip_text="%d / %d"%[s.bar.value,s.bar.max_value]
	var r:Dictionary=E.RECIPES.get(selected,{})
	if r.is_empty():return
	var out:String=r.out;var row:Dictionary=E.GOODS.get(out,{})
	var lines:Array[String]=[]
	lines.append("%s ×%d"%[world.individual.catalog.display_name("items",out),r.quantity])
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
	progress.visible=not job.is_empty();cancel_button.visible=not job.is_empty()
	if not job.is_empty():
		progress.max_value=maxi(1,int(job.duration));progress.value=clampi(world.minute-int(job.started),0,int(job.duration))
		status.text="正在"+("修理" if job.repair else "制作")+" "+world.individual.catalog.display_name("items",E.recipe(job.id,job.repair).out)+" · %d/%d 分钟"%[int(progress.value),int(progress.max_value)]
	else:status.text="当前体力 %.0f / 100  ·  "%needs.energy+("可以制作" if why=="" else why)
func _process(delta:float)->void:
	if not visible:return
	if game==null or world!=game.ecology or not game.region_pending.is_empty():hide();return
	elapsed+=delta
	if elapsed>=0.25:elapsed=0.0;refresh()
