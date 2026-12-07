extends RefCounted
## Real player-launched carrier. The scene owns only the transient flight;
## the bag and capture settlement remain the world's native authority.
const Trainer=preload("res://runtime/ecology/ecology_trainer.gd")
const FX=preload("res://runtime/ecology/ecology_player_ui.gd")
const SPEED:=240.0
const ROOT:="res://runtime/ecology/data/trainer_balls/"
var world:RefCounted
var token:Dictionary={}
var sprite:Sprite2D
var point:=Vector2.ZERO
var travelled:=0.0
var length:=0.0
var age:=0.0
var result:Dictionary={}
var phase:="flight"
var finished:=false
var closed:Texture2D
var opened:Texture2D
var frames:=1
static func load_ball(id:String,open:bool)->Texture2D:
	var name:="ball_"+id+("_open" if open else "")+".png"
	if not FileAccess.file_exists(ROOT+name): name="ball_POKEBALL"+("_open" if open else "")+".png"
	var im:=Image.new()
	if im.load(ProjectSettings.globalize_path(ROOT+name))!=OK: return null
	return ImageTexture.create_from_image(im)
func start(w,paid:Dictionary,parent:Node2D)->bool:
	if not paid.get("ok",false) or paid.get("settled",true) or not is_instance_valid(parent): return false
	world=w;token=paid;point=token.origin;length=point.distance_to(token.aim)
	closed=load_ball(token.ball,false);opened=load_ball(token.ball,true)
	if closed==null: return false
	sprite=Sprite2D.new();sprite.name="TrainerBallFlight";sprite.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.texture=closed
	# Essentials original sheet: eight spin frames, each 32x64 (or scaled).
	# The matching open sprite supplies the precise frame width.
	var frame_width:int=opened.get_width() if opened!=null else maxi(1,closed.get_height()/2)
	frames=maxi(1,int(closed.get_width()/frame_width));sprite.hframes=frames
	sprite.scale=Vector2.ONE*0.6;sprite.z_index=15;parent.add_child(sprite)
	project()
	return true
func project()->void:
	if not is_instance_valid(sprite):return
	var progress:=clampf(travelled/maxf(1.0,length),0.0,1.0)
	var arc:=sin(progress*PI)*minf(28.0,length*0.18) if phase=="flight" else 0.0
	sprite.position=point+Vector2(16,20-arc)
	if phase=="flight": sprite.frame=posmod(int(travelled/6.0),frames)
func impact(hit:bool)->void:
	if not result.is_empty():return
	result=Trainer.settle_throw(world,token,hit)
	phase="open" if not result.get("missed",true) else "miss";age=0.0
	if is_instance_valid(sprite):
		sprite.position=point+Vector2(16,20);sprite.rotation=0.0
		if phase=="open" and opened!=null:
			FX.burst(sprite.get_parent(),sprite.position,Color("ff9ab0"))
			sprite.hframes=1;sprite.frame=0;sprite.texture=opened
			sprite.scale=Vector2.ONE*0.6
func cancel()->void:
	if result.is_empty() and not token.is_empty(): result=Trainer.settle_throw(world,token,false)
	finish()
func finish()->void:
	finished=true
	if is_instance_valid(sprite):sprite.queue_free()
func tick(delta:float)->void:
	if finished:return
	# Never settle the capture inside the native biology transaction.
	if phase=="flight" and world.biology_pending():return
	age+=maxf(0.0,delta)
	if phase=="flight":
		var next:=point.move_toward(token.aim,SPEED*delta)
		var contact:=Trainer.ball_contact(world,token,point,next)
		if not contact.is_empty():
			point=contact.point;travelled=token.origin.distance_to(point);project()
			impact(contact.uid==token.uid);return
		point=next;travelled=token.origin.distance_to(point);project()
		if point.distance_to(token.aim)<0.01:impact(false)
	elif phase=="open":
		if is_instance_valid(sprite):sprite.modulate=Color(1.0,1.0,1.0,lerpf(0.75,1.0,clampf(age/0.18,0.0,1.0)))
		if age>=0.18:
			phase="shake";age=0.0
			if is_instance_valid(sprite):sprite.texture=closed;sprite.hframes=frames;sprite.frame=0
	elif phase=="shake":
		var shakes:=int(result.get("shakes",0));var duration:=maxf(0.20,float(shakes)*0.36)
		if is_instance_valid(sprite):sprite.rotation=sin(age*TAU/0.36)*0.22 if age<duration-0.10 else 0.0
		if age>=duration:
			if is_instance_valid(sprite):FX.burst(sprite.get_parent(),sprite.position,Color("ffe9a2") if result.get("caught",false) else Color("cceaff"))
			phase="done";age=0.0
	elif phase in ["miss","done"]:
		if is_instance_valid(sprite):
			sprite.modulate.a=1.0-clampf(age/0.45,0.0,1.0)
			if phase=="miss":sprite.position=point+Vector2(16,20+age*10.0)
		if age>=0.45:finish()
