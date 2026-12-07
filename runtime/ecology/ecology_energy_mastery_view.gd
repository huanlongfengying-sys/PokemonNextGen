extends AcceptDialog
## Read-only projection of the one canonical individual. No learning from UI.
const UI=preload("res://runtime/ecology/ecology_player_ui.gd")
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const E=P.Energy
var world
var actor:Dictionary={}
var portrait:=TextureRect.new()
var heading:=Label.new()
var picker:=OptionButton.new()
var state_label:=Label.new()
var explanation:=Label.new()
var wisdom_label:=Label.new()
var bars:Array[ProgressBar]=[]
var numbers:Array[Label]=[]
var elapsed:=0.0
func _ready()->void:
	title="能量掌握";ok_button_text="关闭";min_size=Vector2i(370,288);theme=UI.theme()
	var panel:=PanelContainer.new();panel.theme=theme;add_child(panel)
	var col:=VBoxContainer.new();col.add_theme_constant_override("separation",8);panel.add_child(col)
	var top:=HBoxContainer.new();col.add_child(top)
	portrait.custom_minimum_size=Vector2(48,48);portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;portrait.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;top.add_child(portrait)
	heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL;heading.add_theme_font_size_override("font_size",17);top.add_child(heading)
	col.add_child(picker);picker.item_selected.connect(func(_i):refresh())
	col.add_child(state_label);state_label.autowrap_mode=TextServer.AUTOWRAP_OFF
	var atlas:=AtlasTexture.new();atlas.atlas=UI.texture("hp");atlas.region=Rect2(0,0,96,6)
	var gold:=AtlasTexture.new();gold.atlas=atlas.atlas;gold.region=Rect2(0,6,96,6)
	for i in range(3):
		var row:=HBoxContainer.new();col.add_child(row)
		var caption:=Label.new();caption.text=["理解","控制","输出"][i];caption.custom_minimum_size.x=42;row.add_child(caption)
		var bar:=ProgressBar.new();bar.show_percentage=false;bar.max_value=100;bar.custom_minimum_size=Vector2(140,10);bar.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(bar)
		var background:=StyleBoxFlat.new();background.bg_color=Color("405567");bar.add_theme_stylebox_override("background",background)
		var fill:=StyleBoxTexture.new();fill.texture=UI.stamina_texture() if i==0 else gold if i==2 else atlas;bar.add_theme_stylebox_override("fill",fill)
		var num:=Label.new();num.custom_minimum_size.x=66;num.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;row.add_child(num)
		bars.append(bar);numbers.append(num)
	explanation.autowrap_mode=TextServer.AUTOWRAP_OFF;explanation.custom_minimum_size=Vector2(330,50);explanation.add_theme_font_size_override("font_size",13);col.add_child(explanation)
	var divider:=HSeparator.new();col.add_child(divider)
	wisdom_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;wisdom_label.add_theme_font_size_override("font_size",13);col.add_child(wisdom_label)
	set_process(false)
func open_for(w,a:Dictionary,element:String="")->void:
	world=w;actor=a;elapsed=0.0
	heading.text=w.Profiles.name_of(a.species_id)+" · 能量成长"
	portrait.texture=UI.party_icon(a.species_id)
	picker.clear()
	var ordered:=E.elements(w,a)
	for t in P.TYPES:
		if t not in ordered:ordered.append(t)
	for t in ordered:
		picker.add_icon_item(UI.type_icon(t),P.TYPE_NAMES.get(t,t));picker.set_item_metadata(picker.item_count-1,t)
		if t==element:picker.select(picker.item_count-1)
	if picker.selected<0 and picker.item_count>0:picker.select(0)
	refresh();popup_centered(Vector2i(440,330));set_process(true)
	call_deferred("fit_window")
func fit_window()->void:
	if not visible:return
	size=Vector2i(440,420)
	position=(get_tree().root.size-size)/2
func refresh()->void:
	if world==null or actor.is_empty() or picker.selected<0:return
	var totals:=P.Wisdom.summary(actor);var style:String={"close":"\u8fd1\u6218","ranged":"\u8fdc\u7a0b","compound":"\u590d\u5408","support":"\u8f85\u52a9"}.get(P.Wisdom.dominant(actor),"\u5c1a\u5728\u63a2\u7d22")
	wisdom_label.text="\u6218\u6597\u98ce\u683c\uff1a%s\n\u8fd1\u671f\u7ecf\u9a8c %d/%d \u6b21\u6709\u6548 \u00b7 \u5931\u51c6 %d \u00b7 \u514d\u75ab %d \u00b7 \u53d7\u963b %d"%[style,totals.success,totals.n,totals.miss,totals.immune,totals.blocked]+" · "+str(totals.shield)+" 次护盾拦截"
	var t:String=picker.get_selected_metadata()
	var cap:int=E.aptitude(world,actor,t);var r:Dictionary=E.row(actor,t)
	var tier:String={100:"天赋",85:"适合",65:"普通",25:"排斥",0:"不兼容"}.get(cap,"普通")
	var state:String="先天可用" if t in world.Profiles.get_profile(actor).get("innate_energy",[]) and cap>0 else "原版已学" if E.native_known(world,actor,t) and cap>0 else "已掌握" if E.mastered(world,actor,t) else "可安全试验" if E.qualified(world,actor,t) else "尚未掌握"
	state_label.text="%s · %s · 控制/输出上限 %d"%( [tier,state,cap])
	if cap==0:state_label.text="不兼容 · 仅可理解或利用外界材料"
	for i in range(3):
		var limit:int=100 if i==0 else cap
		var val:int=mini(limit,int(r.get(["understanding","control","output"][i],0)))
		bars[i].max_value=maxi(1,limit);bars[i].value=val;numbers[i].text="%d/%d"%[val,limit]
	var factor:float=E.factor(world,actor,{"mix":{t:100}})
	explanation.text="观察与环境接触增加理解。\n付费成功施展提高控制和输出。\n同耗输出 +%.1f%% · 经验跨招式共享。"%((factor-1.0)*100.0)
	if cap>=40 and int(r.get("control",0))>=40:
		var score:int=mini(cap,int(r.control))
		explanation.text+="\n\u666e\u901a\u653b\u51fb\u7701\u529b %.1f%%"%[float(score-39)/4.0]
	if cap==0:explanation.text="身体无法产生这种能量。\n理解不会解除限制。\n合法原版招式保留原有权限。"
	elif not E.qualified(world,actor,t):explanation.text="理解达到 %d 后允许试验。\n成功施展并积累控制，才可正式掌握。"%E.INSIGHT
	elif not E.mastered(world,actor,t):explanation.text="成功 %d/%d · 控制 %d/%d\n需真实友好切磋。"%[int(r.get("success",0)),E.ATTEMPTS,int(r.get("control",0)),E.CONTROL]
func _process(delta:float)->void:
	if not visible:set_process(false);return
	if world==null or not world.animals.has(actor.get("uid","")) or not is_same(world.animals[actor.uid],actor):hide();set_process(false);return
	elapsed+=delta
	if elapsed>=0.35:elapsed=0.0;refresh()
