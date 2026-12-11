extends AcceptDialog
const Program=preload("res://runtime/ecology/ecology_skill_program.gd")
const UI=preload("res://runtime/ecology/ecology_player_ui.gd")
const EnergyView=preload("res://runtime/ecology/ecology_energy_mastery_view.gd")
var energy_view:AcceptDialog
var energy_button:=Button.new()
var quick_base:=OptionButton.new()
var quick_shape:=OptionButton.new()
var quick_mix:=OptionButton.new()
var quick_guard:=OptionButton.new()
var quick_archive:=OptionButton.new()
var quick_panel:=VBoxContainer.new()
var advanced_scroll:=VBoxContainer.new()
var content_scroll:=ScrollContainer.new()
var advanced_switch:=CheckButton.new()
var quick_icon:=TextureRect.new()
var quick_info:=Label.new()
var quick_options:Array=[]
var quick_current:Dictionary={}
var equip_button:=Button.new()
signal equip_requested
signal recipe_submitted(recipe:Dictionary)
signal chain_submitted(plan:Dictionary)
var world
var actor:Dictionary={}
var base:=OptionButton.new()
var carrier:=OptionButton.new()
var types:Array[OptionButton]=[]
var shares:Array[SpinBox]=[]
var fan:=OptionButton.new()
var delay:=SpinBox.new()
var output_scale:=SpinBox.new()
var brace_scale:=SpinBox.new()
var output_quote:=Label.new()
var formation_toggle:=CheckBox.new()
var compression:=SpinBox.new()
var spin_rate:=SpinBox.new()
var shear_rate:=SpinBox.new()
var release_tick:=SpinBox.new()
var world_throw:=CheckBox.new()
var pulse_count:=SpinBox.new()
var pulse_gap:=SpinBox.new()
var pulse_start:=SpinBox.new()
var pulse_curve:=OptionButton.new()
var fork_after:=SpinBox.new()
var merge_after:=SpinBox.new()
var coalesce_toggle:=CheckButton.new()
var couple_toggle:=CheckButton.new()
var fan_dialog:=AcceptDialog.new()
var fan_text:=TextEdit.new()
var fan_status:=Label.new()
var condition:=OptionButton.new()
var observation_trigger:=OptionButton.new()
var release_guard_dialog:=AcceptDialog.new()
var release_guard_text:=TextEdit.new()
var material_toggle:=CheckButton.new()
var reaction_interval:=SpinBox.new()
var structural_toggle:=CheckButton.new()
var preview:=Label.new()
var archive:=OptionButton.new()
var chain_mode:=OptionButton.new()
var chain_length:=SpinBox.new()
var chain_box:=VBoxContainer.new()
var chain_recipes:Array[OptionButton]=[]
var chain_guards:Array[OptionButton]=[]
var chain_submit:=Button.new()
var tree_dialog:=AcceptDialog.new()
var tree_view:=Tree.new()
var tree_recipe:=OptionButton.new()
var tree_guard:=OptionButton.new()
var tree_hint:=Label.new()
var guard_dialog:=AcceptDialog.new()
var guard_text:=TextEdit.new()
var tree_plan:Dictionary={}
var tree_path:Array=[]
var loading_tree:=false
var loading:=false
var preserved_split:Array=[]
var vm_dialog:=AcceptDialog.new()
var vm_text:=TextEdit.new()
var vm_target:=OptionButton.new()
var vm_status:=Label.new()
var vm_code:Array=[]
var fusion_code:Array=[]
var vm_button:=Button.new()
var payload_code:Array=[]
var sensory_policy_text:=LineEdit.new()
var payload_dialog:=AcceptDialog.new()
var payload_target:=OptionButton.new()
var payload_text:=TextEdit.new()
var payload_status:=Label.new()
var payload_button:=Button.new()
var multi_toggle:=CheckButton.new()
var delivery_policy:Dictionary={}
var morph_policy:Dictionary={"factor":125,"duration":10}
var morph_editing:=false
var form_picker:=OptionButton.new()
var support_toggle:=CheckBox.new()
var delivery_hint:=Label.new()
var delivery_presets:HFlowContainer
var delivery_dialog:=AcceptDialog.new()
var delivery_target:=OptionButton.new()
var delivery_text:=TextEdit.new()
var delivery_status:=Label.new()
var delivery_button:=Button.new()
var space_direction:=OptionButton.new()
var space_distance:=SpinBox.new()
var space_phase:=SpinBox.new()
func _ready()->void:
	title="招式研发"; min_size=Vector2i(320,230); ok_button_text="开始研发"
	theme=UI.theme()
	var backdrop:=PanelContainer.new();backdrop.theme=theme;backdrop.add_theme_stylebox_override("panel",UI.skin());add_child(backdrop)
	# The dialogue's confirmation row belongs to AcceptDialog, outside the
	# scrollable content. Large recipes and short viewports cannot push it
	# past the screen edge.
	backdrop.add_child(content_scroll)
	content_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	content_scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	content_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	var shell:=VBoxContainer.new();shell.theme=theme;shell.add_theme_constant_override("separation",7);shell.size_flags_horizontal=Control.SIZE_EXPAND_FILL;content_scroll.add_child(shell)
	get_ok_button().custom_minimum_size=Vector2(142,34)
	quick_info.add_theme_font_size_override("font_size",17)
	var head:=HBoxContainer.new();shell.add_child(head)
	quick_icon.custom_minimum_size=Vector2(48,48);quick_icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;quick_icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;quick_icon.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;head.add_child(quick_icon)
	quick_info.size_flags_horizontal=Control.SIZE_EXPAND_FILL;quick_info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;head.add_child(quick_info)
	energy_button.text="能量";head.add_child(energy_button);energy_button.pressed.connect(open_energy)
	advanced_switch.text="高级调配";head.add_child(advanced_switch)
	shell.add_child(quick_panel)
	row(quick_panel,"身体 / 技术",quick_base);row(quick_panel,"物理 / 形态",quick_shape);row(quick_panel,"能量组合",quick_mix);row(quick_panel,"触发条件",quick_guard);row(quick_panel,"研发记录",quick_archive)
	for name in ["自由释放","靠近目标","未被束缚","已被束缚"]:quick_guard.add_item(name)
	quick_base.item_selected.connect(func(_i):quick_shapes())
	quick_shape.item_selected.connect(func(_i):quick_mixes())
	quick_mix.item_selected.connect(func(i):quick_apply(i))
	quick_guard.item_selected.connect(func(i):
		if i<4:condition.select(i)
		refresh())
	quick_archive.item_selected.connect(func(i):
		if i>0:load_archive(i);quick_sync())
	shell.add_child(advanced_scroll);advanced_scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var v:=VBoxContainer.new();advanced_scroll.add_child(v);v.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	advanced_switch.toggled.connect(func(on):
		advanced_scroll.visible=on;quick_panel.visible=not on;content_scroll.scroll_vertical=0;call_deferred("resize_editor")
		if not on:quick_sync())
	advanced_scroll.hide()
	row(v,"基础技术",base); row(v,"载体",carrier); row(v,"已研究配方",archive)
	output_scale.min_value=100;output_scale.max_value=600;output_scale.step=25;output_scale.value=100;output_scale.suffix="%"
	row(v,"总输出倍率",output_scale);v.add_child(output_quote)
	output_scale.value_changed.connect(func(_x):refresh())
	brace_scale.min_value=0;brace_scale.max_value=60;brace_scale.step=10;brace_scale.suffix="%"
	row(v,"阶段抗冲击",brace_scale);brace_scale.value_changed.connect(func(_x):refresh())
	formation_toggle.text="附着部位能量球";row(v,"能量形态",formation_toggle)
	compression.min_value=25;compression.max_value=100;compression.step=5;compression.value=50;compression.suffix="%"
	spin_rate.min_value=0;spin_rate.max_value=1800;spin_rate.step=100;spin_rate.value=900;spin_rate.suffix=" rpm"
	row(v,"压缩后半径比例",compression);row(v,"内部旋转速度",spin_rate)
	shear_rate.min_value=0;shear_rate.max_value=100;shear_rate.step=5;shear_rate.suffix="%";row(v,"内外层流速差",shear_rate);shear_rate.value_changed.connect(func(_x):refresh())
	release_tick.min_value=0;release_tick.max_value=12;release_tick.step=1;release_tick.suffix=" 帧"
	row(v,"投掷时机（0为接触）",release_tick)
	world_throw.text="独立飞行（战斗结束后保留）";row(v,"投掷物",world_throw)
	world_throw.toggled.connect(func(_on):refresh())
	release_tick.value_changed.connect(func(_x):refresh())
	formation_toggle.toggled.connect(func(on):
		if on:brace_scale.set_value_no_signal(0)
		refresh())
	compression.value_changed.connect(func(_x):refresh());spin_rate.value_changed.connect(func(_x):refresh())
	for control in [pulse_count,pulse_gap,pulse_start]:control.step=1
	pulse_count.min_value=1;pulse_count.max_value=Program.Delivery.MAX_STREAM_SLOTS;pulse_count.value=1
	pulse_gap.min_value=1;pulse_gap.max_value=58;pulse_gap.value=10;pulse_gap.suffix=" 帧"
	pulse_start.min_value=1;pulse_start.max_value=58;pulse_start.value=7;pulse_start.suffix=" 帧"
	row(v,"周期触发次数",pulse_count);row(v,"触发间隔",pulse_gap);row(v,"首触发时间",pulse_start)
	for name in ["均匀输出","前强后弱","前弱后强","自定义比例"]:pulse_curve.add_item(name)
	row(v,"输出曲线",pulse_curve)
	pulse_curve.item_selected.connect(func(_i):apply_pulse_controls())
	for control in [pulse_count,pulse_gap,pulse_start]:control.value_changed.connect(func(_x):apply_pulse_controls())
	var energy_scroll:=ScrollContainer.new(); energy_scroll.custom_minimum_size.y=110; v.add_child(energy_scroll)
	var energy_rows:=VBoxContainer.new(); energy_rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL; energy_scroll.add_child(energy_rows)
	for i in range(Program.TYPES.size()):
		var h:=HBoxContainer.new(); var t:=OptionButton.new(); var s:=SpinBox.new()
		s.min_value=0; s.max_value=100; s.step=5; t.size_flags_horizontal=Control.SIZE_EXPAND_FILL; h.add_child(t); h.add_child(s)
		row(energy_rows,"属性 %d / %%"%(i+1),h); types.append(t); shares.append(s)
		t.item_selected.connect(func(_i):refresh()); s.value_changed.connect(func(_x):refresh())
	fan.add_item("单一载体"); fan.add_item("双分支（50/50）"); fan.add_item("三分支（25/50/25）"); fan.add_item("四分支"); fan.add_item("五分支"); fan.add_item("六分支");
	for n in range(7,Program.Delivery.MAX_BRANCHES+1): fan.add_item("%d分支（动态）"%n)
	row(v,"分裂",fan)
	delay.min_value=0; delay.max_value=20; delay.step=1; row(v,"释放延迟 / 帧",delay)
	fork_after.min_value=0; fork_after.max_value=20; fork_after.step=1; row(v,"飞行后分裂 / 帧",fork_after); fork_after.value_changed.connect(func(_x):refresh())
	merge_after.min_value=0; merge_after.max_value=45; merge_after.step=1; row(v,"合流 / 帧（须实际相遇）",merge_after); merge_after.value_changed.connect(func(_x):refresh())
	coalesce_toggle.text="根据真实轨迹自动分合"; row(v,"动态拓扑",coalesce_toggle)
	coalesce_toggle.toggled.connect(func(on):
		if on: fork_after.value=0; merge_after.value=0
		else: couple_toggle.set_pressed_no_signal(false)
		fork_after.editable=not on; merge_after.editable=not on; refresh())
	couple_toggle.text="碰撞后按剩余能量融合"; row(v,"跨施术者融合",couple_toggle)
	couple_toggle.toggled.connect(func(on):
		if on:
			coalesce_toggle.set_pressed_no_signal(true)
			fork_after.value=0; merge_after.value=0
			fork_after.editable=false; merge_after.editable=false
		refresh())
	var fan_edit:=Button.new(); fan_edit.text="高级分裂树 / 分支参数"; v.add_child(fan_edit); fan_edit.pressed.connect(open_fan)
	setup_fan()
	for label in ["无条件","48像素内","未被束缚","已被束缚"]: condition.add_item(label)
	row(v,"释放条件",condition)
	observation_trigger.add_item("物理接触");observation_trigger.set_item_metadata(0,"")
	for mode in Program.Operations.OBSERVATION_TRIGGERS:
		observation_trigger.add_item(Program.Operations.OBSERVATION_TRIGGERS[mode])
		observation_trigger.set_item_metadata(observation_trigger.item_count-1,mode)
	row(v,"效果触发",observation_trigger);observation_trigger.item_selected.connect(func(_i):refresh())
	sensory_policy_text.placeholder_text='{"duration":100,"offset":[64,0],"channels":["vision"]}'
	row(v,"幻象参数（JSON）",sensory_policy_text);sensory_policy_text.text_changed.connect(func(_s):refresh())
	for direction in Program.SpaceSkill.MODES:
		space_direction.add_item({"toward":"朝向目标","away":"背离目标","left":"左侧","right":"右侧"}[direction])
		space_direction.set_item_metadata(space_direction.item_count-1,direction)
	space_distance.min_value=16; space_distance.max_value=96; space_distance.step=8; space_distance.value=64
	space_phase.min_value=0; space_phase.max_value=48; space_phase.step=1
	row(v,"空间方向",space_direction); row(v,"瞬移距离 / 像素",space_distance); row(v,"相位时长 / 帧",space_phase)
	space_direction.item_selected.connect(func(_i):refresh()); space_distance.value_changed.connect(func(_x):refresh()); space_phase.value_changed.connect(func(_x):refresh())
	var guard_button:=Button.new(); guard_button.text="编辑释放感知条件"; v.add_child(guard_button)
	add_child(release_guard_dialog); release_guard_dialog.title="释放感知条件"; release_guard_dialog.min_size=Vector2i(510,260)
	release_guard_text.custom_minimum_size=Vector2(470,200); release_guard_dialog.add_child(release_guard_text)
	guard_button.pressed.connect(func():
		release_guard_text.text=JSON.stringify(release_guard_value() if condition.selected>0 else {"op":"eq","metric":"visible","value":1},"  ",true)
		release_guard_dialog.popup_centered())
	release_guard_text.text_changed.connect(func():release_guard_dialog.get_ok_button().disabled=not Program.release_guard_valid(JSON.parse_string(release_guard_text.text)))
	release_guard_dialog.confirmed.connect(func():
		var value:Variant=JSON.parse_string(release_guard_text.text)
		if Program.release_guard_valid(value): set_release_guard(value); refresh())
	material_toggle.text="按真实材料性质反应"; row(v,"能量材料化",material_toggle); material_toggle.toggled.connect(func(_on):refresh())
	structural_toggle.text="递归结构组合";row(v,"物理组合",structural_toggle);structural_toggle.toggled.connect(func(_x):refresh())
	reaction_interval.min_value=0; reaction_interval.max_value=60; reaction_interval.step=1; row(v,"反应间隔 / 帧（0为即时）",reaction_interval); reaction_interval.value_changed.connect(func(_x):refresh())
	v.add_child(preview); preview.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	base.item_selected.connect(func(_i): output_scale.set_value_no_signal(100);brace_scale.set_value_no_signal(0);formation_toggle.set_pressed_no_signal(false);world_throw.set_pressed_no_signal(false); populate_carriers(); refresh()); carrier.item_selected.connect(func(_i):refresh()); fan.item_selected.connect(func(_i):preserved_split=[]; refresh()); delay.value_changed.connect(func(_x):refresh()); condition.item_selected.connect(func(_i):refresh())
	archive.item_selected.connect(load_archive); confirmed.connect(submit)
	chain_mode.add_item("顺序"); chain_mode.add_item("条件选择"); row(v,"技能链模式",chain_mode)
	chain_length.min_value=2; chain_length.max_value=8; chain_length.step=1; chain_length.value=2; row(v,"指令数",chain_length)
	var scroll:=ScrollContainer.new(); scroll.custom_minimum_size.y=140; scroll.add_child(chain_box); v.add_child(scroll); chain_box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for i in range(8):
		var h:=HBoxContainer.new(); var r:=OptionButton.new(); var g:=OptionButton.new()
		r.size_flags_horizontal=Control.SIZE_EXPAND_FILL; h.add_child(r); h.add_child(g); chain_box.add_child(h)
		for label in Program.Operations.GUARD_NAMES: g.add_item(label)
		chain_recipes.append(r); chain_guards.append(g); r.item_selected.connect(func(_i):refresh_chain()); g.item_selected.connect(func(_i):refresh_chain())
	chain_submit.text="保存技能链"; v.add_child(chain_submit); chain_submit.pressed.connect(func():chain_submitted.emit(chain_draft()))
	chain_length.value_changed.connect(func(_x):refresh_chain()); chain_mode.item_selected.connect(func(_i):refresh_chain())
	var advanced:=Button.new(); advanced.text="高级技能树"; v.add_child(advanced); advanced.pressed.connect(open_tree)
	setup_tree()
	vm_button.text="轨迹指令"; v.add_child(vm_button); vm_button.pressed.connect(open_vm)
	setup_vm()
	payload_button.text="效果配方"; v.add_child(payload_button); payload_button.pressed.connect(open_payload)
	setup_payload()
	multi_toggle.text="各分支独立命中"; v.add_child(multi_toggle); multi_toggle.toggled.connect(func(_v):refresh())
	delivery_button.text="触发与递送"; v.add_child(delivery_button); delivery_button.pressed.connect(open_delivery)
	setup_delivery()
	preview.reparent(shell);preview.custom_minimum_size.y=48
	equip_button.text="装备已掌握招式";shell.add_child(equip_button);equip_button.pressed.connect(func():equip_requested.emit();refresh())
func sync_pulse_controls()->void:
	var simple:bool=delivery_policy.is_empty() or delivery_policy.get("mode")=="pulse" and not delivery_policy.has("detach") and not delivery_policy.has("targets")
	pulse_count.editable=simple;pulse_gap.editable=simple;pulse_start.editable=simple;pulse_curve.disabled=not simple
	pulse_count.set_value_no_signal(delivery_policy.get("count",1) if simple else 1)
	pulse_gap.set_value_no_signal(delivery_policy.get("interval",10) if simple else 10)
	pulse_start.set_value_no_signal(delivery_policy.get("start",7) if simple else 7)
	var weights:Array=delivery_policy.get("weights",[])
	pulse_curve.select(0 if weights.is_empty() else 1 if weights==curve_weights(weights.size(),true) else 2 if weights==curve_weights(weights.size(),false) else 3)
static func curve_weights(count:int,front:bool)->Array:
	var weights:Array=[];var prefix:=0;var total:=count*(count+1)/2
	var floor_share:=1 if count>4 else 0
	var pool:=100-count*floor_share
	for i in range(count):
		var old:=prefix
		prefix+=count-i if front else i+1
		weights.append(floor_share+floori(float(pool)*prefix/total)-floori(float(pool)*old/total))
	return weights
func apply_pulse_controls()->void:
	if loading:return
	if pulse_count.value==1:
		delivery_policy={}
		if fan.selected<=0:multi_toggle.set_pressed_no_signal(false)
	else:
		var count:=int(pulse_count.value)
		var dense:bool=count>4 or pulse_gap.value==1
		var minimum_gap:=1 if dense else 2
		var start:=mini(int(pulse_start.value),60-minimum_gap*(count-1))
		pulse_start.set_value_no_signal(start)
		var interval:=mini(int(pulse_gap.value),floori(float(60-start)/(count-1)))
		pulse_gap.set_value_no_signal(interval)
		var prior_weights:Array=delivery_policy.get("weights",[])
		delivery_policy={"mode":"pulse","start":start,"interval":interval,"count":count}
		if dense:delivery_policy.stream=true
		if pulse_curve.selected in [1,2]:delivery_policy.weights=curve_weights(count,pulse_curve.selected==1)
		elif pulse_curve.selected==3:
			if prior_weights.size()==count:delivery_policy.weights=prior_weights
			else:pulse_curve.select(0)
		multi_toggle.set_pressed_no_signal(true)
	refresh()
func open_energy()->void:
	if world==null or actor.is_empty():return
	if not is_instance_valid(energy_view):energy_view=EnergyView.new();add_child(energy_view)
	var p:=draft();var t:String=str(p.mix.keys()[0]) if not p.get("mix",{}).is_empty() else ""
	energy_view.open_for(world,actor,t)
func resize_editor()->void:
	var avail:Vector2i=get_tree().root.size
	var desired:=Vector2i(mini(580,maxi(320,avail.x-40)),mini(540 if advanced_switch.button_pressed else 460,maxi(230,avail.y-64)))
	size=desired
	if visible and get_tree().root.gui_embed_subwindows:position=(avail-size)/2
func quick_choices()->Array:
	if quick_current.is_empty() or quick_options.has(quick_current):return quick_options
	var choices:=quick_options.duplicate();choices.push_front(quick_current);return choices
func quick_shapes()->void:
	quick_shape.clear()
	if quick_base.selected<0:return
	var id:Variant=quick_base.get_selected_metadata()
	var seen:Dictionary={}
	for p in quick_choices():
		if p.base!=id or seen.has(p.carrier):continue
		seen[p.carrier]=true
		quick_shape.add_item({"body_contact":"身体接触","part_contact":"部位攻击","ball":"能量球","line":"能量流","net":"能量网","cloud":"扩散","compound":"复合","self_boost":"强化","self_heal":"恢复","area":"范围","barrier":"屏障","sound":"声音"}.get(p.carrier,p.carrier));quick_shape.set_item_metadata(quick_shape.item_count-1,p.carrier)
	quick_mixes()
func quick_mixes()->void:
	quick_mix.clear()
	if quick_base.selected<0 or quick_shape.selected<0:return
	for p in quick_choices():
		if p.base!=quick_base.get_selected_metadata() or p.carrier!=quick_shape.get_selected_metadata():continue
		var caption:Array[String]=[]
		for t in p.mix:caption.append("%s %d%%"%[Program.TYPE_NAMES.get(t,t),int(p.mix[t])])
		var icon:Texture2D=UI.type_icon(str(p.mix.keys()[0])) if not p.mix.is_empty() else null
		var desc:=" + ".join(caption)+(" · %d分支"%p.split.size() if p.has("split") else "")
		if p==quick_current and not quick_options.has(p):desc+=" · 当前自定义"
		quick_mix.add_icon_item(icon,desc)
		quick_mix.set_item_metadata(quick_mix.item_count-1,p)
	if quick_mix.item_count>0 and not loading:quick_apply(0)
func quick_apply(i:int)->void:
	if i<0 or i>=quick_mix.item_count:return
	var selected_guard:Variant=release_guard_value()
	loading=true;set_recipe(quick_mix.get_item_metadata(i));set_release_guard(selected_guard);loading=false;refresh()
func quick_sync()->void:
	var was_loading:=loading;loading=true
	var current:=draft()
	quick_current=current
	quick_base.clear();quick_archive.clear()
	for i in range(archive.item_count):quick_archive.add_item(archive.get_item_text(i))
	var seen:Dictionary={}
	for p in quick_choices():
		if seen.has(p.base):continue
		seen[p.base]=true
		for i in range(base.item_count):
			if base.get_item_metadata(i)==p.base:
				quick_base.add_item(base.get_item_text(i));quick_base.set_item_metadata(quick_base.item_count-1,p.base);break
	if not current.is_empty():select_meta(quick_base,current.base)
	quick_shapes()
	if not current.is_empty():
		select_meta(quick_shape,current.carrier);quick_mixes()
		for i in range(quick_mix.item_count):
			if current==quick_mix.get_item_metadata(i):quick_mix.select(i);break
	while quick_guard.item_count>4:quick_guard.remove_item(quick_guard.item_count-1)
	if condition.selected>=4:quick_guard.add_item("自定义条件（高级）")
	quick_guard.select(clampi(condition.selected,0,quick_guard.item_count-1))
	loading=was_loading

func row(v:VBoxContainer,title_text:String,c:Control)->void:
	var h:=HBoxContainer.new(); var l:=Label.new(); l.text=title_text; l.custom_minimum_size.x=132; h.add_child(l); c.size_flags_horizontal=Control.SIZE_EXPAND_FILL; h.add_child(c); v.add_child(h)
func open_for(w,a:Dictionary)->void:
	world=w; actor=a; loading=true; preserved_split=[]; vm_code=[]; fusion_code=[]; payload_code=[]; delivery_policy={};morph_policy={"factor":125,"duration":10}; multi_toggle.button_pressed=false; base.clear(); archive.clear(); archive.add_item("新配方")
	var known:Dictionary={"NORMAL":true}
	var physical:bool=a.get("species_id","")=="HUMAN"
	for k in Program.energy_types(w,a): known[k]=true
	for slot in a.moves:
		var r:Dictionary=w.individual.catalog.get_record("moves",slot.id)
		if Program.FORMS.has(slot.id) and (not physical or Program.Human.physical_recipe(Program.native_recipe(w,str(slot.id)))): base.add_item(str(r.get("real_name",slot.id))); base.set_item_metadata(base.item_count-1,slot.id)
		if r.get("type","") in Program.TYPES and not Program.Energy.blocked(w,a,r.type): known[r.type]=true
	for move in Program.Capability.available_bases(a,w):
		var part:=Program.Capability.part_for(move)
		var label:String={"mouth":"嘴部","beak":"鸟喙","wing":"翅膀","claw":"爪","tail":"尾巴","talon":"趾爪","body":"身体","hand":"拳击","foot":"踢击"}.get(part,part)
		base.add_item("生理能量释放" if move==Program.Capability.ID else "生理强化" if move==Program.Capability.BOOST else "生理恢复" if move==Program.Capability.HEAL else "空间与相位操作" if move==Program.Capability.SPACE else "身体形体变化" if move==Program.Capability.MORPH else "生理部位攻击 · "+label)
		base.set_item_metadata(base.item_count-1,move)
	if not physical and Program.Capability.ID not in Program.Capability.available_bases(a,w) and Program.Capability.candidates(a,world).filter(func(x):return Program.payload_allowed(x.base)).size()>=2:
		base.add_item("复合执行器"); base.set_item_metadata(base.item_count-1,Program.Capability.ID)
	for t in types:
		t.clear(); t.add_item("无"); t.set_item_metadata(0,"")
		for k in Program.TYPES:
			if known.has(k): t.add_item(Program.TYPE_NAMES[k]); t.set_item_metadata(t.item_count-1,k)
	for r in Program.records(a).values():
		if physical and not Program.Human.physical_recipe(r.recipe):continue
		archive.add_item(Program.describe(r.recipe)+" · %d/%d"%[r.hits,Program.MASTERY_HITS]); archive.set_item_metadata(archive.item_count-1,r.recipe)
	for i in range(types.size()): types[i].select(0); shares[i].value=0
	reaction_interval.value=0;structural_toggle.set_pressed_no_signal(false)
	fan.select(0); delay.value=0; fork_after.value=0; merge_after.value=0; condition.select(0); archive.select(0); coalesce_toggle.set_pressed_no_signal(false); couple_toggle.set_pressed_no_signal(false)
	output_scale.set_value_no_signal(100);brace_scale.set_value_no_signal(0);formation_toggle.set_pressed_no_signal(false);sync_pulse_controls();populate_carriers()
	var options:=Program.candidates(w,a)
	quick_options=options.filter(func(p):return not p.is_empty() and Program.knows(w,a,p) and not p.has("vm") and (p.base!="TACKLE" or p.mix.size()>1))
	if a.has("skill_research") and (not physical or Program.Human.physical_recipe(a.skill_research.recipe)): set_recipe(a.skill_research.recipe)
	elif not options.is_empty(): set_recipe(options[0])
	populate_chain()
	var human:bool=physical
	quick_icon.texture=UI.texture("star") if human or a.species_id=="HUMAN" else UI.party_icon(str(a.species_id))
	quick_info.text=("人类 · 普通 / 格斗物理招式" if human else world.Profiles.name_of(a.species_id)+" · 招式研发")
	energy_button.visible=not human
	advanced_switch.set_pressed_no_signal(false);advanced_scroll.hide();quick_panel.show();quick_sync()
	loading=false; refresh(); refresh_chain();content_scroll.scroll_vertical=0;resize_editor();popup_centered(size);call_deferred("resize_editor")
func populate_carriers()->void:
	carrier.clear()
	if base.selected<0: return
	var move:String=base.get_selected_metadata()
	for form in [Program.FORMS[move],"ball","line","net","cloud"]:
		if not Program.shape_allowed(move,form) or (form!=Program.FORMS[move] and not Program.shape_known(actor,form)): continue
		if move==Program.Capability.ID and form not in Program.w_profile(actor).get("techniques",[]): continue
		if carrier.item_count>0 and carrier.get_item_metadata(0)==form: continue
		carrier.add_item(str({"line":"射线","ball":"球体","net":"能量网","cloud":"扩散云团","body_contact":"身体接触","part_contact":"部位接触","self_boost":"强化","self_heal":"恢复","area":"范围","barrier":"屏障","sound":"声音","self_space":"空间移动"}.get(form,form))); carrier.set_item_metadata(carrier.item_count-1,form)
	if move==Program.Capability.ID and Program.Capability.candidates(actor,world).filter(func(x):return Program.payload_allowed(x.base)).size()>=2:
		carrier.add_item("复合执行器"); carrier.set_item_metadata(carrier.item_count-1,"compound")
func select_meta(o:OptionButton,value:Variant)->void:
	for i in range(o.item_count):
		if o.get_item_metadata(i)==value: o.select(i); return
func release_guard_value()->Variant:
	return condition.get_selected_metadata() if condition.selected>=4 else ["","near","unbound","bound"][maxi(0,condition.selected)]
func set_release_guard(value:Variant)->void:
	while condition.item_count>4: condition.remove_item(condition.item_count-1)
	if value is Dictionary:
		condition.add_item("组合感知"); condition.set_item_metadata(condition.item_count-1,value.duplicate(true)); condition.select(condition.item_count-1)
	else: condition.select(["","near","unbound","bound"].find(value))
func set_recipe(p:Dictionary)->void:
	select_meta(base,p.base); populate_carriers(); select_meta(carrier,p.carrier); var i:=0
	for t in p.mix:
		select_meta(types[i],t); shares[i].value=p.mix[t]; i+=1
	while i<types.size(): types[i].select(0); shares[i].value=0; i+=1
	output_scale.set_value_no_signal(p.get("output",100))
	brace_scale.set_value_no_signal(p.get("brace",0))
	formation_toggle.set_pressed_no_signal(p.has("formation"))
	compression.set_value_no_signal(p.get("formation",{}).get("compression",50))
	spin_rate.set_value_no_signal(p.get("formation",{}).get("spin",900))
	shear_rate.set_value_no_signal(p.get("formation",{}).get("shear",0))
	release_tick.set_value_no_signal(p.get("formation",{}).get("release",0))
	world_throw.set_pressed_no_signal(Program.Formation.world(p))
	preserved_split=p.get("split",[]).duplicate(true)
	vm_code=p.get("vm",[]).duplicate(true)
	fusion_code=p.get("after_fusion",[]).duplicate(true)
	payload_code=p.get("payload",[]).duplicate(true)
	select_meta(observation_trigger,p.get("observe",""))
	sensory_policy_text.text=JSON.stringify(p.sensory) if p.has("sensory") else ""
	delivery_policy=p.get("delivery",{}).duplicate(true);sync_pulse_controls()
	morph_policy=p.get("morph",{"factor":125,"duration":10}).duplicate(true)
	var spatial:Dictionary=p.get("space",{})
	select_meta(space_direction,spatial.get("direction","away")); space_distance.value=spatial.get("distance",64); space_phase.value=spatial.get("phase",0)
	multi_toggle.set_pressed_no_signal(p.get("multi",false))
	material_toggle.set_pressed_no_signal(p.get("materialize",false))
	reaction_interval.set_value_no_signal(p.get("reaction_interval",0));structural_toggle.set_pressed_no_signal(p.get("structural",false))
	coalesce_toggle.set_pressed_no_signal(p.get("coalesce",false)); couple_toggle.set_pressed_no_signal(p.get("couple",false)); fork_after.editable=not coalesce_toggle.button_pressed; merge_after.editable=not coalesce_toggle.button_pressed
	fan.select(clampi(preserved_split.size()-1,0,Program.Delivery.MAX_BRANCHES-1)); delay.value=p.get("delay",0); fork_after.value=p.get("fork_after",0); merge_after.value=p.get("merge_after",0); set_release_guard(p.get("condition",""))
func load_archive(i:int)->void:
	if i<1: return
	loading=true; set_recipe(archive.get_item_metadata(i)); loading=false; refresh()
func default_fan(n:int)->Array:
	if carrier.selected>=0 and carrier.get_selected_metadata()=="compound":
		var roots:Array=Program.Capability.candidates(actor,world).filter(func(x):return Program.payload_allowed(x.base))
		var lanes:Array=[]
		if roots.size()<2 or n<2 or n>Program.Delivery.MAX_BRANCHES: return lanes
		for i in range(n):
			var q:Dictionary=roots[i%roots.size()]
			var lane:Dictionary={"carrier":q.carrier,"angle":0,"share":5*(floori(20.0*(i+1)/n)-floori(20.0*i/n))}
			if q.carrier=="part_contact": lane.part=Program.Capability.part_for(q.base)
			lanes.append(lane)
		return lanes
	if coalesce_toggle.button_pressed:
		var dynamic:Array=[]
		if n<2 or n>Program.Delivery.MAX_BRANCHES: return dynamic
		for i in range(n):
			var units:=floori(20.0*(i+1)/n)-floori(20.0*i/n)
			var angle:=roundi(lerpf(-90,90,float(i)/(n-1))/5.0)*5
			var code:Array=[{"op":"wait","ticks":1}]
			if angle!=0: code.append({"op":"turn","degrees":angle})
			dynamic.append({"angle":angle,"share":units*5,"vm":code})
		return dynamic
	if n==2: return [{"angle":-15,"share":50},{"angle":15,"share":50}]
	if n==3: return [{"angle":-20,"share":25},{"angle":0,"share":50},{"angle":20,"share":25}]
	var out:Array=[]
	if n<4 or n>Program.Delivery.MAX_BRANCHES: return out
	for i in range(n):
		var units:=floori(20.0*(i+1)/n)-floori(20.0*i/n)
		out.append({"angle":roundi(lerpf(-90 if coalesce_toggle.button_pressed else -40,90 if coalesce_toggle.button_pressed else 40,float(i)/(n-1))/5.0)*5,"share":units*5})
	return out
func draft(split_override:Array=[])->Dictionary:
	if base.selected<0 or carrier.selected<0: return {}
	var id:String=base.get_selected_metadata(); var mix:Dictionary={}
	for i in range(types.size()):
		var t:String=types[i].get_selected_metadata(); var n:=int(shares[i].value)
		if n==0: continue
		if t=="" or mix.has(t): return {}
		mix[t]=n
	var p:Dictionary={"base":id,"carrier":carrier.get_selected_metadata(),"mix":mix}
	if id==Program.Capability.MORPH:
		p.morph=morph_policy.duplicate(true)
		if condition.selected>0:p.condition=release_guard_value()
		return Program.compile(p)
	if Program.spatial_shift(id):
		p.space={"direction":space_direction.get_selected_metadata(),"distance":int(space_distance.value),"phase":int(space_phase.value)}
		if condition.selected>0: p.condition=release_guard_value()
		return Program.compile(p)
	if fan.selected>0: p.split=default_fan(fan.selected+1)
	if not preserved_split.is_empty() and fan.selected==preserved_split.size()-1: p.split=preserved_split.duplicate(true)
	if not split_override.is_empty(): p.split=split_override.duplicate(true)
	if coalesce_toggle.button_pressed: p.coalesce=true
	if couple_toggle.button_pressed: p.couple=true
	if delay.value>0: p.delay=int(delay.value)
	if fork_after.value>0: p.fork_after=int(fork_after.value)
	if merge_after.value>0: p.merge_after=int(merge_after.value)
	if condition.selected>0: p.condition=release_guard_value()
	if material_toggle.button_pressed:
		p.materialize=true
		if structural_toggle.button_pressed:p.structural=true
	if material_toggle.button_pressed and reaction_interval.value>0: p.reaction_interval=int(reaction_interval.value)
	if not vm_code.is_empty(): p.vm=vm_code.duplicate(true)
	if couple_toggle.button_pressed and fan.selected==0 and not fusion_code.is_empty(): p.after_fusion=fusion_code.duplicate(true)
	if not payload_code.is_empty(): p.payload=payload_code.duplicate(true)
	if observation_trigger.selected>0:
		p.observe=observation_trigger.get_selected_metadata()
		if not sensory_policy_text.text.strip_edges().is_empty():
			var policy:Variant=JSON.parse_string(sensory_policy_text.text)
			if not policy is Dictionary:return {}
			p.sensory=policy
	if not delivery_policy.is_empty(): p.delivery=delivery_policy.duplicate(true)
	if multi_toggle.button_pressed: p.multi=true
	if p.get("delivery",{}).has("construct"):
		p.multi=true
		if not p.has("payload"):p.payload=[{"kind":"damage","share":100}]
		if not p.has("vm"):p.vm=[{"op":"wait","ticks":7},{"op":"velocity","percent":25}]
	if formation_toggle.button_pressed:
		p.formation={"compression":int(compression.value),"spin":int(spin_rate.value)}
		if shear_rate.value>0:p.formation.shear=int(shear_rate.value)
		if release_tick.value>0:
			p.formation.release=int(release_tick.value)
			if world_throw.button_pressed:
				p.delivery=delivery_policy.duplicate(true) if delivery_policy.get("world",false) and delivery_policy.start>p.formation.release else {"mode":"pulse","start":int(release_tick.value)+1,"interval":4,"count":4,"detach":true,"world":true,"drift":true}
				p.multi=true
				if not p.has("payload"):p.payload=[{"kind":"damage","share":100}]
		if (not world_throw.button_pressed or release_tick.value<=0) and p.get("delivery",{}).get("world",false):p.erase("delivery");p.erase("multi")
	elif Program.Capability.part_for(id)!="" and p.get("delivery",{}).get("world",false):p.erase("delivery");p.erase("multi")
	if output_scale.value>100:p.output=int(output_scale.value)
	if brace_scale.value>0:p.brace=int(brace_scale.value)
	return Program.compile(p)
func setup_fan()->void:
	add_child(fan_dialog); fan_dialog.title="高级分裂树"; fan_dialog.min_size=Vector2i(620,440)
	var layout:=VBoxContainer.new(); fan_dialog.add_child(layout)
	var hint:=Label.new(); hint.text="share 为总能量比例。动态拓扑使用 angle 区分来源，实际方向与分合由各自 vm 轨迹决定；每份能量至少5%。启用碰撞融合后，after_fusion 可声明融合后的独立轨迹指令。旧式 path 仍使用分叉帧 at 和偏角。"; hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; layout.add_child(hint)
	fan_text.custom_minimum_size=Vector2(580,280); fan_text.size_flags_vertical=Control.SIZE_EXPAND_FILL; layout.add_child(fan_text); layout.add_child(fan_status)
	fan_text.text_changed.connect(refresh_fan)
	fan_dialog.confirmed.connect(func():
		var raw:Variant=JSON.parse_string(fan_text.text)
		if raw is Array:
			var recipe:=draft(raw)
			if not recipe.is_empty() and recipe.has("split"):
				preserved_split=recipe.split.duplicate(true); fan.select(preserved_split.size()-1); refresh())
func open_fan()->void:
	var rows:Array=preserved_split if not preserved_split.is_empty() else default_fan(maxi(2,fan.selected+1))
	fan_text.text=JSON.stringify(rows,"  ",true); refresh_fan(); fan_dialog.popup_centered()
func refresh_fan()->void:
	var raw:Variant=JSON.parse_string(fan_text.text)
	var good:bool=raw is Array and raw.size()>=2 and not draft(raw).is_empty()
	fan_status.text="分裂树结构合法" if good else "检查分叉时间、子路径、比例及独立命中设置"
	fan_dialog.get_ok_button().disabled=not good
func refresh()->void:
	if loading or world==null: return
	vm_button.text="轨迹指令 (%d)"%vm_code.size()
	payload_button.text="效果配方 (%d)"%payload_code.size()
	delivery_button.text="形体参数" if base.selected>=0 and base.get_selected_metadata()==Program.Capability.MORPH else "触发与递送"+(" ("+str(delivery_policy.mode)+")" if not delivery_policy.is_empty() else "")
	var spatial:bool=base.selected>=0 and Program.spatial_shift(str(base.get_selected_metadata()))
	for c in [space_direction,space_distance,space_phase]: c.get_parent().visible=spatial
	var p:=draft(); var valid:=not p.is_empty() and Program.valid_program(p) and Program.knows(world,actor,p)
	var cap_cast:bool=base.selected>=0 and base.get_selected_metadata()==Program.Capability.ID
	var part:bool=base.selected>=0 and Program.Capability.part_for(str(base.get_selected_metadata()))!=""
	formation_toggle.get_parent().visible=part;compression.get_parent().visible=part and formation_toggle.button_pressed;spin_rate.get_parent().visible=compression.get_parent().visible;release_tick.get_parent().visible=compression.get_parent().visible
	shear_rate.get_parent().visible=compression.get_parent().visible
	world_throw.get_parent().visible=part and formation_toggle.button_pressed and release_tick.value>0
	output_scale.editable=cap_cast or part
	brace_scale.get_parent().visible=part and not formation_toggle.button_pressed
	brace_scale.editable=brace_scale.get_parent().visible
	output_quote.text="高输出仅用于直接能量攻击（含分支与周期）。" if p.is_empty() else "实际体力消耗 %.1f SP"% (float(Program.Energy.battle_cost(world,actor,p))/Program.Stamina.UNIT)
	if not p.is_empty() and Program.Stamina.advanced_stage(p):
		output_quote.text+=" / 难度 %d / 当前能力 %.0f"%[Program.Stamina.stage_difficulty(p),Program.stage_capacity(world,actor,p)]
		if not Program.stage_ready(world,actor,p):output_quote.text+="（暂无法执行）"
	elif not p.is_empty() and Program.Human.is_actor(actor):
		output_quote.text+=" / 难度 %d / 当前能力 %.0f"%[Program.Human.difficulty(Program,p),Program.Human.capacity(Program,actor,p)]
	if p.has("formation"):
		output_quote.text+=" / 接触半径 %.1f px"%Program.Formation.radius(p)
	if not p.is_empty() and p.get("delivery",{}).get("mode")=="pulse":
		var d:Dictionary=p.delivery
		var seconds:float=float(d.start+d.interval*(d.count-1))/60.0
		output_quote.text+=" / 末次触发 %.2f秒 / 名义 %.1f SP每秒"%[seconds,float(Program.Energy.battle_cost(world,actor,p))/Program.Stamina.UNIT/maxf(seconds,0.01)]
		if d.get("stream",false):output_quote.text+=" / "+str(d.count)+" 连续采样"
		if d.has("weights") and d.count<=8:output_quote.text+=" / "+str(d.weights)+"%"
	get_ok_button().disabled=not valid or (p.get("base")=="TACKLE" and p.get("mix",{}).size()<2) or (actor.get("human_skill_actor",false) and not Program.stage_ready(world,actor,p))
	var research:Dictionary=actor.get("skill_research",{})
	var progress:="尚未开始研发 · 需要真实友好切磋"
	if actor.get("human_skill_actor",false):progress="训练家配方 · 实际命中积累熟练度；仅显示已接线操作"
	if not research.is_empty():progress="当前研发：%d/%d 次有效命中"%[int(research.hits),Program.MASTERY_HITS]+(" · 已装备" if research.equipped else "")
	equip_button.visible=not research.is_empty() and int(research.get("hits",0))>=Program.MASTERY_HITS and not research.get("equipped",false) and Program.Energy.can_equip(world,actor,research.recipe)
	if not research.is_empty() and int(research.get("hits",0))>=Program.MASTERY_HITS and not research.get("equipped",false) and not Program.Energy.can_equip(world,actor,research.recipe):progress+=" · 尚需练习新能量"
	if not research.get("lane_experience",{}).is_empty():
		var labels:Array[String]=[]
		for k in research.lane_experience:
			var lane:Dictionary=research.lane_experience[k]
			labels.append("\u652f\u8def%d %d/%d"%[int(k)+1,int(lane.success),int(lane.contacts)])
		preview.tooltip_text=" / ".join(labels)
		progress+=" \u00b7 \u652f\u8def\u8bb0\u5f55 %d"%labels.size()
	else:preview.tooltip_text=""
	preview.text=(Program.describe(p) if valid else "请选可用组合；高级调配可调整具体比例。")+"\n"+progress
	if valid and not Program.Energy.can_equip(world,actor,p):preview.text+=" · 新能量试验"
	if valid:
		var sig:=Program.Wisdom.signature(p)
		var seen:=0;var success:=0
		for r in actor.get("combat_lessons",{}).values():
			if r.signature==sig:seen+=int(r.n);success+=int(r.success)
		if seen>0:preview.text+=" · \u5b9e\u6218 %d/%d"%[success,seen]
func submit()->void:
	var p:=draft()
	if not p.is_empty() and Program.valid_program(p): recipe_submitted.emit(p)

func populate_chain()->void:
	var available:Dictionary=Program.Operations.callable_actions(world,actor,Program)
	for o in chain_recipes:
		o.clear()
		for p in available.values():
			o.add_item(Program.describe(p)); o.set_item_metadata(o.item_count-1,p)
	var plan:Dictionary=actor.get("skill_chain",{})
	chain_mode.select(1 if plan.get("mode")=="selector" else 0)
	chain_length.value=plan.get("steps",[]).size() if plan.has("steps") else 2
	for i in range(chain_recipes.size()):
		var step:Dictionary=plan.steps[i] if i<plan.get("steps",[]).size() else {}
		if step.has("recipe"): select_meta(chain_recipes[i],step.recipe)
		var g:=chain_guards[i]
		while g.item_count>Program.CHAIN_GUARDS.size(): g.remove_item(g.item_count-1)
		var value:Variant=step.get("when","always")
		if value is Dictionary:
			g.add_item("组合感知条件"); g.set_item_metadata(g.item_count-1,value); g.select(g.item_count-1)
		else: g.select(Program.CHAIN_GUARDS.find(value))
func chain_draft()->Dictionary:
	var steps:Array=[]
	for i in range(int(chain_length.value)):
		if chain_recipes[i].selected<0 or chain_guards[i].selected<0: return {}
		var g:=chain_guards[i]
		var value:Variant=Program.CHAIN_GUARDS[g.selected] if g.selected<Program.CHAIN_GUARDS.size() else g.get_selected_metadata()
		steps.append({"recipe":chain_recipes[i].get_selected_metadata(),"when":value})
	return {"mode":"selector" if chain_mode.selected==1 else "sequence","steps":steps}
func refresh_chain()->void:
	if loading or world==null: return
	for i in range(chain_recipes.size()): chain_box.get_child(i).visible=i<int(chain_length.value)
	var plan:=chain_draft(); chain_submit.disabled=not Program.plan_allowed(world,actor,plan)


func setup_tree()->void:
	add_child(tree_dialog); tree_dialog.title="技能组合树"; tree_dialog.min_size=Vector2i(610,410); tree_dialog.ok_button_text="保存技能树"
	var v:=VBoxContainer.new(); tree_dialog.add_child(v)
	tree_view.custom_minimum_size=Vector2(585,225); tree_view.size_flags_vertical=Control.SIZE_EXPAND_FILL; v.add_child(tree_view); tree_view.item_selected.connect(tree_selected)
	row(v,"技巧",tree_recipe)
	for label in Program.Operations.GUARD_NAMES: tree_guard.add_item(label)
	row(v,"条件",tree_guard)
	tree_guard.item_selected.connect(func(i):
		if loading_tree or tree_path.is_empty(): return
		if i<Program.CHAIN_GUARDS.size(): Program.chain_at(tree_plan,tree_path).when=Program.CHAIN_GUARDS[i]; rebuild_tree())
	var custom:=Button.new(); custom.text="编辑组合感知条件"; v.add_child(custom)
	custom.pressed.connect(func():
		if tree_path.is_empty(): return
		guard_text.text=JSON.stringify(Program.chain_at(tree_plan,tree_path).when,"  ",true); guard_dialog.popup_centered())
	add_child(guard_dialog); guard_dialog.title="真实感知条件"; guard_dialog.min_size=Vector2i(520,300)
	var panel:=VBoxContainer.new(); guard_dialog.add_child(panel)
	var hint:=Label.new(); hint.text="支持 all / any / not 与 gte / lte / eq。指标："+str(Program.Operations.WORLD_METRICS.merged(Program.Operations.REACTION_METRICS).keys()); hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; panel.add_child(hint)
	guard_text.custom_minimum_size=Vector2(480,180); panel.add_child(guard_text)
	guard_text.text_changed.connect(func():guard_dialog.get_ok_button().disabled=not Program.Operations.guard_valid(JSON.parse_string(guard_text.text)))
	guard_dialog.confirmed.connect(func():
		var g:Variant=JSON.parse_string(guard_text.text)
		if not tree_path.is_empty() and Program.Operations.guard_valid(g):
			Program.chain_at(tree_plan,tree_path).when=g; rebuild_tree())
	var buttons:=HBoxContainer.new(); v.add_child(buttons)
	for pair in [["添加技巧","leaf"],["添加顺序","sequence"],["添加选择","selector"],["替换技巧","replace"],["切换模式","toggle"],["删除","remove"]]:
		var b:=Button.new(); b.text=pair[0]; buttons.add_child(b); var op:String=pair[1]; b.pressed.connect(func():edit_tree(op))
	v.add_child(tree_hint); tree_hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	tree_dialog.confirmed.connect(func():
		if Program.plan_allowed(world,actor,tree_plan): chain_submitted.emit(tree_plan.duplicate(true)))
func open_tree()->void:
	tree_recipe.clear()
	if chain_recipes.is_empty(): return
	for i in range(chain_recipes[0].item_count):
		tree_recipe.add_item(chain_recipes[0].get_item_text(i)); tree_recipe.set_item_metadata(i,chain_recipes[0].get_item_metadata(i))
	tree_plan=actor.get("skill_chain",chain_draft()).duplicate(true)
	if not Program.chain_shape(tree_plan): tree_plan=chain_draft()
	if not Program.chain_shape(tree_plan): return
	tree_path=[]; rebuild_tree(); tree_dialog.popup_centered()
func add_tree_item(parent:TreeItem,node:Dictionary,path:Array)->void:
	var item:=tree_view.create_item(parent); item.set_metadata(0,path)
	var text:String=Program.describe(node.recipe) if node.has("recipe") else "顺序" if node.mode=="sequence" else "条件选择"
	if not path.is_empty(): text+="  ["+str(node.when)+"]"
	item.set_text(0,text)
	if path==tree_path: item.select(0)
	for i in range(node.get("steps",[]).size()):
		var next:=path.duplicate(); next.append(i); add_tree_item(item,node.steps[i],next)
func rebuild_tree()->void:
	loading_tree=true; tree_view.clear(); add_tree_item(null,tree_plan,[]); loading_tree=false
	tree_selected()
	var valid:=Program.plan_allowed(world,actor,tree_plan)
	tree_dialog.get_ok_button().disabled=not valid
	tree_hint.text="指令 %d / %d · 子组可继续嵌套，实战收据保留进度。"%[Program.chain_leaves(tree_plan).size(),Program.CHAIN_LEAVES] if valid else "结构或技巧不合法"
func tree_selected()->void:
	if loading_tree: return
	var item:=tree_view.get_selected()
	if item==null: return
	tree_path=item.get_metadata(0)
	var n:=Program.chain_at(tree_plan,tree_path)
	loading_tree=true
	tree_guard.disabled=tree_path.is_empty()
	while tree_guard.item_count>Program.CHAIN_GUARDS.size(): tree_guard.remove_item(tree_guard.item_count-1)
	var guard:Variant=n.get("when","always")
	if guard is Dictionary:
		tree_guard.add_item("组合感知条件"); tree_guard.select(tree_guard.item_count-1)
	else: tree_guard.select(Program.CHAIN_GUARDS.find(guard))
	if n.has("recipe"): select_meta(tree_recipe,n.recipe)
	loading_tree=false
func edit_tree(op:String)->void:
	var old:=tree_plan.duplicate(true); var old_path:=tree_path.duplicate()
	var n:=Program.chain_at(tree_plan,tree_path)
	if op=="toggle" and n.has("steps"): n.mode="selector" if n.mode=="sequence" else "sequence"
	elif op=="remove" and not tree_path.is_empty():
		var index:int=int(tree_path.pop_back()); var parent:=Program.chain_at(tree_plan,tree_path)
		if parent.steps.size()<=2: tree_path=old_path; return
		parent.steps.remove_at(index)
	elif op=="replace" and n.has("recipe") and tree_recipe.selected>=0: n.recipe=tree_recipe.get_selected_metadata().duplicate(true)
	elif op in ["leaf","sequence","selector"] and tree_recipe.selected>=0:
		if n.has("recipe"):
			tree_path.pop_back(); n=Program.chain_at(tree_plan,tree_path)
		if not n.has("steps") or n.steps.size()>=8: tree_path=old_path; return
		var leaf:Dictionary={"when":"always","recipe":tree_recipe.get_selected_metadata().duplicate(true)}
		tree_path.append(n.steps.size()); n.steps.append(leaf if op=="leaf" else {"when":"always","mode":op,"steps":[leaf.duplicate(true),leaf.duplicate(true)]})
	if not Program.plan_allowed(world,actor,tree_plan): tree_plan=old; tree_path=old_path
	rebuild_tree()

func setup_vm()->void:
	add_child(vm_dialog); vm_dialog.title="轨迹指令编辑"; vm_dialog.min_size=Vector2i(610,430)
	var v:=VBoxContainer.new(); vm_dialog.add_child(v)
	row(v,"指令目标",vm_target)
	vm_target.item_selected.connect(func(_i):load_vm_target())
	var hint:=Label.new(); hint.text="输入指令数组，或用下方按钮添加指令。最多64个执行指令，支持嵌套条件和限时事件等待，60帧飞行寿命，不会增发能量。"; hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; v.add_child(hint)
	vm_text.custom_minimum_size=Vector2(580,250); vm_text.size_flags_vertical=Control.SIZE_EXPAND_FILL; v.add_child(vm_text)
	var buttons:=HFlowContainer.new(); v.add_child(buttons)
	var templates:Dictionary={"等待":{"op":"wait","ticks":5},"转向":{"op":"turn","degrees":30},"速度":{"op":"velocity","percent":50},"塑形":{"op":"shape","form":"net"},"停驻":{"op":"anchor"},"恢复":{"op":"resume"},"追踪":{"op":"track","rate":5},"停止追踪":{"op":"untrack"},"接近后":{"op":"near","distance":48},"反弹":{"op":"reflect","count":1},"行进距离":{"op":"distance","pixels":24},"加速":{"op":"accelerate","rate":100,"percent":100},"反弹后":{"op":"after_bounce","count":1},"条件判断":{"op":"if","when":{"op":"lte","metric":"target_distance","value":48},"then":[{"op":"shape","form":"net"}],"else":[{"op":"track","rate":5}]},"条件循环":{"op":"while","limit":4,"when":{"op":"lte","metric":"travel","value":24},"body":[{"op":"turn","degrees":5},{"op":"wait","ticks":2}]},"限时等待":{"op":"await","when":{"op":"gte","metric":"bounces","value":1},"timeout":15,"then":[{"op":"shape","form":"line"}],"else":[{"op":"anchor"}]},"循环":{"op":"repeat","count":2,"body":[{"op":"turn","degrees":15},{"op":"wait","ticks":3}]}}
	templates["开启接触"]={"op":"contact_on"}; templates["关闭接触"]={"op":"contact_off"}
	templates["等待自身受缚"]={"op":"await","when":{"op":"eq","metric":"self_bound","value":1},"timeout":8,"then":[{"op":"contact_on"}],"else":[{"op":"contact_off"}]}
	templates["记忆与材料计算"]={"op":"remember","slot":"r0","value":{"op":"min","left":{"metric":"self_hp"},"right":{"metric":"material_conductivity"}}}
	templates["动态速度"]={"op":"motion","param":"velocity","value":{"metric":"r0"}}
	templates["动态身体伸展"]={"op":"motion","param":"extension","value":{"metric":"r0"}}
	templates["切换身体部位"]={"op":"actuate","part":"tail"}
	templates["向量瞄准"]={"op":"aim","vector":{"x":{"metric":"target_dx"},"y":{"metric":"target_dy"},"z":{"metric":"target_dz"}}}
	templates["并行指令"]={"op":"parallel","lanes":[[{"op":"wait","ticks":3},{"op":"velocity","percent":50}],[{"op":"wait","ticks":1},{"op":"contact_off"},{"op":"wait","ticks":2},{"op":"contact_on"}]]}
	templates["继承前段记忆"]={"op":"inherit"}
	for label in templates:
		var b:=Button.new(); b.text=label; buttons.add_child(b)
		var command:Dictionary=templates[label]
		b.pressed.connect(func():
			var raw:Variant=JSON.parse_string(vm_text.text)
			if raw is Array:
				raw.append(command.duplicate(true)); vm_text.text=JSON.stringify(raw,"  ",true))
	var clear:=Button.new(); clear.text="清空"; buttons.add_child(clear); clear.pressed.connect(func():vm_text.text="[]")
	v.add_child(vm_status); vm_text.text_changed.connect(refresh_vm)
	vm_dialog.confirmed.connect(func():
		var raw:Variant=JSON.parse_string(vm_text.text)
		if raw is Array:
			var normalized:=Program.VM.compile(raw)
			if raw.is_empty() or not normalized.is_empty():
				var target:Dictionary=vm_target.get_selected_metadata()
				var index:int=target.index; var field:String=target.field
				if index<0:
					if field=="after_fusion": fusion_code=normalized
					else: vm_code=normalized
				elif index<preserved_split.size():
					if normalized.is_empty(): preserved_split[index].erase(field)
					else: preserved_split[index][field]=normalized
				refresh())
func add_vm_target(label_text:String,index:int,field:String)->void:
	vm_target.add_item(label_text); vm_target.set_item_metadata(vm_target.item_count-1,{"index":index,"field":field})
func open_vm()->void:
	vm_target.clear(); add_vm_target("全部分支共用",-1,"vm")
	if fan.selected>0:
		if preserved_split.size()!=fan.selected+1:
			preserved_split=default_fan(fan.selected+1)
		for i in range(preserved_split.size()):
			add_vm_target("分支 %d"%(i+1),i,"vm")
			if couple_toggle.button_pressed: add_vm_target("分支 %d 融合后"%(i+1),i,"after_fusion")
	elif couple_toggle.button_pressed: add_vm_target("单载体融合后",-1,"after_fusion")
	vm_target.select(0); load_vm_target(); vm_dialog.popup_centered()
func load_vm_target()->void:
	var target:Dictionary=vm_target.get_selected_metadata()
	var index:int=target.index; var field:String=target.field
	var code:Array=(fusion_code if field=="after_fusion" else vm_code) if index<0 else preserved_split[index].get(field,[])
	vm_text.text=JSON.stringify(code,"  ",true); refresh_vm()

func refresh_vm()->void:
	var raw:Variant=JSON.parse_string(vm_text.text)
	var valid:bool=raw is Array and (raw.is_empty() or not Program.VM.compile(raw).is_empty())
	vm_dialog.get_ok_button().disabled=not valid
	vm_status.text="结构合法；保存后仍需校验已掌握的形态和能量" if valid else "指令无效或超出执行预算"

func setup_payload()->void:
	add_child(payload_dialog); payload_dialog.title="独立效果配方"; payload_dialog.min_size=Vector2i(580,390)
	var v:=VBoxContainer.new(); payload_dialog.add_child(v)
	row(v,"效果目标",payload_target)
	payload_target.item_selected.connect(func(_i):load_payload_target())
	var hint:=Label.new(); hint.text="伤害、束缚、状态、恢复、防御强化、拦截屏障可独立分配；占比总和100%。when 支持真实材料热度、湿润、导电、凝聚、刚性、毒性、孔隙度（material_*），未触发的能量不返还。"; hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; v.add_child(hint)
	payload_text.custom_minimum_size=Vector2(540,220); v.add_child(payload_text)
	var h:=HFlowContainer.new(); v.add_child(h)
	for pair in [["纯伤害",[{"kind":"damage","share":100}]],["伤害和束缚",[{"kind":"damage","share":50},{"kind":"bind","share":50,"technique":"STRINGSHOT"}]],["条件伤害与束缚",[{"kind":"damage","share":50,"when":{"op":"lte","metric":"age","value":12}},{"kind":"bind","share":50,"technique":"STRINGSHOT","when":{"op":"gte","metric":"age","value":13}}]],["纯中毒",[{"kind":"status","share":100,"technique":"POISONPOWDER"}]],["恢复",[{"kind":"heal","share":100,"technique":"RECOVER"}]],["防御强化",[{"kind":"fortify","share":100,"technique":"HARDEN"}]],["生理强化组合",[{"kind":"damage","share":50},{"kind":"fortify","share":50,"technique":"CAPABILITY_BOOST"}]],["生理恢复组合",[{"kind":"damage","share":50},{"kind":"heal","share":50,"technique":"CAPABILITY_HEAL"}]],["拦截屏障",[{"kind":"guard","share":100,"technique":"PROTECT"}]],["清空",[]]]:
		var b:=Button.new(); b.text=pair[0]; h.add_child(b); var rows:Array=pair[1]
		b.pressed.connect(func():payload_text.text=JSON.stringify(rows,"  ",true); refresh_payload())
	for technique in Program.Operations.INNATE_EFFECTS:
		var descriptor:Dictionary=Program.Operations.INNATE_EFFECTS[technique]
		var rows:Array=[{"kind":descriptor.kind,"share":100,"technique":technique}]
		var b:=Button.new(); b.text=descriptor.get("label",technique); h.add_child(b)
		b.pressed.connect(func():payload_text.text=JSON.stringify(rows,"  ",true); refresh_payload())
	v.add_child(payload_status); payload_text.text_changed.connect(refresh_payload)
	payload_dialog.confirmed.connect(func():
		var raw:Variant=JSON.parse_string(payload_text.text)
		if not raw is Array: return
		var rows:=Program.Payload.compile(raw)
		if not raw.is_empty() and rows.is_empty(): return
		if payload_target.selected==0: payload_code=rows
		else:
			var index:=payload_target.selected-1
			if index<0 or index>=preserved_split.size(): return
			if rows.is_empty(): preserved_split[index].erase("payload")
			else: preserved_split[index].payload=rows
		refresh())
func open_payload()->void:
	payload_target.clear(); payload_target.add_item("全部分支共用")
	if fan.selected>0:
		if preserved_split.size()!=fan.selected+1:
			preserved_split=default_fan(fan.selected+1)
		for i in range(preserved_split.size()): payload_target.add_item("分支 %d"%(i+1))
	payload_target.select(0); load_payload_target(); payload_dialog.popup_centered()
func load_payload_target()->void:
	var rows:Array=payload_code if payload_target.selected<=0 else preserved_split[payload_target.selected-1].get("payload",[])
	payload_text.text=JSON.stringify(rows,"  ",true); refresh_payload()
func refresh_payload()->void:
	var raw:Variant=JSON.parse_string(payload_text.text)
	var valid:bool=raw is Array and (raw.is_empty() or not Program.Payload.compile(raw).is_empty())
	payload_dialog.get_ok_button().disabled=not valid
	payload_status.text="占比有效；提交仍需校验知识和属性" if valid else "效果或占比无效"

func setup_delivery()->void:
	add_child(delivery_dialog); delivery_dialog.title="有限触发与递送"; delivery_dialog.min_size=Vector2i(560,320)
	var v:=VBoxContainer.new(); delivery_dialog.add_child(v)
	row(v,"递送目标",delivery_target)
	delivery_target.item_selected.connect(func(_i):load_delivery_target())
	delivery_hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;v.add_child(delivery_hint)
	row(v,"构造体素材",form_picker)
	support_toggle.text="允许接触承载（受实际质量限制）";v.add_child(support_toggle)
	form_picker.item_selected.connect(func(_i):apply_form_picker())
	support_toggle.toggled.connect(func(_on):apply_form_picker())
	delivery_text.custom_minimum_size=Vector2(520,140); v.add_child(delivery_text)
	var h:=HFlowContainer.new();v.add_child(h);delivery_presets=h
	for pair in [["周期场域",{"mode":"pulse","start":7,"interval":10,"count":3}],["独立长效场域",{"mode":"pulse","start":12,"interval":45,"count":4,"detach":true}],["多人周期场域",{"mode":"pulse","start":12,"interval":12,"count":3,"targets":2}],["穿透",{"mode":"pierce","count":2}],["附着",{"mode":"attach","interval":12,"count":3}],["穿透后附着",{"mode":"sequence","steps":[{"op":"contact"},{"op":"pierce"},{"op":"attach","interval":8}]}],["附着后重新飞行",{"mode":"sequence","steps":[{"op":"contact"},{"op":"attach","interval":8},{"op":"relaunch","turn":0}]}],["连续附着与重飞",{"mode":"sequence","steps":[{"op":"contact"},{"op":"attach","interval":6},{"op":"relaunch","turn":0},{"op":"attach","interval":5},{"op":"relaunch","turn":0},{"op":"attach","interval":5}]}],["回旋追踪",{"mode":"sequence","steps":[{"op":"contact"},{"op":"attach","interval":5},{"op":"relaunch","turn":180,"return":true,"vm":[{"op":"wait","ticks":5},{"op":"turn","degrees":90},{"op":"turn","degrees":90},{"op":"track","rate":10}]},{"op":"attach","interval":5}]}],["单次",{}]]:
		var b:=Button.new(); b.text=pair[0]; h.add_child(b); var policy:Dictionary=pair[1]
		b.pressed.connect(func():delivery_text.text=JSON.stringify(policy,"  ",true); refresh_delivery())
	v.add_child(delivery_status); delivery_text.text_changed.connect(refresh_delivery)
	var drift:=Button.new(); drift.text="移动独立场域"; h.add_child(drift)
	drift.pressed.connect(func():delivery_text.text=JSON.stringify({"mode":"pulse","start":7,"interval":45,"count":4,"detach":true,"world":true,"drift":true},"  ",true); refresh_delivery())
	delivery_dialog.confirmed.connect(func():
		var raw:Variant=JSON.parse_string(delivery_text.text)
		if not raw is Dictionary: return
		if morph_editing:
			var m:=Program.Morph.compile(raw)
			if not m.is_empty():morph_policy=m;refresh()
			return
		var d:=Program.Delivery.compile(raw)
		if not raw.is_empty() and d.is_empty(): return
		if delivery_target.selected==0: delivery_policy=d;sync_pulse_controls()
		else:
			var i:=delivery_target.selected-1
			if i<0 or i>=preserved_split.size(): return
			if d.is_empty(): preserved_split[i].erase("delivery")
			else: preserved_split[i].delivery=d
		refresh())
func open_delivery()->void:
	morph_editing=base.selected>=0 and base.get_selected_metadata()==Program.Capability.MORPH
	delivery_dialog.title="形体参数" if morph_editing else "有限触发与递送"
	delivery_target.get_parent().visible=not morph_editing
	form_picker.get_parent().visible=not morph_editing
	support_toggle.visible=not morph_editing
	delivery_presets.visible=not morph_editing
	delivery_hint.text="factor：整体比例；duration：持续分钟；axes：[长,宽,高]；parts：部位名对应[数量,长度百分比]。例如 wing:[2,180]。replicas：1～2 个付费实体分身（factor=100，不与其他形体参数混用）。参数由现有身体与能量规则校验。" if morph_editing else "选择本地形体素材可形成独立移动构造体。承载按质量与接触判断；素材不额外赋予能力。递送及柔性构造的其他参数沿用下方 JSON。"
	if morph_editing:
		delivery_text.text=JSON.stringify(morph_policy,"  ",true);refresh_delivery();delivery_dialog.popup_centered();return
	form_picker.clear();form_picker.add_item("无（普通能量）");form_picker.set_item_metadata(0,"")
	for id in world.Profiles.FAMILY:
		if not Program.Delivery.Construct.visual_form(id):continue
		form_picker.add_item(world.Profiles.name_of(id));form_picker.set_item_metadata(form_picker.item_count-1,id)
	delivery_target.clear(); delivery_target.add_item("全部分支共用")
	if fan.selected>0:
		if preserved_split.size()!=fan.selected+1:
			preserved_split=default_fan(fan.selected+1)
		for i in range(preserved_split.size()): delivery_target.add_item("分支 %d"%(i+1))
	delivery_target.select(0); load_delivery_target(); delivery_dialog.popup_centered()
func load_delivery_target()->void:
	var d:Dictionary=delivery_policy if delivery_target.selected<=0 else preserved_split[delivery_target.selected-1].get("delivery",{})
	delivery_text.text=JSON.stringify(d,"  ",true); refresh_delivery()
	form_picker.select(0);select_meta(form_picker,d.get("construct",{}).get("form",""))
	support_toggle.set_pressed_no_signal(d.get("construct",{}).get("support",false))
func apply_form_picker()->void:
	if morph_editing or form_picker.selected<0:return
	var raw:Variant=JSON.parse_string(delivery_text.text)
	var d:Dictionary=raw if raw is Dictionary else {}
	var form:String=form_picker.get_selected_metadata()
	if form=="" and not support_toggle.button_pressed:
		if d.has("construct"):d.construct.erase("form");d.construct.erase("support")
	else:
		if not d.get("construct",{}).get("mode","")=="free":
			d={"mode":"pulse","start":7,"interval":16,"count":4,"detach":true,"world":true,"drift":true,"seek":8,"construct":{"mode":"free","sense":128,"width":24}}
		if form!="":d.construct.form=form
		else:d.construct.erase("form")
		if support_toggle.button_pressed:d.construct.support=true
		else:d.construct.erase("support")
	delivery_text.text=JSON.stringify(d,"  ",true);refresh_delivery()
func refresh_delivery()->void:
	var raw:Variant=JSON.parse_string(delivery_text.text)
	if morph_editing:
		var ok:=raw is Dictionary and not Program.Morph.compile(raw).is_empty()
		delivery_dialog.get_ok_button().disabled=not ok
		delivery_status.text="合法形体；实际能力由身体和能量决定。" if ok else "形体参数不合法"
		return
	var valid:bool=raw is Dictionary and (raw.is_empty() or not Program.Delivery.compile(raw).is_empty())
	delivery_dialog.get_ok_button().disabled=not valid
	delivery_status.text="预算合法；提交仍须掌握效果和形态。" if valid else "触发次数、间隔或方式不合法"
