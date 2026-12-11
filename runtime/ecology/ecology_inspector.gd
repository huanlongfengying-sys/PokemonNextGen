extends PanelContainer
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Needs=preload("res://runtime/ecology/ecology_needs.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Injury=preload("res://runtime/ecology/ecology_injury.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const NATURES={"HARDY":"勤奋","LONELY":"怕寂寞","BRAVE":"勇敢","ADAMANT":"固执","NAUGHTY":"顽皮","BOLD":"大胆","DOCILE":"坦率","RELAXED":"悠闲","IMPISH":"淘气","LAX":"乐天","TIMID":"胆小","HASTY":"急躁","SERIOUS":"认真","JOLLY":"爽朗","NAIVE":"天真","MODEST":"内敛","MILD":"慢吞吞","QUIET":"冷静","BASHFUL":"害羞","RASH":"马虎","CALM":"温和","GENTLE":"温顺","SASSY":"自大","CAREFUL":"慎重","QUIRKY":"浮躁"}
const ROWS=[["hp","生命 HP",Color("6bbd81")],["food","饱腹",Color("d3ad60")],["water","水分",Color("6cbce8")],["energy","体力 SP",Color("ebcd73")],["sleep","疲劳",Color("8ea9df")],["clean","清洁",Color("87cfbd")],["reserve","营养储备",Color("b5c98a")],["entertainment","娱乐",Color("b19bdf")],["social","社交",Color("e8a6ba")],["stress","压力",Color("dd8c75")]]
var body:VBoxContainer
var heading:Label
var meta:Label
var battle:Label
var moves:Label
var relations:Label
var appearance:Label
var history:Label
var gauges:Dictionary={}
var actor_rows:VBoxContainer

func style(bg:Color,border:Color=Color.TRANSPARENT,radius:int=5)->StyleBoxFlat:
	var s:=StyleBoxFlat.new(); s.bg_color=bg; s.border_color=border; s.set_border_width_all(1 if border.a>0 else 0); s.set_corner_radius_all(radius); return s

func line(parent:Node,value:String,size:int=14,color:Color=Color("d6e0dc"))->Label:
	var l:=Label.new(); l.text=value; l.add_theme_font_size_override("font_size",size); l.add_theme_color_override("font_color",color); l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; parent.add_child(l); return l

func _ready()->void:
	add_theme_stylebox_override("panel",style(Color(0.06,0.11,0.10,0.94),Color("61837a"),8))
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT); offset_left=-330; offset_right=-10; offset_top=10; offset_bottom=630
	var margin:=MarginContainer.new(); margin.add_theme_constant_override("margin_left",12); margin.add_theme_constant_override("margin_right",12); margin.add_theme_constant_override("margin_top",9); margin.add_theme_constant_override("margin_bottom",9); add_child(margin)
	var scroll:=ScrollContainer.new(); scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED; margin.add_child(scroll)
	body=VBoxContainer.new(); body.size_flags_horizontal=Control.SIZE_EXPAND_FILL; body.add_theme_constant_override("separation",5); scroll.add_child(body)
	heading=line(body,"个体观察",20,Color("f2faf3")); meta=line(body,"",13,Color("a6c4b7"))
	actor_rows=VBoxContainer.new(); actor_rows.add_theme_constant_override("separation",3); body.add_child(actor_rows)
	line(actor_rows,"生理 · 心理",15,Color("a8d5a0"))
	for spec in ROWS:
		var row:=HBoxContainer.new(); actor_rows.add_child(row)
		var title:=line(row,spec[1],13); title.custom_minimum_size.x=70
		var bar:=ProgressBar.new(); bar.min_value=0; bar.max_value=100; bar.show_percentage=false; bar.custom_minimum_size=Vector2(116,9); bar.size_flags_horizontal=Control.SIZE_EXPAND_FILL; bar.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		bar.add_theme_stylebox_override("background",style(Color("273b36"),Color.TRANSPARENT,3)); bar.add_theme_stylebox_override("fill",style(spec[2],Color.TRANSPARENT,3)); row.add_child(bar)
		var value:=line(row,"",13); value.custom_minimum_size.x=58; value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		gauges[spec[0]]={"row":row,"bar":bar,"label":value}
	line(actor_rows,"战斗属性 · 种族值公式",15,Color("a8d5a0")); battle=line(actor_rows,"",14)
	moves=line(actor_rows,"",13)
	line(actor_rows,"华丽属性 · 原始值 / 255",15,Color("a8d5a0")); appearance=line(actor_rows,"",13)
	line(actor_rows,"关系与经历",15,Color("a8d5a0")); relations=line(actor_rows,"",13); history=line(actor_rows,"",13,Color("a6c4b7"))
	hide()

func gauge(key:String,value:float,maximum:float=100,active:bool=true)->void:
	var g:Dictionary=gauges[key]; g.row.visible=active
	if not active: return
	g.bar.max_value=maxf(1,maximum); g.bar.value=value; g.label.text="%d/%d"%[roundi(value),roundi(maximum)] if key=="hp" else "%d"%roundi(value)

func show_actor(w,a:Dictionary,name_zh:String,action_zh:String)->void:
	show(); actor_rows.show()
	var stats:Dictionary=w.individual.stats(a); var species:Dictionary=w.individual.species(a)
	var stage:String="蛋" if a.is_egg else Profiles.get_profile(a).stage
	heading.text="%s%s · Lv.%d%s"%["★ " if a.shiny else "",name_zh,int(a.level),"（蛋）" if a.is_egg else ""]
	var measure:=Profiles.Size.measurements(a,species,Profiles.get_profile(a))
	meta.text="#%s  %s  %s  %s\n%s · %.2fm / %.2fkg · %.1f日\n体型：%s · %.2f倍\n行为：%s"%[str(a.uid).get_slice(":",2),{"FEMALE":"雌","MALE":"雄","GENDERLESS":"无性别"}.get(a.gender,"未知"),NATURES.get(a.nature,a.nature),stage,"野生" if a.custody=="wild" else a.custody,measure.height,measure.weight,float(a.age)/1440,measure.tier,measure.scale,action_zh]
	if w.size_variation_enabled and not a.is_egg:
		meta.text+="\n种族基准：%.2fm / %.2fkg"%[float(species.height)/10.0,float(species.weight)/10.0]
		if Profiles.mobile(a): meta.text+="\n食水需求 %.2f倍 · 搬运上限 %.2fkg"%[Profiles.Size.demand(a,Profiles.get_profile(a)),Profiles.Size.carry_capacity(w,a)]
	if not str(a.target).is_empty(): meta.text+=" · "+str(a.target)
	if a.has("human_mind"):
		var mind:Dictionary=a.human_mind
		var aim:String=mind.aim
		meta.text+="\n自主目标："+(w.individual.catalog.display_name("items",aim) if aim!="" else "观察环境")
		var job:Dictionary=a.human_job
		if not job.is_empty():meta.text+="\n制作：%s · 剩余 %d 分钟"%[w.individual.catalog.display_name("items",w.HumanNPC.E.RECIPES[job.recipe].out),maxi(0,int(job.due)-w.minute)]
		meta.text+="\n已完成行动：%d"%int(mind.completed)
	var tribe_id:String=w.Tribes.group_of(w,a.uid)
	if tribe_id!="":
		var g:Dictionary=w.tribes[tribe_id]
		meta.text+="\n%s #%s · %d/%d%s · %s"%["聚落" if g.family=="human" else "族群",tribe_id.get_slice(":",1),g.members.size(),w.Tribes.CAPACITY,"人" if g.family=="human" else "只","首领" if g.leader==a.uid else "成员"]
		var work:Dictionary=g.get("human_work",{})
		if not work.is_empty():
			meta.text+="\n共同建设："+w.individual.catalog.display_name("items",work.goal)
			meta.text+=" · "+("负责施工" if work.worker==a.uid else "协作成员")
			if work.has("progress"):meta.text+="\n累计工时：%d/%d 分钟"%[int(work.progress),int(work.duration)]
		if g.leader==a.uid and not g.get("strategy",{}).is_empty():
			meta.text+="\n族群战略："+{"recover":"休养","gather":"凝聚族群","migration":"迁徙","patrol":"探索资源","border_watch":"守卫边界","nursery_watch":"保护幼体"}.get(g.strategy.goal,g.strategy.goal)
		if g.leader!="" and g.leader!=a.uid: meta.text+=" · 首领#"+g.leader.get_slice(":",2)
		if g.leader=="": meta.text+=" · 暂无首领"
		var mission:Dictionary=g.get("mission",{})
		if not mission.is_empty():
			var name_zh_duty:String={"patrol":"巡查资源","migration":"族群迁徙","nursery_watch":"看护幼体","border_watch":"领地边界集体巡逻"}.get(mission.kind,mission.kind)
			meta.text+="\n族群任务：%s · %s"%[name_zh_duty,"正在参与" if mission.slots.has(a.uid) else "未参与"]
		if g.has("territory"): meta.text+="\n活动范围中心：%d, %d"%[int(g.territory[0]),int(g.territory[1])]
	else: meta.text+="\n独立个体 · 无族群"
	var influence:Dictionary=w.Tribes.Strategy.influence(w,a)
	if influence.active:meta.text+="\n地区身份：霸主"
	var strategic_goal:String=w.Tribes.Strategy.region_goal(w,a)
	if strategic_goal!="":
		meta.text+="\n地区意图：%s · 自信 %.0f%%"%[{"recover":"休养","avoid":"避开强敌","expand":"扩大影响","defend":"守卫领地","explore":"探索"}.get(strategic_goal,strategic_goal),float(influence.confidence)*100.0]
	if not a.alive: meta.text+="\n已死亡 · 尸体剩余 %d 分钟"%maxi(0,int(a.get("corpse_until",w.minute))-w.minute)
	elif a.hp==0: meta.text+="\n昏厥 · 至少休养 %d 分钟"%maxi(0,int(a.get("ko_recover_at",w.minute))-w.minute)
	elif w.duel_of(a.uid)!="": meta.text+="\n切磋："+w.duel_of(a.uid)
	if a.alive and not a.is_egg and (Injury.pain(a)>0.0 or float(a.get("wound",0))>0.0 or float(a.get("infection_load",0))>0.0):
		meta.text+="\n疼痛 %.1f · 伤势 %.1f · 出血 %.1f"%[Injury.pain(a),float(a.get("wound",0)),float(a.get("bleeding",0))]
		if float(a.get("infection_load",0))>0:
			meta.text+="\n伤口%s %.1f"%["感染" if Injury.infected(a) else "污染",float(a.infection_load)]
	var mobile:bool=w.Profiles.biological_mobile(a)
	gauge("hp",a.hp,stats.HP,not a.is_egg); gauge("food",100-float(a.hunger),100,mobile); gauge("water",100-float(a.thirst),100,mobile); gauge("energy",a.energy,100,mobile); gauge("sleep",a.sleep_pressure,100,mobile); gauge("clean",a.cleanliness,100,mobile); gauge("reserve",a.reserve,100,(w.Profiles.stage(a,"larva") or w.Profiles.stage(a,"pupa")) and not a.is_egg); gauge("entertainment",a.entertainment,100,mobile); gauge("social",a.social,100,mobile); gauge("stress",a.stress,100,not a.is_egg)
	if a.is_egg:
		battle.text="孵化剩余：%d分钟"%maxi(0,1440-int(a.stage_age)); moves.text=""
	else:
		battle.text="物攻 %d    物防 %d    速度 %d\n特攻 %d    特防 %d    经验 %d\n特性：%s"%[stats.ATTACK,stats.DEFENSE,stats.SPEED,stats.SPECIAL_ATTACK,stats.SPECIAL_DEFENSE,a.exp,w.individual.catalog.display_name("abilities",a.ability)]
		var genes:Dictionary=a.get("birth_aptitude",{})
		battle.text+="\n先天资质  学习 %d  能量 %d  反应 %d  繁殖 %d"%[genes.get("learning",50),genes.get("energy",50),genes.get("reaction",50),genes.get("fertility",50)]
		var iv_sum:=0
		for v in a.iv.values():iv_sum+=int(v)
		battle.text+="\n个体值总和 %d/186"%iv_sum
		var lo:int=w.Identity.Individual.exp_at(int(a.level),str(species.growth_rate))
		var hi:int=w.Identity.Individual.exp_at(mini(100,int(a.level)+1),str(species.growth_rate))
		battle.text+="\n%s · %s"%[w.Experience.strength_band(int(a.level)),"经验已满" if a.level>=100 else "本级经验 %d / %d"%[int(a.exp)-lo,hi-lo]]
		battle.text+="\n成长效率 %.2f%% · 同级挑战为等级差基准"%[100.0*w.Experience.maturity_factor(int(a.level))]
		if w.realtime_combat_enabled and w.Realtime.supported(a):
			battle.text+="\n基础反应 %.3fs · 撞击判断 %.3fs"%[w.Realtime.Cognition.reaction_seconds(w,a),w.Realtime.Cognition.judgment_seconds(a,"TACKLE")]
			var memory:Dictionary=a.get("move_memory",{}).get("TACKLE",{})
			battle.text+="\n撞击熟悉 %.0f%% · 有效观察/受击%d次"%[100.0*w.Experience.move_familiarity(a,"TACKLE"),int(memory.get("seen",0))]
		var lines:Array[String]=[]
		for m in a.moves:
			if w.realtime_combat_enabled:
				if Stamina.COSTS.has(m.id): lines.append("%s · 体力%d · %s"%[w.individual.catalog.display_name("moves",m.id),int(Stamina.cost(m.id)/Stamina.UNIT),"冷却 %.1fs"%(float(Stamina.cooldown(a,m.id))/60.0) if Stamina.cooldown(a,m.id)>0 else "就绪" if Stamina.available(a,m.id) else "体力不足"])
				else: lines.append("%s（待即时化）"%w.individual.catalog.display_name("moves",m.id))
			else: lines.append("%s %d/%d"%[w.individual.catalog.display_name("moves",m.id),m.pp,w.individual.unit(a).max_pp(m.id,int(m.pp_ups))])
		moves.text="招式："+" · ".join(lines)
		if w.realtime_combat_enabled and w.Realtime.supported(a):
			moves.text+="\n紧急闪避 · 体力%d · %s"%[int(Stamina.cost("EVADE")/Stamina.UNIT),"冷却 %.1fs"%(float(Stamina.cooldown(a,"EVADE"))/60.0) if Stamina.cooldown(a,"EVADE")>0 else "就绪" if Stamina.available(a,"EVADE") else "体力不足"]
	var friends:Array=[]
	for id in a.relationships: friends.append([id,a.relationships[id].affinity,a.relationships[id].trust,a.relationships[id].contact_minutes])
	friends.sort_custom(func(x,y):return x[1]>y[1])
	var d:Dictionary=Traits.derived(w,a); var t:Dictionary=Traits.traits(a)
	appearance.visible=not a.is_egg
	appearance.text="帅气 %.1f  美丽 %.1f  可爱 %.1f\n聪明 %.1f  强壮 %.1f  光泽 %.1f\n表演 %.0f%%  亲和 %.0f%%  学习 %.0f%%\n勇气 %.0f%%  威慑 %.0f%%  组织 %.0f%%"%[a.contest.cool,a.contest.beauty,a.contest.cute,a.contest.smart,a.contest.tough,a.contest.sheen,d.performance*100,d.warmth*100,d.learning*100,d.courage*100,d.intimidation*100,d.leadership*100]
	relations.text="已认识 %d  ·  社交倾向 %.0f%%\n好奇心 %.0f"%[friends.size(),float(t.social)*100.0,Traits.curiosity(a)]
	if not a.is_egg: relations.text+="\n心情 %.0f · 安全感 %.0f"%[Needs.mood(a),Needs.safety(a)]
	var observer:Dictionary={}; var best:=999
	for other in w.animals.values():
		if other.uid==a.uid or not other.alive or other.is_egg: continue
		var distance:int=w.distance(w.pos(a.cell),w.pos(other.cell))
		if distance<best: best=distance; observer=other
	if not observer.is_empty() and best<=6 and not a.is_egg:
		relations.text+="\n#%s眼中的吸引力 %.0f%%\n对该同伴的吸引评价 %.0f%%"%[str(observer.uid).get_slice(":",2),Traits.attraction(observer,a,"social")*100,Traits.attraction(a,observer,"social")*100]
	if a.leisure_id!="" and w.activities.has(a.leisure_id):
		var session:Dictionary=w.activities[a.leisure_id]; relations.text+="\n活动参与者 %d  ·  %s"%[session.members.size(),"观众" if session.members[a.uid].role=="watcher" else "参与者"]
	if not a.courtship.is_empty(): relations.text+="\n求偶对象 #"+str(a.courtship.partner).get_slice(":",2)
	if not friends.is_empty(): relations.text+="\n最熟悉：#%s  好感 %d  信任 %d\n共同接触 %d分钟"%[str(friends[0][0]).get_slice(":",2),friends[0][1],friends[0][2],friends[0][3]]
	if not a.parents.is_empty(): relations.text+="\n亲代："+" / ".join(a.parents.map(func(id):return "#"+str(id).get_slice(":",2)))
	if a.has("family_guardian"):relations.text+="\n养母：#"+str(a.family_guardian).get_slice(":",2)
	var children:=0;var adopted:=0
	for other in w.animals.values():
		if a.uid in other.parents: children+=1
		if other.get("family_guardian","")==a.uid:adopted+=1
	if adopted>0:relations.text+="\n养子：%d只"%adopted
	if children>0: relations.text+="\n后代：%d只"%children
	if a.play_partner!="": relations.text+="\n玩伴：#"+str(a.play_partner).get_slice(":",2)
	var recent:Array[String]=[]; var names:Dictionary={"eat_leaf":"食叶","nectar":"采蜜","drink":"饮水","pollinate":"授粉","play_completed":"玩耍","groom_completed":"清洁","evolution":"进化","hatch":"孵化","egg_laid":"出生","spar_started":"接受切磋","spar_finished":"完成切磋","spar_cancelled":"切磋中断","hit":"受击","death":"死亡"}
	for i in range(a.memories.size()-1,-1,-1):
		var e:Dictionary=a.memories[i]
		if names.has(e.kind): recent.append("第%d日 %02d:%02d %s"%[int(e.minute)/1440+1,int(e.minute)%1440/60,int(e.minute)%60,names[e.kind]])
		if recent.size()>=3: break
	history.text="近期经历：\n"+"\n".join(recent) if not recent.is_empty() else "暂无近期记录"
