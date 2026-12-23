extends "res://runtime/ecology/ecology_fieldwork_core.gd"
## Formal scene input and presentation only.
var rows:Array=[]
var last_receipt:Variant=null
var next_hint:=0
var focus_checked_minute:=-1
var hint_checked_minute:=-1
var hint_world:=0
var hint_dispatch:Array=[]
func prepare_hint_dispatch()->void:
	if not hint_dispatch.is_empty():return
	var seen:Dictionary={}
	for k in ["rare_hunted","last_stand","succession","fallen","ascended","prodigy","awakening","pack","war"]:
		var spec:Dictionary=ENCOUNTERS[k]
		hint_dispatch.append([spec.event,spec.label,k]);seen[k]=true
		if spec.has("also"):hint_dispatch.append([spec.also,spec.label,k])
	hint_dispatch.append_array([["hunt_started","附近传来追逐声",""],["wound_received","附近传来受伤的叫声",""],["nest_material","附近有筑巢动静",""]])
	for k in ENCOUNTERS:
		var spec:Dictionary=ENCOUNTERS[k]
		if spec.has("event") and not spec.get("site",false) and not seen.has(k):hint_dispatch.append([spec.event,spec.label,k])
func consume(g)->int:
	var w=g.ecology
	if w==null or w.fieldwork_receipts.is_empty():return 0
	var events:Array=w.fieldwork_receipts;w.fieldwork_receipts=[]
	var earned:=consume_rows(w,events)
	if earned>0:g.live_save_dirty=true
	return earned
func npc_rumor(g,uid:String)->String:
	var w=g.ecology
	var a:Dictionary=w.animals.get(uid,{})
	if a.is_empty() or a.get("player_avatar",false) or not w.HumanNPC.available(w,a) or not a.get("human_job",{}).is_empty() or not w.Trainer.contact(w,w.Trainer.PLAYER,g.cell,a,3):return "居民现在不方便交谈"
	var respect:=local_repute(w)
	var relation:Dictionary=w.Trainer.relation(a,w.Trainer.PLAYER)
	var familiar:bool=respect>=3 or int(relation.trust)>=10
	if w.Trainer.greet(w,w.Trainer.PLAYER,g.cell,uid):
		if familiar and mark_credit(w,"trade","talk:"+uid):w.Trainer.Relations.contact(a,w.Trainer.PLAYER,0,w.minute,true)
		consume(g);g.live_save_dirty=true
	var prefix:="听说过附近的事迹。" if respect>=3 else "附近要小心。"
	if not familiar:return prefix+" 多相处几次，再来打听消息。"
	for r in scan(w,w.pos(a.cell)):
		if r.kind!="scout" and r.kind!="salvage" and w.distance(g.cell,r.p)<=18+rank(0)*6:
			focus=r;owner=w.get_instance_id()
			return prefix+" "+r.label+" · "+bearing(r.p-g.cell)+" · 按 F 查看"
	var legacy=preload("res://runtime/ecology/ecology_world_legacy.gd")
	var here:Vector2i=w.pos(a.cell)
	var clue:Dictionary=legacy.relic_clue(w,here,12)
	if clue.is_empty():clue=legacy.local_clue(w,here,12)
	if not clue.is_empty():return prefix+" 亲眼见过的寻宝线索 · "+bearing(clue.p-g.cell)+" · 按 F 观察现场"
	var old:Array=legacy.nearby_history(w,here)
	if not old.is_empty():return prefix+" 当地旧闻 · 第%d日 · "%(int(old[0].minute/1440)+1)+legacy.KINDS[old[0].kind]
	return prefix+" 暂时没有新的动静。"
func hint(g)->void:
	var w=g.ecology
	if pursuit_world==w.get_instance_id() and not pursuit.is_empty() and focus_checked_minute!=w.minute:
		var lead:=pursuit_row(w,g.cell,w.Trainer.PLAYER)
		focus=lead;owner=w.get_instance_id();focus_checked_minute=w.minute
	if not focus.is_empty() and owner==w.get_instance_id():
		if focus.kind=="trail":
			var resource:Dictionary=w.resources.get(focus.id,{})
			var t:Dictionary=resource.get("environment",{}).get("track",{})
			if not Tracks.fresh(resource,w.minute) or Tracks.token(t)!=focus.token:focus={}
		elif rule_for(focus.kind).get("domain","")=="actor" and focus_checked_minute!=w.minute:
			focus_checked_minute=w.minute
			var a:Dictionary=w.animals.get(focus.id,{})
			if not wild(a) or not w.Trainer.physical_contact(w,g.cell,a,18+rank(0)*6) and (not focus.has("scout_by") or not Partner.scout_still_valid(w,w.Trainer.PLAYER,g.cell,a,focus.scout_by)):focus={}
			else:
				focus.p=w.pos(a.cell)
				if focus.kind=="aid" and w.Vitals.percent(a)>=75.0 and a.get("bleeding",0)<=0:focus={}
				elif focus.kind=="hunt" and a.get("bird_hunt",{}).get("prey","")!=focus.token:focus={}

	if hint_world!=w.get_instance_id():hint_world=w.get_instance_id();hint_checked_minute=-1;next_hint=0;last_receipt=null
	if not g.is_ecology_map(g.map_id) or g.auto_player.enabled or g.player_hud_timeout>0 or w.minute<next_hint or hint_checked_minute==w.minute or w.events.is_empty() or is_same(last_receipt,w.events.back()):return
	hint_checked_minute=w.minute
	last_receipt=w.events.back()
	var body:Dictionary=g.native_avatar.body(g)
	if not body.is_empty():
		var pursuits:Array=w.recent_events("wild_pursuit_step")
		for i in range(pursuits.size()-1,-1,-1):
			var e:Dictionary=pursuits[i]
			if w.minute-int(e.minute)>10:break
			var attacker:Dictionary=w.animals.get(e.uid,{})
			if e.data.target!=body.uid or not wild(attacker) or not w.Trainer.physical_contact(w,g.cell,attacker,8):continue
			g.player_feedback("曾经结怨的"+w.Profiles.name_of(attacker.species_id)+"正在追来！")
			next_hint=w.minute+30;return
	for k in ["fire","erosion","breach","waterway","ruin","flood","kill_site"]:
		var spec:Dictionary=ENCOUNTERS[k]
		var history:Array=w.recent_events(spec.event)
		if history.is_empty():continue
		var e:Dictionary=history.back()
		if w.minute-int(e.minute)>10:continue
		var site:=site_row(w,k,e)
		if site.is_empty() or w.distance(g.cell,site.p)>18+rank(0)*6 or cooling(w,site):continue
		if not w.Habitat.sight_clear(w,Vector3(g.cell.x*32,g.cell.y*32,16),Vector3(site.p.x*32,site.p.y*32,8)):continue
		g.player_feedback(spec.label+" · "+bearing(site.p-g.cell)+" · 按 F 查看")
		next_hint=w.minute+30;return
	prepare_hint_dispatch()
	var latest:Dictionary={}
	var contacts:Dictionary={}
	var radius:=18+rank(0)*6
	for pair in hint_dispatch:
		var kind:String=pair[0]
		if not latest.has(kind):
			var events:Array=w.recent_events(kind)
			latest[kind]=events.back() if not events.is_empty() else {}
		var e:Dictionary=latest[kind]
		if e.is_empty():continue
		if w.minute-int(e.minute)>10:continue
		var a:Dictionary=w.animals.get(e.uid,{})
		if not wild(a) or w.distance(g.cell,w.pos(a.cell))>radius:continue
		if e.kind=="hunt_started" and not a.has("bird_hunt"):continue
		if not contacts.has(a.uid):contacts[a.uid]=w.Trainer.physical_contact(w,g.cell,a,radius)
		if not contacts[a.uid]:continue
		if pair[2]!="" and not event_live(w,pair[2],a,e,g.cell):continue
		g.player_feedback(pair[1]+" · "+bearing(w.pos(a.cell)-g.cell)+" · 按 F 查看")
		next_hint=w.minute+30;return
func open(g)->void:
	consume(g)
	var w=g.ecology
	var hero:Dictionary=g.native_avatar.body(g)
	if hero.is_empty():return
	owner=w.get_instance_id()
	rows=scan(w,g.cell)
	if pursuit.is_empty():
		for r in rows:
			if r.kind in ["shiny","talented"] and not r.get("stale",false):
				remember_sighting(w,r);focus=r;break
	if not is_instance_valid(g.trainer_menu):
		g.trainer_menu=PopupMenu.new();g.trainer_menu.theme=g.player_ui_theme;g.add_child(g.trainer_menu);g.trainer_menu.id_pressed.connect(g.trainer_context_selected)
	var menu:PopupMenu=g.trainer_menu
	menu.clear();g.trainer_menu_rows.clear()
	menu.add_theme_color_override("font_separator_color",Color("37526a"))
	menu.add_theme_color_override("font_disabled_color",Color("37526a"))
	menu.add_theme_constant_override("v_separation",9)
	normalize()
	menu.add_separator("野外行动  ·  Lv.%d  经验 %d  声望 %d / 本区 %d"%[hero.level,hero.exp,state.repute,local_repute(w)])
	var lessons:PackedStringArray=[]
	for k in TOPICS:
		if knowledge_rank(k)>0:lessons.append("%s %d"%[TOPICS[k].name,knowledge_rank(k)])
	if lessons.is_empty():menu.add_separator("实地见闻  ·  暂无")
	else:
		for first in range(0,lessons.size(),3):menu.add_separator("见闻  ·  "+" / ".join(lessons.slice(first,first+3)))
	var info:PackedStringArray=[]
	for i in range(3):info.append("%s %d  (%d/%s)"%[BRANCH[i],rank(i),state.practice[i],["2","6","15","满"][rank(i)]])
	menu.add_separator("     ".join(info))
	menu.add_separator("追踪扩大范围  ·  救护提高疗效  ·  周旋降低干预消耗")
	var legacy=preload("res://runtime/ecology/ecology_world_legacy.gd")
	var clue:Dictionary=legacy.local_clue(w,g.cell)
	if not clue.is_empty():menu.add_separator("矿脉异光 · "+bearing(clue.p-g.cell)+" · 最后矿层可能藏有夹晶")
	var relic:Dictionary=legacy.relic_clue(w,g.cell)
	if not relic.is_empty():menu.add_separator("废弃储物箱 · "+bearing(relic.p-g.cell)+" · 可能留有旧时代遗物")
	var camp:Dictionary=legacy.camp(w,g.cell)
	if camp.level>0:menu.add_separator("附近"+["","临时营地","生活据点","生产据点"][camp.level]+" · 设施 %d"%camp.count)
	if camp.builders.has("trainer:player"):menu.add_separator("亲手建设 · %d 座设施"%camp.builders["trainer:player"])
	for group in camp.groups:menu.add_separator("当地聚落 · %d 名成员"%group.members+(" · 建设中 "+group.goal if group.goal!="" else ""))
	for entry in legacy.nearby_history(w,g.cell):menu.add_separator("旧闻 · 第%d日 · "%(int(entry.minute/1440)+1)+legacy.KINDS[entry.kind]+(" · "+legacy.LABELS.get(entry.item,entry.item) if entry.has("item") else ""))
	if rows.is_empty():menu.add_separator("附近很安静，换片水岸或树林试试")
	for i in range(rows.size()):
		var r:Dictionary=rows[i]
		if r.get("stale",false):
			g.trainer_menu_item("%s · %s › 搜寻（并非当前位置）"%[r.label,bearing(r.p-g.cell)],"field",str(i))
			continue
		if r.kind=="trail" and state.known.has("trail"):
			var t:Dictionary=w.resources[r.id].environment.track
			r.label+=" · "+w.Profiles.name_of(t.species)
			if knowledge_rank("trail")>=2:r.label+=" · 剩余%d分"%(Tracks.track_lifetime(w.resources[r.id])-w.minute+int(t.minute))
		if r.kind=="nest" and r.token!="build" and state.known.has("nest"):
			r.label+=" · 枝条%d"%int(w.resources[r.id].get("environment",{}).get("products",{}).get("branch",0))
		if r.kind=="hunt" and knowledge_rank("hunt")>0:r.label+=" · 猎手Lv.%d"%w.animals[r.id].level
		if r.kind=="hunt" and knowledge_rank("watch")>0:
			var ratio:=intervention_ratio(w,hero,w.animals[r.id])
			r.label+=" · "+("有把握" if ratio>=1.0 else "危险，建议旁观")
			if knowledge_rank("watch")>=2:r.label+=" (%d%%)"%roundi(ratio*100.0)
		if r.kind=="aid" and knowledge_rank("aid")>=2:
			var patient:Dictionary=w.animals[r.id]
			if patient.get("bleeding",0)>0:r.label+=" · 流血"
			if float(patient.get("infection_load",0))>=20.0:r.label+=" · 感染"
		var action:String={"hunt":"惊走猎手","aid":"包扎","trail":"辨认","nest":"查看或修补","scout":"观察或尝试接触","den":"查看洞口","reunion":"打招呼","salvage":"拾取遗留物资","fruit":"采摘或拾取","exposed_egg":"查看或修补蛋巢","adopt_egg":"携带孵化"}.get(r.kind,"实地观察")
		if r.kind=="storm_nursery":action="经亲代许可修补"
		if r.token=="build":action="就地搭巢"
		var near:bool=nearby(w,g.cell,r)
		var engaged:bool=r.kind=="hunt" and w.duel_of(r.id)!=""
		if engaged:action="观察交战"
		var prompt:String=action+" −%d体力"%cost("watch" if engaged else r.kind) if near else ("前往" if g.in_bounds(r.p,g.current) else "前往区域边界")
		if near and r.get("observed",false):prompt="已观察 · 可继续接触或捕捉"
		g.trainer_menu_item("%s   ·   %s   ›  %s"%[r.label,bearing(r.p-g.cell),prompt],"field_watch" if engaged and near else "field",str(i))
		if r.kind in ["shiny","talented"] and r.get("observed",false) and r.distance>3:
			g.trainer_menu_item("谨慎靠近最后目击地点 · 不自动投球","field_approach",str(i))
		if r.kind=="hunt" and near and not engaged:
			g.trainer_menu_item("旁观追逐 · 不打断捕食", "field_watch",str(i))
			g.trainer_menu_item("截猎并投球 · 按真实实力判定", "field_ball",str(i))
		if r.kind in ["hunt","last_stand","rare_hunted","pack"] and r.distance<=5 and not hunt_session(w,w.animals[r.id],w.duel_of(r.id)).is_empty():
			g.trainer_menu_item("震慑猎手 · 中断真实捕猎战斗 −12体力","field_truce",str(i))
		if r.kind=="exposed_egg" and near:
			g.trainer_menu_item("携带孵化 · 预留普通球 ×1 与队位","field_adopt",str(i))
		if r.kind=="aid" and near:
			var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
			if bag!=null and bag.quantity("POTION")>0:g.trainer_menu_item("使用伤药 ×1 · 原生道具疗效","field_medicine",str(i))
		if r.kind=="war" and r.distance<=5 and w.duel_of(r.id)!="":
			g.trainer_menu_item("尝试停战 · 双方实力与关系判定","field_truce",str(i))
			var war:Dictionary=w.duels[w.duel_of(r.id)]
			var sides:Array=w.Competition.contest_sides(w,war)
			if sides.size()==2:
				for side in range(2):
					var leader:Dictionary=w.animals[sides[side][0]]
					if not w.Competition.support_edges(w,war,hero,side).is_empty():g.trainer_menu_item("援助"+w.Profiles.name_of(leader.species_id)+"一方 · 实际参战","field_support_"+str(side),str(i))
		if r.kind in ["overlord","raid","war","fallen","ascended","prodigy","revenge"] and r.distance<=3:
			var sid:String=w.duel_of(r.id)
			if sid=="" or w.Realtime.Group.mergeable(w.duels[sid]):
				g.trainer_menu_item("主动挑战 / 介入可接入战斗","field_challenge",str(i))
		if r.kind in ["stray","shiny","talented","fallen","prodigy","rare_hatch"] and r.distance<=5 and (not r.has("scout_by") or w.Trainer.physical_contact(w,g.cell,w.animals[r.id],5)):
			g.trainer_menu_item("尝试投球 · 真实捕捉条件","field_stray_ball",str(i))
		if r.kind in ["scout","aid","reunion","intrusion","stray","talented","weather_escape","raid","war","overlord"] and r.distance<=8 and w.Entities.Berries.offering_item(w,w.Trainer.PLAYER)!="":
			g.trainer_menu_item("放置树果 ×1 · 退开等待","field_offer",str(i))
	menu.add_separator("到达后按 F 再行动  ·  本区声望 ≥3 提高救护信任")
	menu.reset_size();menu.popup_centered()
func choose(g,index:int,ball:bool=false,watch:bool=false,medicine:bool=false,offering:bool=false,challenge:bool=false,stray_ball:bool=false,truce:bool=false,support:int=-1,adopt:bool=false,approach:bool=false)->void:
	var w=g.ecology
	if index<0 or index>=rows.size() or owner!=w.get_instance_id() or not g.is_ecology_map(g.map_id) or g.busy or w.biology_pending() or g.human_fight.active():
		g.player_feedback("现场正在变化，请稍后按 F 再看");return
	var r:Dictionary=rows[index].duplicate()
	if r.get("stale",false):
		var lead:=pursuit_row(w,g.cell,w.Trainer.PLAYER)
		if lead.is_empty():g.player_feedback("痕迹已失效，请重新寻找");return
		r=lead
		if r.get("stale",false):
			g.player_nav_cancel()
			var goal:Vector2i=g.player_nav_choose(r.p)
			if goal.x<0 or w.distance(goal,r.p)>2:g.player_feedback("旧痕迹附近无可达落脚点");return
			g.player_nav_goal=goal;g.player_nav_world=owner;g.player_nav_map=g.map_id
			focus=r;g.player_feedback("搜寻最后痕迹，抵达后按 F；目标可能已离开");return
	var a:Dictionary=w.animals.get(r.id,{})
	if r.kind=="scout" and a.is_empty():a=w.habitat_records.get(r.id,{})
	if r.kind in ["exposed_egg","adopt_egg"]:
		if not exposed_egg(w,a):g.player_feedback("蛋的状态已经变化");return
		r.p=w.pos(a.cell)
	if actor_domain(r.kind):
		if (r.kind=="salvage" and (a.is_empty() or a.alive)) or (r.kind!="salvage" and not wild(a)):g.player_feedback("目标已经离开");return
		if r.kind in ["shiny","talented"]:
			var perceived:bool=w.Trainer.physical_contact(w,g.cell,a,18+rank(0)*6) or (r.has("scout_by") and Partner.scout_still_valid(w,w.Trainer.PLAYER,g.cell,a,r.scout_by))
			if not perceived:
				g.player_feedback("目标离开视野，按 F 搜索最后痕迹");return
			r.p=w.pos(a.cell);remember_sighting(w,r)
		r.p=w.pos(a.cell)
	if approach and r.kind in ["shiny","talented"]:
		# Try legal approach positions around the newly witnessed body.
		# The previous single radial cell could lie behind an obstacle.
		var target:Vector2i=r.p
		g.player_nav_cancel()
		var options:Array[Vector2i]=[]
		for y in range(-3,4):
			for x in range(-3,4):
				var p:=target+Vector2i(x,y)
				if w.distance(target,p) not in [2,3] or not g.player_nav_in_bounds(p) or not w.walkable(p):continue
				if not w.Trainer.physical_contact(w,p,a,3):continue
				options.append(p)
		options.sort_custom(func(p,q):return w.distance(g.cell,p)<w.distance(g.cell,q))
		var goal:=Vector2i(-1,-1)
		for p in options.slice(0,8):
			var candidate:Vector2i=g.player_nav_choose(p)
			if candidate.x>=0 and w.distance(candidate,target) in [2,3] and w.Trainer.physical_contact(w,candidate,a,3):
				goal=candidate;break
		if goal.x<0:
			g.player_nav_cancel();g.player_feedback("没有可达的接近位置");return
		g.player_nav_goal=goal;g.player_nav_world=owner;g.player_nav_map=g.map_id
		focus=r;g.player_feedback("靠近目击地点；野生个体仍可能逃离或警戒");return
	if r.kind=="hunt" and (a.get("bird_hunt",{}).get("prey","")!=r.token or not wild(w.animals.get(r.token,{})) or a.bird_hunt.get("caught",false)):
		g.player_feedback("追逐已经结束");return
	if adopt and r.kind in ["exposed_egg","adopt_egg"]:
		g.player_feedback(resolve(g,r,false,false,-1,true));return
	if support in [0,1] and r.kind=="war":
		r.kind="support";g.player_feedback(resolve(g,r,false,false,support));return
	if truce and r.kind=="war":
		r.kind="truce";g.player_feedback(resolve(g,r));return
	if truce and r.kind in ["hunt","last_stand","rare_hunted","pack"]:
		r.source=r.kind;r.kind="break_hunt";g.player_feedback(resolve(g,r));return
	if challenge and r.kind in ["overlord","raid","war","fallen","ascended","prodigy","revenge"]:
		r.kind="challenge";g.player_feedback(resolve(g,r));return
	if stray_ball and r.kind in ["stray","shiny","talented","fallen","prodigy","rare_hatch"]:
		if r.kind=="stray" and not visible_stray(w,a,g.cell):g.player_feedback("幼体已经不再离群");return
		g.player_order("throw",r.id,"",g.player_ball_choice);return
	if offering and actor_domain(r.kind):
		r.kind="offering"
		g.player_feedback(resolve(g,r));return
	if watch and r.kind=="hunt":
		r.kind="watch"
		g.player_feedback(resolve(g,r));return
	if medicine and r.kind=="aid":
		g.player_feedback(resolve(g,r,false,true));return
	if ball and r.kind=="hunt":
		var victim:Dictionary=w.animals[r.token]
		var hero:Dictionary=g.native_avatar.body(g)
		if hero.is_empty():return
		var bag=w.Trainer.bag(w,w.Trainer.PLAYER)
		if bag==null or bag.quantity(g.player_ball_choice)<=0 or w.Trainer.capture_reason(w,w.Trainer.PLAYER,w.pos(hero.cell),victim)!="target_hunted":
			g.player_feedback("需有球和队位，且猎物须在五格内、可见并可捕获");return
		var outcome:=resolve(g,r,true)
		if a.has("bird_hunt"):g.player_feedback(outcome);return
		g.player_order("throw",r.token,"",g.player_ball_choice);return
	if not nearby(w,g.cell,r):
		g.player_nav_cancel()
		var target:Vector2i=r.p
		var crossing:bool=not g.player_nav_in_bounds(target)
		if not crossing and rule_for(r.kind).get("observe",false):
			# Stop outside the reaction radius rather than walking all the
			# way to a wild animal's body for a distant observation.
			var delta:=Vector2(g.cell-target)
			var span:float=maxf(1.0,absf(delta.x)+absf(delta.y))
			target+=Vector2i((delta/span*float(reach(r.kind)-1)).round())
		if crossing:
			target.x=w.SEAM_X-1 if g.cell.x<w.SEAM_X else w.SEAM_X
		var goal:Vector2i=g.player_nav_choose(target)
		if goal.x<0 or goal==g.cell and w.distance(g.cell,target)>2:
			for step in [0.75,0.5,0.25]:
				var midway:=Vector2i(Vector2(g.cell).lerp(Vector2(target),step).round())
				goal=g.player_nav_choose(midway)
				if goal.x>=0 and goal!=g.cell:break
		if goal.x<0:g.player_feedback("附近没有可达落脚点");return
		g.player_nav_goal=goal;g.player_nav_world=owner;g.player_nav_map=g.map_id
		focus=r;g.player_feedback("抵达边界后向"+("东" if r.p.x>g.cell.x else "西")+"跨区，按 F 再追踪" if crossing else "赶往"+r.label+"，抵达后按 F");return
	if r.get("observed",false):
		g.player_feedback("已观察 · 可选择投球或在安全距离尝试交流");return
	g.player_feedback(resolve(g,r))
func resolve(g,r:Dictionary,claim:bool=false,medicine:bool=false,support:int=-1,adopt:bool=false)->String:
	var w=g.ecology
	var result:=perform(w,g.native_avatar.body(g),r,{"claim":claim,"medicine":medicine,"side":support,"adopt":adopt})
	if result.ok:
		consume(g);g.native_avatar.publish(g);g.live_save_dirty=true;g.live_view_dirty=true
		focus=result.next;owner=w.get_instance_id()
		if r.kind in ["shiny","talented"] and not pursuit.is_empty():focus=pursuit_row(w,g.cell,w.Trainer.PLAYER)
	return result.message
