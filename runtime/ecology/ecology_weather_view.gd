extends Node2D
## Native weather PNGs, copied without editing. GPU engine handles motion.
## The visual layer owns no simulation state, timers or random world draws.
const ROOT:="res://runtime/ecology/data/weather/"
var layers:Array[GPUParticles2D]=[]
var textures:Dictionary={}
var condition:=""
var extent:=Vector2.ZERO
var ambience:AudioStreamPlayer
var ambient_kind:=""
var impact_view:Node2D
var audio_cache:Dictionary={}
func sync_audio(weather:String)->void:
	var kind:="rain" if weather=="rain" else "storm" if weather=="storm" else "wind" if weather=="blizzard" else ""
	if kind==ambient_kind:return
	ambient_kind=kind
	if not is_instance_valid(ambience):
		ambience=AudioStreamPlayer.new();ambience.name="WeatherAmbience";ambience.volume_db=-24.0;add_child(ambience)
	ambience.stop()
	if kind=="":return
	if not audio_cache.has(kind):
		var path:=ROOT+kind+".ogg"
		var stream:AudioStreamOggVorbis=load(path) if ResourceLoader.exists(path,"AudioStreamOggVorbis") else AudioStreamOggVorbis.load_from_file(path)
		if stream==null:return
		stream=stream.duplicate();stream.loop=true
		audio_cache[kind]=stream
	ambience.stream=audio_cache[kind];ambience.play()
func source_texture(file:String)->Texture2D:
	if textures.has(file):return textures[file]
	var path:=ROOT+file
	var t:Texture2D=load(path) if ResourceLoader.exists(path,"Texture2D") else null
	if t==null:
		var im:=Image.load_from_file(path)
		if im==null or im.is_empty():return null
		t=ImageTexture.create_from_image(im)
	textures[file]=t
	return t
func configure(weather:String,wind:float,screen:Vector2)->void:
	sync_audio(weather)
	if weather==condition and screen==extent:return
	condition=weather;extent=screen
	for emitter in layers:emitter.queue_free()
	layers.clear()
	# World-space impacts own the rain when embedded in the formal scene.
	if weather in ["rain","storm"] and is_instance_valid(impact_view):return
	var names:Array=[]
	match weather:
		"rain":names=["rain_1.png","rain_2.png","rain_3.png"]
		"storm":names=["storm_1.png","storm_2.png","storm_3.png"]
		"snow","blizzard":names=["blizzard_1.png","blizzard_2.png","blizzard_3.png","blizzard_4.png"]
		_:return
	for name in names:
		var tex:=source_texture(name)
		if tex==null:continue
		var snow:bool=weather in ["snow","blizzard"]
		var emitter:=GPUParticles2D.new();emitter.texture=tex
		emitter.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
		emitter.position=Vector2(screen.x/2.0,-80.0)
		emitter.amount=36 if weather=="rain" else 52 if weather=="storm" else 46 if weather=="blizzard" else 28
		emitter.lifetime=5.0 if snow else 2.0
		emitter.preprocess=emitter.lifetime
		emitter.visibility_rect=Rect2(Vector2(-screen.x,-200.0),Vector2(screen.x*2.0,screen.y+400.0))
		var mat:=ParticleProcessMaterial.new()
		mat.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_BOX
		mat.emission_box_extents=Vector3(screen.x/2.0+120.0,60.0,0.0)
		mat.direction=Vector3(clampf(wind,-0.4,0.4)-(0.45 if weather=="storm" else 0.0),1.0,0.0)
		mat.spread=15.0 if snow else 3.0
		mat.gravity=Vector3.ZERO
		mat.initial_velocity_min=140.0 if snow else 530.0
		mat.initial_velocity_max=210.0 if snow else 690.0
		mat.scale_min=0.55 if snow else 0.55 if weather=="storm" else 0.7
		mat.scale_max=1.0 if snow else 0.8 if weather=="storm" else 1.0
		mat.color=Color(1.0,1.0,1.0,0.8)
		emitter.process_material=mat
		add_child(emitter);layers.append(emitter);emitter.emitting=true
func visible_particles()->bool:
	if condition in ["rain","storm"] and is_instance_valid(impact_view):return impact_view.active_weather()
	return not layers.is_empty() and layers.all(func(p):return is_instance_valid(p) and p.emitting and p.texture!=null)
