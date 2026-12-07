extends Control
## Detached, interactive party / bag / storage panel. Host calls open_with explicitly.
## This script never loads game state, grants items or registers input by itself.
const STATS := ["HP","ATTACK","DEFENSE","SPECIAL_ATTACK","SPECIAL_DEFENSE","SPEED"]
const STAT_NAMES := ["HP","攻击","防御","特攻","特防","速度"]
const ART_MANIFEST := "res://runtime/pokemon_art/manifest.json"
var state: NextGenPokemonGameState
var context_provider: Callable
var art: Dictionary={}
var texture_cache: Dictionary={}
var party_list: ItemList
var bag_list: ItemList
var box_list: ItemList
var pocket_select: OptionButton
var box_select: OptionButton
var move_select: OptionButton
var evolution_select: OptionButton
var detail: RichTextLabel
var result_label: Label
var item_detail: Label
var tabs: TabContainer
var selected_uid:=""
var selected_item:=""
var selected_box_uid:=""
var pocket_id:=1
var box_index:=0
signal closed

func open_with(model:NextGenPokemonGameState, context:Callable=Callable()) -> void:
	if model==null: return
	state=model; context_provider=context
	var parser:=JSON.new()
	if FileAccess.file_exists(ART_MANIFEST) and parser.parse(FileAccess.get_file_as_string(ART_MANIFEST))==OK and parser.data is Dictionary: art=parser.data
	if tabs==null: _build()
	visible=true
	_refresh()

func _label(parent:Container,value:String,size:int=18) -> Label:
	var l:=Label.new(); l.text=value; l.add_theme_font_size_override("font_size",size); parent.add_child(l); return l

func _button(parent:Container,value:String,action:Callable) -> Button:
	var b:=Button.new(); b.text=value; b.custom_minimum_size.y=38; b.pressed.connect(action); parent.add_child(b); return b

func _list(parent:Container) -> ItemList:
	var list:=ItemList.new(); list.size_flags_vertical=Control.SIZE_EXPAND_FILL; list.size_flags_horizontal=Control.SIZE_EXPAND_FILL; list.fixed_icon_size=Vector2i(40,40); list.add_theme_font_size_override("font_size",18); parent.add_child(list); return list

func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg:=PanelContainer.new(); bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); add_child(bg)
	var style:=StyleBoxFlat.new(); style.bg_color=Color("16232b"); style.content_margin_left=24; style.content_margin_right=24; style.content_margin_top=16; style.content_margin_bottom=16; bg.add_theme_stylebox_override("panel",style)
	var root:=VBoxContainer.new(); root.add_theme_constant_override("separation",12); bg.add_child(root)
	var header:=HBoxContainer.new(); root.add_child(header)
	var title:=_label(header,"宝可梦管理",26); title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_button(header,"关闭",func(): visible=false; closed.emit())
	tabs=TabContainer.new(); tabs.size_flags_vertical=Control.SIZE_EXPAND_FILL; root.add_child(tabs)
	var party_page:=HBoxContainer.new(); party_page.name="队伍"; tabs.add_child(party_page)
	var left:=VBoxContainer.new(); left.custom_minimum_size.x=260; party_page.add_child(left)
	party_list=_list(left); party_list.item_selected.connect(func(i:int): selected_uid=str(party_list.get_item_metadata(i)); _refresh_details())
	var order:=HBoxContainer.new(); left.add_child(order)
	_button(order,"上移",func(): _reorder(-1)); _button(order,"下移",func(): _reorder(1))
	var right:=VBoxContainer.new(); right.size_flags_horizontal=Control.SIZE_EXPAND_FILL; party_page.add_child(right)
	detail=RichTextLabel.new(); detail.bbcode_enabled=false; detail.size_flags_vertical=Control.SIZE_EXPAND_FILL; detail.add_theme_font_size_override("normal_font_size",18); right.add_child(detail)
	move_select=OptionButton.new(); right.add_child(move_select)
	_button(right,"学习待学招式",func(): _resolve_move(false)); _button(right,"放弃待学招式",func(): _resolve_move(true))
	evolution_select=OptionButton.new(); right.add_child(evolution_select)
	_button(right,"确认进化",func(): _resolve_evolution(false)); _button(right,"暂不进化",func(): _resolve_evolution(true))
	var bag_page:=HBoxContainer.new(); bag_page.name="背包"; tabs.add_child(bag_page)
	var inventory:=VBoxContainer.new(); inventory.size_flags_horizontal=Control.SIZE_EXPAND_FILL; bag_page.add_child(inventory)
	pocket_select=OptionButton.new(); inventory.add_child(pocket_select); pocket_select.item_selected.connect(func(i:int): pocket_id=pocket_select.get_item_id(i); selected_item=""; _refresh_bag())
	bag_list=_list(inventory); bag_list.item_selected.connect(func(i:int): selected_item=str(bag_list.get_item_metadata(i)); _refresh_item())
	var operations:=VBoxContainer.new(); operations.custom_minimum_size.x=300; bag_page.add_child(operations)
	item_detail=_label(operations,"请选择道具"); item_detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var target:=OptionButton.new(); target.name="Target"; operations.add_child(target); target.item_selected.connect(func(i:int): selected_uid=str(target.get_item_metadata(i)); _refresh_details())
	var replace:=OptionButton.new(); replace.name="Replace"; operations.add_child(replace); replace.add_item("不替换招式",0)
	for i in range(4): replace.add_item("招式 %d"%(i+1),i+1)
	_button(operations,"使用道具",func(): _perform(state.use_item(selected_item,selected_uid,replace.get_selected_id()-1,_context())))
	_button(operations,"给予携带",func(): _perform(state.give_held_item(selected_uid,selected_item)))
	_button(operations,"取回携带",func(): _perform(state.take_held_item(selected_uid)))
	var pc:=HBoxContainer.new(); pc.name="电脑盒子"; tabs.add_child(pc)
	var boxes:=VBoxContainer.new(); boxes.size_flags_horizontal=Control.SIZE_EXPAND_FILL; pc.add_child(boxes)
	box_select=OptionButton.new(); boxes.add_child(box_select)
	for i in range(66): box_select.add_item("盒子 %02d"%(i+1),i)
	box_select.item_selected.connect(func(i:int): box_index=box_select.get_item_id(i); selected_box_uid=""; _refresh_box())
	box_list=_list(boxes); box_list.item_selected.connect(func(i:int): selected_box_uid=str(box_list.get_item_metadata(i)))
	var pc_ops:=VBoxContainer.new(); pc_ops.custom_minimum_size.x=250; pc.add_child(pc_ops)
	_button(pc_ops,"存入已选队伍成员",func(): _perform(state.deposit(selected_uid,box_index)))
	_button(pc_ops,"取出所选宝可梦",func(): _perform(state.withdraw(box_index,selected_box_uid)))
	_button(pc_ops,"与已选队伍成员交换",func(): _perform(state.swap_with_box(state.party_ids().find(selected_uid),box_index,state.box_ids(box_index).find(selected_box_uid))))
	result_label=_label(root,"",16); result_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART

func _context() -> Dictionary:
	if context_provider.is_valid():
		var v:Variant=context_provider.call()
		if v is Dictionary: return v.duplicate(true)
	return {}

func _icon(table:String,id:String) -> Texture2D:
	var key:=table+"/"+id
	if texture_cache.has(key): return texture_cache[key]
	var entry:Dictionary=art.get(table,{}).get(id,{})
	if entry.is_empty(): return null
	var im:=Image.new()
	if im.load(ProjectSettings.globalize_path("res://"+str(entry.path)))!=OK: return null
	# Most Pokémon icons are two-frame sheets; use the first frame.
	if table=="species" and im.get_width()==im.get_height()*2: im=im.get_region(Rect2i(0,0,im.get_height(),im.get_height()))
	var texture:=ImageTexture.create_from_image(im); texture_cache[key]=texture; return texture

func _refresh() -> void:
	var ids:=state.party_ids()
	if selected_uid not in ids: selected_uid=ids[0] if not ids.is_empty() else ""
	party_list.clear()
	var target:=tabs.get_node("背包/Target") if tabs.has_node("背包/Target") else null
	# Target belongs to the operations column, locate by explicit node name.
	if target==null: target=tabs.find_child("Target",true,false)
	if target!=null: target.clear()
	for uid in ids:
		var p:=state.pokemon(uid); var s:Dictionary=p.individual; var label:="蛋" if s.is_egg else "%s  Lv.%d  %d/%d HP"%[p.display_name,s.level,s.hp,p.stats.HP]
		var idx:=party_list.add_item(label,_icon("species",str(s.species_id)) if not s.is_egg else null); party_list.set_item_metadata(idx,uid)
		if uid==selected_uid: party_list.select(idx)
		if target!=null:
			target.add_item(label); target.set_item_metadata(target.item_count-1,uid)
			if uid==selected_uid: target.select(target.item_count-1)
	var pockets:Dictionary={}
	for item in state.catalog.tables.get("items",{}).values(): pockets[int(item.get("pocket",0))]=true
	var sorted:=pockets.keys(); sorted.sort(); pocket_select.clear()
	for pocket in sorted:
		pocket_select.add_item("分类 %d"%pocket,pocket)
		if pocket==pocket_id: pocket_select.select(pocket_select.item_count-1)
	_refresh_details(); _refresh_bag(); _refresh_box()

func _refresh_details() -> void:
	detail.clear(); move_select.clear(); evolution_select.clear()
	var p:=state.pokemon(selected_uid)
	if p.is_empty(): detail.text="当前没有选中的宝可梦"; return
	var s:Dictionary=p.individual
	if s.is_egg: detail.text="蛋\n距离孵化：%d 步"%s.egg_steps; return
	var lines:Array=["%s  Lv.%d"%[p.display_name,s.level],"HP %d / %d · %s"%[s.hp,p.stats.HP,s.status],"属性："+" / ".join(p.types),"特性："+state.catalog.display_name("abilities",str(s.ability)),"性格：%s · 亲密度：%d"%[s.nature,s.happiness],"携带："+state.catalog.display_name("items",str(s.held_item)),""]
	for i in range(STATS.size()):
		var stat:String=STATS[i]; lines.append("%s：%d   IV %d   EV %d"%[STAT_NAMES[i],p.stats[stat],s.iv[stat],s.ev[stat]])
	lines.append("\n招式")
	for move in s.moves: lines.append("%s · PP %d"%[state.catalog.display_name("moves",str(move.id)),move.pp])
	for move in p.pending_moves: move_select.add_item(state.catalog.display_name("moves",str(move))); move_select.set_item_metadata(move_select.item_count-1,move)
	for evo in state.evolution_choices(selected_uid): evolution_select.add_item(state.catalog.display_name("species",str(evo.target))); evolution_select.set_item_metadata(evolution_select.item_count-1,evo.target)
	detail.text="\n".join(lines)

func _refresh_bag() -> void:
	bag_list.clear()
	for item in state.pocket(pocket_id):
		var idx:=bag_list.add_item("%s  ×%d"%[item.name,item.quantity],_icon("items",str(item.id))); bag_list.set_item_metadata(idx,item.id)
		if selected_item==str(item.id): bag_list.select(idx)
	_refresh_item()

func _refresh_item() -> void:
	var item:=state.catalog.get_record("items",selected_item)
	item_detail.text="请选择道具" if item.is_empty() or state.quantity(selected_item)==0 else "%s ×%d\n\n%s"%[item.real_name,state.quantity(selected_item),item.real_description]

func _refresh_box() -> void:
	box_list.clear()
	for uid in state.box_ids(box_index):
		var p:=state.pokemon(uid); var s:Dictionary=p.individual
		var idx:=box_list.add_item("蛋" if s.is_egg else "%s Lv.%d"%[p.display_name,s.level],_icon("species",str(s.species_id)) if not s.is_egg else null); box_list.set_item_metadata(idx,uid)
		if uid==selected_box_uid: box_list.select(idx)

func _reorder(delta:int) -> void:
	var i:=state.party_ids().find(selected_uid)
	_perform(state.reorder_party(i,i+delta))

func _resolve_move(decline:bool) -> void:
	if move_select.selected<0: return
	var move:=str(move_select.get_item_metadata(move_select.selected))
	if decline: _perform(state.resolve_pending_move(selected_uid,move,-1,true)); return
	var p:=state.pokemon(selected_uid)
	if p.individual.moves.size()<4: _perform(state.resolve_pending_move(selected_uid,move)); return
	var choice:=ConfirmationDialog.new(); choice.title="选择遗忘招式"; choice.dialog_text="选择替换的旧招式"; add_child(choice)
	var list:=OptionButton.new(); choice.add_child(list); list.position=Vector2(16,80); list.custom_minimum_size.x=260
	for old in p.individual.moves: list.add_item(state.catalog.display_name("moves",str(old.id)))
	choice.confirmed.connect(func(): _perform(state.resolve_pending_move(selected_uid,move,list.selected)); choice.queue_free())
	choice.canceled.connect(choice.queue_free); choice.popup_centered(Vector2i(340,180))

func _resolve_evolution(decline:bool) -> void:
	if evolution_select.selected<0: return
	_perform(state.resolve_evolution(selected_uid,str(evolution_select.get_item_metadata(evolution_select.selected)),decline))

func _perform(outcome:Dictionary) -> void:
	var reasons:Dictionary={"save_failed":"保存失败，未改变任何数据。","persistence_not_connected":"实时存档尚未接通。","effect_not_implemented":"该道具效果尚未迁移。","no_effect":"没有效果，道具未消耗。","item_not_owned":"没有该道具。","cannot_learn_or_replacement_required":"无法学习，或需要选择替换招式。","incompatible_move":"该宝可梦无法学习此招式。"}
	var reason:=str(outcome.get("reason",""))
	result_label.text="操作已保存。" if outcome.get("ok",false) else str(reasons.get(reason,"操作未执行："+reason))
	_refresh()
