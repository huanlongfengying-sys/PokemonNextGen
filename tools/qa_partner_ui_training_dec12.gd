extends "res://tools/qa_components24_dec10.gd"
const Partner=preload("res://runtime/ecology/ecology_partner.gd")
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false
	root.add_child(g);await process_frame
	var w=g.ecology;T.register(w,T.PLAYER,10)
	var bag=T.bag(w,T.PLAYER)
	for id in ["ECO_PLANK","ECO_CORD","ECO_RAW_METAL","ECO_REFINED_METAL","ECO_STONE","ECO_CLOTH","ECO_FIBER","ECO_QUARTZ","ECO_WOOD"]:bag.add(id,100)
	w.trainers[T.PLAYER].bag=bag.snapshot()
	check(craft(g,"TRAINING_TARGET"),"paid target craft")
	var p:=site(g)
	if p.x<0:check(false,"site");result();return
	var target:=install(g,"TRAINING_TARGET",p,p+Vector2i.DOWN)
	if target.is_empty():check(false,"target");result();return
	var uid:String=w.spawn("RATTATA",p+Vector2i(2,0),"MALE",false,[],true)
	if uid=="":check(false,"actor");result();return
	var b:Dictionary=w.animals[uid];T.bind(w,b,T.PLAYER,"POKEBALL",false)
	b.birth_aptitude.learning=50
	var P=w.Realtime.Program
	var skill:Dictionary=P.compile({"carrier":"part_contact","part":"mouth","mix":{"NORMAL":100}})
	check(P.configure(w,b,skill),"native recipe")
	var x:float=maxf(16.5,B.trunk(target).x+w.SpatialMotion.core_volume(b).x+0.5)
	var from:Vector3=w.Motor.point3(w,b);var to:=Vector3(p.x*32+x,p.y*32,0)
	check(w.SpatialMotion.permits(w,b,from,to),"clear training position")
	b.rt_position=w.Motor.pack(Vector2(to.x,to.y));b.cell=w.xy(Vector2i(roundi(to.x/32),roundi(to.y/32)))
	w.motion_grid.clear();w.motion_index_cache={}
	var ev:int=b.ev.ATTACK;var energy:float=b.energy
	check(op(g,target,"team_practice_skill") and b.get("skill_research",{}).get("hits",0)==1 and b.energy<energy,"paid physical target hit")
	check(Partner.count(b,T.PLAYER,"training")==1 and b.ev.ATTACK==ev+1,"actual hit awards native EV and bond")
	check(not op(g,target,"team_practice_skill") and b.ev.ATTACK==ev+1,"cooldown prevents reward replay")
	var restored=clone(w)
	check(restored!=null and restored.animals[uid].ev.ATTACK==ev+1 and Partner.count(restored.animals[uid],T.PLAYER,"training")==1,"full world restore retains EV and story")
	# Advance only the paid move's fixed-step cooldown in this fixture,
	# leaving the ecology minute unchanged: a second real contact may
	# improve skill research but must not grant another bond/EV milestone.
	w.Realtime.Stamina.advance_clock(b,600)
	check(op(g,target,"team_practice_skill") and b.get("skill_research",{}).get("hits",0)==2,"second paid hit within same training interval")
	check(Partner.count(b,T.PLAYER,"training")==1 and b.ev.ATTACK==ev+1,"repeat physical hits cannot grind partner specialty")
	g.player_party_refresh()
	var pick:Button=null
	for slot in g.player_party_row.get_children():
		if slot is VBoxContainer and slot.get_child(0).get_meta("party_uid","")==uid:pick=slot.get_child(0);break
	check(pick!=null and "右键查看成长与经历" in pick.tooltip_text,"native team tooltip")
	if pick!=null:
		var e:=InputEventMouseButton.new();e.button_index=MOUSE_BUTTON_RIGHT;e.pressed=true
		pick.gui_input.emit(e)
		check(g.ecology_view.selected==uid and g.ecology_view.formal_inspect_open,"right click opens existing inspector")
	if DisplayServer.get_name()!="headless":
		for i in range(3):await process_frame
		await RenderingServer.frame_post_draw
		var path:=ProjectSettings.globalize_path("res://qa_reports/partner_gpu_dec12_v3.png")
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var img:=root.get_texture().get_image()
		check(img.get_width()>0 and img.get_height()>0 and img.save_png(path)==OK,"real rendered partner screen capture")
		print("PARTNER_GPU_IMAGE ",path)
	result()
