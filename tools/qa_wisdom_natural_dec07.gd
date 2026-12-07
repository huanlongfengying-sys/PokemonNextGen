extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Wisdom=preload("res://runtime/ecology/ecology_combat_wisdom.gd")
var events:=0
var paid:=0
var by_actor:Dictionary={}
func _initialize()->void:call_deferred("run")
func make()->Model:
	var w:=Model.new()
	w.spatial_motion_enabled=true;w.size_variation_enabled=true;w.realtime_combat_enabled=true
	w.continuous_ground_enabled=true;w.continuous_space_enabled=true;w.environment_enabled=true
	w.caves_enabled=true;w.rodent_family_enabled=true;w.bird_family_enabled=true
	return w
func norm(v:Variant)->String:return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func run()->void:
	var days:=30;var budget:=40
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("days="):days=clampi(int(arg.substr(5)),1,90)
		if arg.begins_with("seconds="):budget=clampi(int(arg.substr(8)),1,36000)
	var w:=make();w.setup(20261203)
	var initial:int=w.animals.size()
	w.ecology_receipt.connect(func(e):
		if e.kind=="battle_action" and not e.data.get("rt",{}).get("branch_partial",false):
			events+=1
			if w.Realtime.Stamina.valid_cost(e.data,str(e.data.move)):
				paid+=1
				by_actor[e.uid]=int(by_actor.get(e.uid,0))+1)
	var start:=Time.get_ticks_msec();var bad:=0;var next_day:=1440;var severe:=0;var steps:=0
	while w.minute<days*1440 and Time.get_ticks_msec()-start<budget*1000:
		for sub in range(w.realtime_clock_steps()/48):w.advance_realtime(0.8)
		steps+=1
		if w.minute!=steps*5:bad+=1
		for a in w.animals.values():
			if not Wisdom.valid(a,int(w.totals.get("battle_serial",0))):bad+=1
			if a.alive and not a.is_egg and (a.hunger>=95 or a.thirst>=95):severe+=5
		if w.minute>=next_day:
			var styles:Dictionary={}
			for a in w.animals.values():
				var style:=Wisdom.dominant(a)
				if style!="":styles[style]=int(styles.get(style,0))+1
			print("NATURAL_WISDOM_DAY ",w.minute/1440," styles=",styles," paid=",paid," bad=",bad)
			next_day+=1440
	var snap:=w.snapshot();var copy:=make();var restored:=copy.restore(JSON.parse_string(JSON.stringify(snap)))
	var exact:=false
	if restored:
		w.advance_realtime(w.Motor.DT);copy.advance_realtime(w.Motor.DT);exact=norm(w.snapshot())==norm(copy.snapshot())
	var styles:Dictionary={};var memory:=0;var remembered:=0
	for a in w.animals.values():
		if a.has("combat_lessons"):memory+=1;remembered+=int(Wisdom.summary(a).n)
		var style:=Wisdom.dominant(a)
		if style!="":styles[style]=int(styles.get(style,0))+1
	var complete:bool=int(snap.minute)>=days*1440
	print("NATURAL_WISDOM_RESULT ",JSON.stringify({"target_days":days,"minute":snap.minute,"complete":complete,"initial":initial,"population":w.animals.size(),"events":events,"paid":paid,"actors_with_receipts":by_actor.size(),"actors_with_memory":memory,"remembered_casts":remembered,"styles":styles,"bad":bad,"severe_actor_minutes":severe,"restore":restored,"exact":exact,"wall_ms":Time.get_ticks_msec()-start}))
	quit(0 if complete and bad==0 and restored and exact and styles.size()>=2 and paid>0 else 1)
