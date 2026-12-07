extends SceneTree
const P=preload("res://runtime/ecology/ecology_profiles.gd")
const Animator=preload("res://runtime/presentation/ecology_readable_animator.gd")
const RETIRED=["ARTICUNO","ZAPDOS","MOLTRES","MEWTWO","MEW"]
func _initialize()->void: call_deferred("run")
func run()->void:
	var out:=OS.get_environment("KANTO_CAPTURE_DIR")
	if out=="" or DisplayServer.get_name()=="headless": quit(1); return
	var anim:=Animator.new()
	var scene:=Node2D.new(); root.add_child(scene)
	root.audio_listener_enable_2d=true
	var listener:=AudioListener2D.new(); scene.add_child(listener); listener.make_current()
	var keys:Array[String]=[]
	for id in P.FAMILY:
		if id not in RETIRED: keys.append("cry_"+id)
	for file in DirAccess.get_files_at("res://runtime/ecology/data"):
		if file.begins_with("se_") and not file.begins_with("se_cry_") and file.get_extension() in ["ogg","wav"]:
			var key:=file.get_basename().trim_prefix("se_")
			if key not in keys: keys.append(key)
	var rows:Array=[]; var failed:Array=[]
	# One actual speaker stream at a time, with the production audio router.
	var node:=Node2D.new(); scene.add_child(node)
	var player:=AudioStreamPlayer2D.new(); player.name="ActionSound"; node.add_child(player)
	var bus:=AudioServer.get_bus_count(); AudioServer.add_bus(); AudioServer.set_bus_name(bus,"EcologyCorpusCapture")
	var cap:=AudioEffectCapture.new(); cap.buffer_length=12.0; AudioServer.add_bus_effect(bus,cap)
	player.bus="EcologyCorpusCapture"; player.volume_db=-12.0
	await create_timer(0.2).timeout
	for key in keys:
		player.stop(); cap.clear_buffer(); anim.audio_last.clear()
		var started:=anim.play_sound(node,key,1.0)
		var duration:=player.stream.get_length() if started and player.stream!=null else 0.0
		if not started or duration<=0.0:
			failed.append(key); rows.append({"key":key,"started":false}); continue
		await create_timer(duration+0.12).timeout
		var samples:=cap.get_buffer(cap.get_frames_available())
		var peak:=0.0; var squares:=0.0; var clipped:=0
		var pcm:=PackedByteArray(); pcm.resize(samples.size()*4)
		for i in range(samples.size()):
			var s:=samples[i]; peak=maxf(peak,maxf(absf(s.x),absf(s.y))); squares+=s.length_squared()
			if absf(s.x)>=0.999 or absf(s.y)>=0.999: clipped+=1
			pcm.encode_s16(i*4,roundi(clampf(s.x,-1,1)*32767)); pcm.encode_s16(i*4+2,roundi(clampf(s.y,-1,1)*32767))
		var wav:=AudioStreamWAV.new(); wav.format=AudioStreamWAV.FORMAT_16_BITS; wav.stereo=true; wav.mix_rate=int(AudioServer.get_mix_rate()); wav.data=pcm
		var saved:=wav.save_to_wav(out+"/"+key+".wav")==OK
		var ok:=saved and peak>0.00001 and clipped==0 and samples.size()>0
		if not ok: failed.append(key)
		rows.append({"key":key,"started":started,"duration":duration,"frames":samples.size(),"peak":peak,"rms":sqrt(squares/maxf(1,samples.size()*2)),"clipped":clipped,"saved":saved,"pass":ok})
		if rows.size()%10==0: print("AUDIO_CORPUS_PROGRESS ",rows.size(),"/",keys.size()," failed=",failed)
	var f:=FileAccess.open(out+"/index.json",FileAccess.WRITE)
	f.store_string(JSON.stringify({"mix_rate":AudioServer.get_mix_rate(),"device":AudioServer.get_output_device(),"count":keys.size(),"failed":failed,"results":rows},"\t")); f.close()
	print("AUDIO_CORPUS_RESULT count=",keys.size()," failed=",failed)
	quit(0 if failed.is_empty() else 1)
