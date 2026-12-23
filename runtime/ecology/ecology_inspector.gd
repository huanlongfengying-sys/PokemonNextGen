extends PanelContainer
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Needs=preload("res://runtime/ecology/ecology_needs.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const Traits=preload("res://runtime/ecology/ecology_social_traits.gd")
const Injury=preload("res://runtime/ecology/ecology_injury.gd")
const Stamina=preload("res://runtime/ecology/ecology_combat_stamina.gd")
const Partner=preload("res://runtime/ecology/ecology_partner.gd")
const Berries=preload("res://runtime/ecology/ecology_berries.gd")
const STAT_NAMES={"HP":"生命","ATTACK":"物攻","DEFENSE":"物防","SPECIAL_ATTACK":"特攻","SPECIAL_DEFENSE":"特防","SPEED":"速度"}
const NATURES={"HARDY":"勤奋","LONELY":"怕寂寞","BRAVE":"勇敢","ADAMANT":"固执","NAUGHTY":"顽皮","BOLD":"大胆","DOCILE":"坦率","RELAXED":"悠闲","IMPISH":"淘气","LAX":"乐天","TIMID":"胆小","HASTY":"急躁","SERIOUS":"认真","JOLLY":"爽朗","NAIVE":"天真","MODEST":"内敛","MILD":"慢吞吞","QUIET":"冷静","BASHFUL":"害羞","RASH":"马虎","CALM":"温和","GENTLE":"温顺","SASSY":"自大","CAREFUL":"慎重","QUIRKY":"浮躁"}
const ROWS=[["hp","生命 HP",Color("6bbd81")],["food","饱腹",Color("d3ad60")],["water","水分",Color("6cbce8")],["energy","体力 SP",Color("ebcd73")],["sleep","疲劳",Color("8ea9df")],["clean","清洁",Color("87cfbd")],["reserve","营养储备",Color("b5c98a")],["entertainment","娱乐",Color("b19bdf")],["social","社交",Color("e8a6ba")],["stress","压力",Color("dd8c75")]]
var body:VBoxContainer
var heading:Label
var partner_banner:Label
var individual_banner:Label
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
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT);anchor_bottom=1.0;offset_left=-330;offset_right=-10;offset_top=64;offset_bottom=-10
	var margin:=MarginContainer.new(); margin.add_theme_constant_override("margin_left",12); margin.add_theme_constant_override("margin_right",12); margin.add_theme_constant_override("margin_top",9); margin.add_theme_constant_override("margin_bottom",9); add_child(margin)
	var scroll:=ScrollContainer.new(); scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED; margin.add_child(scroll)
	body=VBoxContainer.new(); body.size_flags_horizontal=Control.SIZE_EXPAND_FILL; body.add_theme_constant_override("separation",5); scroll.add_child(body)
	heading=line(body,"个体观察",20,Color("f2faf3"))
	partner_banner=line(body,"",14,Color("e4d99a"))
	individual_banner=line(body,"",13,Color("b8dfcf"))
	meta=line(body,"",13,Color("a6c4b7"))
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
	var story_header:=HBoxContainer.new();actor_rows.add_child(story_header)
	var ribbon:=TextureRect.new();ribbon.texture=preload("res://runtime/pokemon_art/items/BLUERIBBON.png");ribbon.custom_minimum_size=Vector2(18,18);ribbon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;ribbon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;story_header.add_child(ribbon)
	line(story_header,"关系与经历",15,Color("a8d5a0")); relations=line(actor_rows,"",13); history=line(actor_rows,"",13,Color("a6c4b7"))
	hide()

func gauge(key:String,value:float,maximum:float=100,active:bool=true)->void:
	var g:Dictionary=gauges[key]; g.row.visible=active
	if not active: return
	g.bar.max_value=maxf(1,maximum); g.bar.value=value; g.label.text="%d/%d"%[roundi(value),roundi(maximum)] if key=="hp" else "%d"%roundi(value)

## Same stable personal-ID tie break used by classic individual summaries.
## Nothing is rerolled or awarded by opening this read-only presentation.
static func individual_summary(w,a:Dictionary)->String:
	var order:Array=STAT_NAMES.keys();var pivot:=posmod(int(a.personal_id),order.size());var best:String=order[pivot]
	for i in range(1,order.size()):
		var k:String=order[(i+pivot)%order.size()]
		if int(a.iv.get(k,0))>int(a.iv.get(best,0)):best=k
	var t:=Traits.traits(a);var genes:Dictionary=a.get("birth_aptitude",{})
	var bits:Array[String]=["个体优势：%s IV %d/31"%[STAT_NAMES[best],a.iv[best]]]
	# A perfect physical IV does not make a low-attack species a physical
	# attacker. Describe actual current stats separately from inherited IVs.
	var stats:Dictionary=w.individual.stats(a)
	var physical:int=stats.get("ATTACK",0);var special:int=stats.get("SPECIAL_ATTACK",0)
	if physical>0 and special>0:
		bits.append("当前能力："+("偏物攻" if physical>special*1.2 else "偏特攻" if special>physical*1.2 else "双攻相近"))
	var rare:=Partner.appraisal(w,a)
	if not rare.is_empty():bits.append("稀有："+"、".join(rare))
	bits.append("性格："+("勇于冒险" if t.courage>=0.63 else "谨慎避险" if t.courage<=0.37 else "风险态度平衡")+" · "+("喜欢交往" if t.social>=0.63 else "偏爱独处" if t.social<=0.37 else "适度社交"))
	Berries.rows()
	var preference:Dictionary=Berries.natures.get(a.nature,{})
	var flavor:String=str(preference.get("like",""));var names={"spicy":"辣","dry":"涩","sweet":"甜","bitter":"苦","sour":"酸"}
	if names.has(flavor):bits.append("喜欢的口味："+str(names[flavor]))
	if int(genes.get("learning",50))>=85:bits.append("学习资质优秀，适合长期靶练")
	if int(genes.get("reaction",50))>85:bits.append("敏锐感知：额外视觉系数 +%.1f%%"%(12.0*clampf((float(genes.reaction)-85.0)/15.0,0.0,1.0)))
	for k in ["cold","heat"]:
		var allele:int=a.get("birth_acclimation",{}).get(k,0)
		if allele>0:bits.append(("先天耐寒" if k=="cold" else "先天耐热")+" +%.1f°C"%(float(allele)*0.1))
	var acclaim:=Traits.acclaim(a)
	if acclaim!="":bits.append("历练称号："+acclaim)
	var styles:Array[String]=[]
	for k in Traits.LIFE_KEYS:
		var n:=Traits.lived(a,k)
		if n<=0:continue
		styles.append(Traits.LIFE_NAMES[k]+(" %.1f°C"%Traits.thermal_bonus(a,-1.0 if k=="cold" else 1.0) if k in ["cold","heat"] else " %d"%n))
	if not styles.is_empty():bits.append("后天历练："+"、".join(styles))
	var best_record:Dictionary={};var score:=0.0
	for r in w.Realtime.Program.records(a).values():
		if int(r.get("hits",0))<w.Realtime.Program.MASTERY_HITS or not r.get("equipped",false):continue
		var performance:Dictionary=r.get("performance",{})
		var merit:=float(performance.get("damage",0))/maxf(1.0,float(performance.get("cost",1)))
		if merit>score:score=merit;best_record=r
	if not best_record.is_empty():bits.append("实战绝技："+w.Realtime.Program.describe(best_record.recipe))
	return "\n".join(bits)

## The original per-owner milestone record is the sole history authority.
## Present a chronology, including former companions; never award a title
## or invent an encounter just because this panel was opened.
static func experience_timeline(a:Dictionary,owner:String)->Array[String]:
	var rows:Array=[]
	for k in Partner.LABELS:
		var row:=Partner.owner_row(a,owner,k)
		if row.get("trainer","")!=owner:continue
		rows.append({"kind":k,"first":int(row.first),"last":int(row.last),"count":int(row.count),"detail":str(row.detail)})
	rows.sort_custom(func(x,y):return x.last>y.last if x.last!=y.last else x.kind<y.kind)
	var out:Array[String]=[]
	for r in rows:
		var dates:="第%d日 %02d:%02d"%[r.first/1440+1,r.first%1440/60,r.first%60]
		if r.last!=r.first:dates+=" → 第%d日 %02d:%02d"%[r.last/1440+1,r.last%1440/60,r.last%60]
		out.append(dates+" · "+Partner.LABELS[r.kind]+" ×%d"%r.count+("\n　"+r.detail if r.detail!="" else ""))
	return out

static func next_action(w,a:Dictionary,owner:String)->String:
	if a.hp<=0 or Vitals.percent(a)<45:return "先安全休养、治疗，再参与活动"
	if a.hunger>=30 or a.thirst>=40:return "先找食水；恢复后再挑战"
	if a.energy<45 or a.sleep_pressure>=65:return "安排休息，保留训练体力"
	if w.Trainer.contained(a):return "放出伙伴，实际相处或探索"
	if not w.Experience.attention_request(a,owner,w.minute).is_empty():return "伙伴正在寻找关注，可在靠近后主动交流"
	var research:Dictionary=a.get("skill_research",{})
	if not research.is_empty() and int(research.get("trials",0))>=12 and int(research.get("hits",0))<w.Realtime.Program.MASTERY_HITS:return "当前实验遇到瓶颈，休息后可尝试新的合法构造"
	if not research.is_empty() and int(research.get("hits",0))<w.Realtime.Program.MASTERY_HITS:return "用训练靶练习当前合法研发技能"
	if not research.is_empty() and not research.get("equipped",false):return "研发界面装备已熟练的技能"
	if Partner.count(a,owner,"company")<3:return "同行时按 F 共同观察野外个体，也可近距离陪伴交流"
	if w.Combat.trainer_challenge_ready(w,a):return "寻找自愿切磋的同级对手，或探索新的区域"
	return "保持健康，继续共同探索或训练"

func show_actor(w,a:Dictionary,name_zh:String,action_zh:String)->void:
	show(); actor_rows.show()
	var stats:Dictionary=w.individual.stats(a); var species:Dictionary=w.individual.species(a)
	var stage:String="蛋" if a.is_egg else Profiles.get_profile(a).stage
	heading.text="%s%s · Lv.%d%s"%["★ " if a.shiny else "",name_zh,int(a.level),"（蛋）" if a.is_egg else ""]
	var former:bool=Partner.count(a,w.Trainer.PLAYER,"joined")>0 and a.get("trainer_id","")!=w.Trainer.PLAYER
	individual_banner.visible=not a.is_egg and a.species_id!="HUMAN"
	if individual_banner.visible:individual_banner.text=individual_summary(w,a)
	partner_banner.visible=(a.get("custody","")=="trainer" or former) and not a.is_egg and a.species_id!="HUMAN"
	if partner_banner.visible:
		var owner:String=a.get("trainer_id","")
		if former:
			partner_banner.text="曾经的伙伴 · "+Partner.summary(a,w.Trainer.PLAYER)+"\n往日经历仍保留；当前归属："+("野生" if a.get("custody","")=="wild" else "其他训练家")
		else:
			partner_banner.text=Partner.summary(a,owner)+"\n"+Partner.specialty_text(a,owner)+"\n下一目标："+Partner.goal(a,owner)
			partner_banner.text+="\n现在可以："+next_action(w,a,owner)
			var combos:=Partner.learned_combinations(a,owner)
			if not combos.is_empty():partner_banner.text+="\n已习得战术："+ "、".join(combos)
			var research:Dictionary=a.get("skill_research",{})
			if not research.is_empty():
				partner_banner.text+="\n当前训练："+w.Realtime.Program.describe(research.recipe)+" · "+("已熟练" if research.hits>=w.Realtime.Program.MASTERY_HITS else "%d/%d次有效命中"%[research.hits,w.Realtime.Program.MASTERY_HITS])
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
		var implemented:String=w.Realtime.Program.AbilityEffects.description(a.ability)
		if implemented!="":battle.text+="\n实际效果："+implemented
		var genes:Dictionary=a.get("birth_aptitude",{})
		battle.text+="\n先天资质  学习 %d  能量 %d  反应 %d  繁殖 %d"%[genes.get("learning",50),genes.get("energy",50),genes.get("reaction",50),genes.get("fertility",50)]
		var appraisal:=Partner.appraisal(w,a)
		if not appraisal.is_empty():battle.text+="\n稀有特征："+ "、".join(appraisal)
		var guidance:=Partner.appraisal_guidance(a)
		if guidance!="":battle.text+="\n培养方向："+guidance
		var iv_sum:=0
		for v in a.iv.values():iv_sum+=int(v)
		battle.text+="\n个体值总和 %d/186"%iv_sum
		battle.text+="\n努力值 HP %d · 攻 %d · 防 %d\n特攻 %d · 特防 %d · 速 %d"%[a.ev.HP,a.ev.ATTACK,a.ev.DEFENSE,a.ev.SPECIAL_ATTACK,a.ev.SPECIAL_DEFENSE,a.ev.SPEED]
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
	var recent:Array[String]=[]; var names:Dictionary={"eat_leaf":"食叶","nectar":"采蜜","drink":"饮水","pollinate":"授粉","play_completed":"玩耍","groom_completed":"清洁","evolution":"进化","hatch":"孵化","egg_laid":"出生","spar_started":"接受切磋","spar_finished":"完成切磋","spar_cancelled":"切磋中断","hit":"受击","death":"死亡","partner_shared_observation":"共同观察野外个体"}
	names.merge({"life_trauma":"遭遇重创","life_overcame":"脱险或逆境取胜","life_attention":"主动寻求关注","life_attention_arrived":"主动重逢","reunion_departure":"追寻昔日伙伴","life_rivalry":"友好竞争","life_research_plan":"自主研发"})
	for i in range(a.memories.size()-1,-1,-1):
		var e:Dictionary=a.memories[i]
		if names.has(e.kind): recent.append("第%d日 %02d:%02d %s"%[int(e.minute)/1440+1,int(e.minute)%1440/60,int(e.minute)%60,names[e.kind]])
		if recent.size()>=3: break
	history.text="近期经历：\n"+"\n".join(recent) if not recent.is_empty() else "暂无近期记录"
	if not a.is_egg:
		var owner:String=w.Trainer.PLAYER if former else a.get("trainer_id","")
		if owner!="":
			var story:=experience_timeline(a,owner)
			if not story.is_empty():history.text=("与玩家的往日经历：\n" if former else "共同经历（最近在前）：\n")+"\n".join(story)+"\n\n"+history.text
