extends SceneTree
## Render the production shared animator on detached in-memory pose samples.
## No fake food receipts, no model mutations, no persisted test worlds.
const Actions=preload("res://runtime/ecology/ecology_actions.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
var reports:Array=[]
func _initialize()->void:call_deferred("run")
func species_for(action:String)->String:
	if action.begins_with("absorb_"):
		return {"absorb_charge":"MAGNEMITE","absorb_gas":"KOFFING","absorb_life_energy":"GASTLY","absorb_root_light":"EXEGGCUTE","absorb_fruit":"DITTO"}.get(action,"DITTO")
	if action=="eat_waste":return "GRIMER"
	if action in Actions.RODENT_ACTIONS:return "RATTATA"
	if action in Actions.BIRD_ACTIONS or action in ["eat_seed","feed_chick","eat_meat","bite"]:return "PIDGEY"
	if action.begins_with("pupa"):return "METAPOD"
	if action=="swim":return "GOLDEEN"
	if action in ["fly","takeoff","land","aerial_show","play_flight","courtship","nectar","emerge","gust","glide","dive","pull_up","race_fly","formation_fly"]:return "BUTTERFREE"
	return "CATERPIE"
func run()->void:
	if DisplayServer.get_name()=="headless":print("GPU_REQUIRED");quit(1);return
	var output:=OS.get_environment("KANTO_CAPTURE_DIR")
	if output=="":quit(1);return
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	var w=game.ecology
	if w==null or not w.initialized:quit(1);return
	game.set_process(false)
	game.hide();game.world_ui.hide();game.ecology_view.hud_canvas.hide()
	var animator=game.ecology_view.animator
	var camera:Camera2D=game.camera;camera.enabled=false
	var layer:=CanvasLayer.new();layer.layer=50;root.add_child(layer)
	var bg:=ColorRect.new();bg.color=Color("6d8961");bg.size=Vector2(960,640);layer.add_child(bg)
	var sample:=Node2D.new();layer.add_child(sample)
	var clips:Dictionary={}
	for action in Actions.action_ids():clips[action]=true
	var ids:Array=clips.keys();var sheet_count:=0
	var cases:Array=[]; var body_samples:Dictionary={}
	for action in ids: cases.append({"action":action,"species":species_for(action),"body_sample":false})
	# Reuse the same production animator and source sprites for every body.
	# These are detached poses, not claimed natural behavior or paid meals.
	for row in [["CATERPIE","worm",["crawl","rest","hurt"]],["METAPOD","fixed",["pupa","pupa_rest","hurt"]],["BUTTERFREE","winged",["fly","land","nectar"]],["PIDGEY","bird",["fly","preen","eat_seed"]],["PIKACHU","biped",["crawl","hop","groom"]],["RATTATA","quadruped",["crawl","burrow_dig","rodent_nibble"]],["EKANS","serpent",["crawl","rest","hurt"]],["GOLDEEN","aquatic",["swim","rest","eat_leaf"]],["MAGNEMITE","floating",["absorb_charge","rest","hurt"]]]:
		for action in row[2]:
			if clips.has(action): cases.append({"action":action,"species":row[0],"body_sample":true,"expected_body":row[1]})
	var changed:=0;var failures:Array=[]
	var audio_checks:=0;var audio_missing:Array=[]
	for case in cases:
		var action:String=case.action
		var species:String=case.species
		var a:Dictionary={}
		for candidate in w.animals.values():
			if candidate.species_id==species:a=candidate.duplicate(true);break
		if a.is_empty():
			a=w.animals.values()[0].duplicate(true);a.species_id=species
		a.activity=action;a.direction=6;a.alive=action not in ["dead","corpse"];a.is_egg=action=="egg";a.energy=20.0 if action=="tired" else 90.0;a.hp=0 if action=="knockdown" else maxi(1,int(a.hp))
		var n:Node2D=animator.make(a);sample.add_child(n)
		n.position=Vector2(120,135);n.set_meta("gait_preview",true);n.set_meta("corpse_settled",action=="corpse")
		var duration:float=Actions.clip_for(action)[0]
		animator.audio_last.clear()
		var phases:Dictionary={};var pixels:Dictionary={};var poses:Dictionary={}
		var sheet:=Image.create_empty(960,128,false,Image.FORMAT_RGBA8);sheet.fill(Color("6d8961"))
		var sound_keys:Dictionary={}
		for i in range(7):
			animator.update(n,a,duration/7.0,1.0,true)
			await process_frame;await RenderingServer.frame_post_draw
			var im:=root.get_texture().get_image()
			var crop:=im.get_region(Rect2i(56,40,128,128))
			sheet.blit_rect(crop,Rect2i(0,0,128,128),Vector2i(i*128,0))
			pixels[hash(crop.get_data())]=true
			var s:Sprite2D=n.get_node("Sprite")
			poses[str(s.frame_coords)+str(s.position)+str(s.scale)+str(s.rotation)+str(s.material.get_shader_parameter("head_pitch"))]=true
			phases[n.get_meta("phase","")]=true
			if n.has_meta("sound_action"):sound_keys[n.get_meta("sound_action")]=true
		var actual:String=n.get_meta("activity","")
		var ok:bool=actual==action or (action in ["hatch","emerge","dead"] and actual in [action,"rest","corpse"])
		if not ok:failures.append(action+":"+actual)
		if pixels.size()>1:changed+=1
		var actual_body:String=Profiles.get_profile(a).body
		if case.body_sample:
			if actual_body!=case.expected_body: failures.append("body "+species+":"+actual_body)
			body_samples[actual_body]=int(body_samples.get(actual_body,0))+1
		var path:String=output+"/%03d_%s_%s.png"%[sheet_count,species,action]
		if sheet.save_png(path)!=OK:failures.append("capture "+action)
		reports.append({"action":action,"species":species,"body":actual_body,"body_sample":case.body_sample,"actual":actual,"gpu_signatures":pixels.size(),"pose_signatures":poses.size(),"phases":phases.keys(),"sound_trigger":sound_keys.keys(),"file":path})
		sheet_count+=1;n.free()
		if sheet_count%16==0:print("GPU_MATRIX_PROGRESS ",sheet_count,"/",cases.size()," changing=",changed)
	# Decode local sound streams and all registered active cries. Quiet clips
	# remain quiet; this validates asset/route existence, not human listening.
	for k in ["air","impact","water","skill_ELECTRIC","foliage_contact","fruit_contact","bite_contact","dream_contact"]:
		var stream:=AudioStreamOggVorbis.load_from_file(ProjectSettings.globalize_path("res://runtime/ecology/data/se_"+k+".ogg"))
		audio_checks+=1
		if stream==null or stream.get_length()<=0:audio_missing.append(k)
	for species in Profiles.FAMILY:
		if species in ["ARTICUNO","ZAPDOS","MOLTRES","MEWTWO","MEW"]:continue
		var path:String="res://runtime/ecology/data/"+Profiles.asset_group(species)+"se_cry_"+species+".ogg"
		var stream:=AudioStreamOggVorbis.load_from_file(ProjectSettings.globalize_path(path))
		audio_checks+=1
		if stream==null or stream.get_length()<=0:audio_missing.append(species)
	var out:=FileAccess.open(output+"/index.json",FileAccess.WRITE)
	if body_samples.size()!=9: failures.append("incomplete body samples")
	out.store_string(JSON.stringify({"clips":reports,"base_actions":ids.size(),"body_samples":body_samples,"changing":changed,"failures":failures,"audio_decoded":audio_checks-audio_missing.size(),"audio_missing":audio_missing},"\t"));out.close()
	print("GPU_MATRIX_RESULT clips=",sheet_count," base_actions=",ids.size()," body_samples=",body_samples," changing=",changed," failures=",failures," audio_decoded=",audio_checks-audio_missing.size(),"/",audio_checks," missing=",audio_missing)
	root.remove_child(game);game.free();layer.free();quit(0 if failures.is_empty() and audio_missing.is_empty() else 1)
