extends RefCounted
## Real player-launched carrier. The scene owns only the transient flight;
## the bag and capture settlement remain the world's native authority.
const Trainer=preload("res://runtime/ecology/ecology_trainer.gd")
const FX=preload("res://runtime/ecology/ecology_player_ui.gd")
const SPEED:=180.0
const ROOT:="res://runtime/ecology/data/trainer_balls/"
var world:RefCounted
var token:Dictionary={}
var sprite:Sprite2D
var point:=Vector2.ZERO
var travelled:=0.0
var length:=0.0
var age:=0.0
var result:Dictionary={}
var phase:="windup"
var finished:=false
var closed:Texture2D
var opened:Texture2D
var frames:=1
var ground:Vector2
var impact_point:Vector3
var visible_gate:Callable
var view:Node2D
var echo:Sprite2D
var ray:Sprite2D
var echo_body:Dictionary={}
var echo_point:=Vector3.ZERO
var echo_offset:=Vector2.ZERO
static func load_ball(id:String,open:bool)->Texture2D:
	var name:="ball_"+id+("_open" if open else "")+".png"
	if not FileAccess.file_exists(ROOT+name): name="ball_POKEBALL"+("_open" if open else "")+".png"
	var im:=Image.new()
	if im.load(ProjectSettings.globalize_path(ROOT+name))!=OK: return null
	return ImageTexture.create_from_image(im)
func start(w,paid:Dictionary,parent:Node2D,gate:Callable=Callable(),scene:Node2D=null)->bool:
	if not paid.get("ok",false) or paid.get("settled",true) or not is_instance_valid(parent): return false
	world=w;token=paid;point=token.origin;length=point.distance_to(token.aim);visible_gate=gate;view=scene
	closed=load_ball(token.ball,false);opened=load_ball(token.ball,true)
	if closed==null: return false
	sprite=Sprite2D.new();sprite.name="TrainerBallFlight";sprite.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.texture=closed
	# Essentials original sheet: eight spin frames, each 32x64 (or scaled).
	# The matching open sprite supplies the precise frame width.
	var frame_width:int=opened.get_width() if opened!=null else maxi(1,closed.get_height()/2)
	frames=maxi(1,int(closed.get_width()/frame_width));sprite.hframes=frames
	sprite.scale=Vector2.ONE*0.62;sprite.z_index=15;parent.add_child(sprite)
	project()
	return true
func project()->void:
	if not is_instance_valid(sprite):return
	var h=world.Entities.Heightfield
	var pos:=Trainer.ball_point(token,point) if phase in ["flight","windup"] else impact_point
	var relative:Vector3=h.relative(world,pos)
	sprite.set_meta("depth_point",Vector3(relative.x,relative.y,0) if phase in ["shake","done","breakout"] else relative)
	sprite.position=h.project(world,relative)
	if phase=="windup":
		var heading:Vector2=h.plane_project(world,(token.aim-token.origin).normalized())
		var f:=clampf(age/0.18,0.0,1.0)
		sprite.position+=Vector2(heading.x*7.0,heading.y*4.0-4.0)*(1.0-f)
		sprite.scale=Vector2.ONE*lerpf(0.45,0.62,f)
	ground=h.project(world,Vector3(point.x,point.y,0),Vector2(16,26))
	sprite.visible=not visible_gate.is_valid() or bool(visible_gate.call(sprite.position,32.0))
	if phase in ["flight","windup"]: sprite.frame=posmod(int(travelled/6.0),frames)
func impact(hit:bool)->void:
	if not result.is_empty():return
	if hit and is_instance_valid(view) and view.actor_node_visible(token.uid):
		var node:Node2D=view.actors.get(token.uid)
		if is_instance_valid(node):
			echo_body=FX.body_snapshot(sprite.get_parent(),node.get_node("Sprite"))
			if not echo_body.is_empty():
				echo_point=world.Motor.point3(world,world.animals[token.uid]);echo_offset=Vector2(echo_body.position)-world.Entities.Heightfield.project(world,echo_point)
	result=Trainer.settle_throw(world,token,hit)
	phase="open" if not result.get("missed",true) else "miss";age=0.0
	if is_instance_valid(sprite):
		project();sprite.rotation=0.0
		if phase=="open" and opened!=null:
			if sprite.visible:FX.burst(sprite.get_parent(),sprite.position,Color("ff9ab0"))
			sprite.hframes=1;sprite.frame=0;sprite.texture=opened
			sprite.scale=Vector2.ONE*0.62
			if sprite.visible and not echo_body.is_empty():
				echo=FX.ghost(sprite.get_parent(),echo_body,Color("ffb4ba"))
				ray=FX.visual(sprite.get_parent(),"ray",(echo_body.position+sprite.position)*0.5,0.16,Color("ff777f"))
				ray.rotation=(echo_body.position-sprite.position).angle()-PI/2.0
				ray.scale.y=maxf(0.04,echo_body.position.distance_to(sprite.position)/128.0)
				if is_instance_valid(view):
					view.capture_hidden_uid=token.uid;view.capture_hidden_at=view.actor_foot(world.animals[token.uid]) if not result.get("caught",false) else echo_body.position
func clear_echo()->void:
	if is_instance_valid(echo):echo.queue_free();echo=null
	if is_instance_valid(ray):ray.queue_free();ray=null
func reveal()->void:
	if not is_instance_valid(view):return
	if view.capture_hidden_uid==token.uid:view.capture_hidden_uid=""
	var node:Node2D=view.actors.get(token.uid)
	if is_instance_valid(node):
		node.visible=true
		if view.actor_node_visible(token.uid):
			node.set_meta("custody_reveal",Time.get_ticks_msec())
			FX.burst(sprite.get_parent(),view.actor_foot(world.animals[token.uid]),Color("cceaff"))
func cancel()->void:
	if result.is_empty() and not token.is_empty(): result=Trainer.settle_throw(world,token,false)
	finish()
func finish()->void:
	finished=true
	clear_echo()
	if is_instance_valid(view) and view.capture_hidden_uid==token.uid:view.capture_hidden_uid=""
	if is_instance_valid(sprite):sprite.queue_free()
func tick(delta:float)->void:
	if finished:return
	# Never settle the capture inside the native biology transaction.
	if phase in ["windup","flight"] and world.biology_pending():return
	age+=maxf(0.0,delta)
	if phase=="windup":
		project()
		if age<0.18:return
		Trainer.refresh_throw_aim(world,token)
		length=point.distance_to(token.aim)
		phase="flight";age=0.0
		return
	if phase=="flight":
		var next:=point.move_toward(token.aim,SPEED*delta)
		var contact:=Trainer.ball_contact(world,token,point,next)
		if not contact.is_empty():
			point=contact.point;travelled=token.origin.distance_to(point);impact_point=contact.world_point;project()
			impact(contact.uid==token.uid);return
		point=next;travelled=token.origin.distance_to(point);project()
		if point.distance_to(token.aim)<0.01:
			impact_point=Trainer.ball_point(token,point);impact(false)
	elif phase=="open":
		project()
		if not echo_body.is_empty():echo_body.position=world.Entities.Heightfield.project(world,echo_point)+echo_offset
		if is_instance_valid(sprite) and visible_gate.is_valid():sprite.visible=bool(visible_gate.call(sprite.position,32.0))
		if is_instance_valid(sprite):sprite.modulate=Color(1.0,1.0,1.0,lerpf(0.75,1.0,clampf(age/0.18,0.0,1.0)))
		var f:=clampf(age/0.32,0.0,1.0)
		if is_instance_valid(echo):
			echo.position=Vector2(echo_body.position).lerp(sprite.position,f)
			echo.set_meta("depth_point",echo_point.lerp(world.Entities.Heightfield.relative(world,impact_point),f))
			echo.scale=Vector2(echo_body.scale)*lerpf(1.0,0.05,f)
			echo.modulate.a=1.0-f
			echo.visible=sprite.visible
		if is_instance_valid(ray):
			ray.position=(echo_body.position+sprite.position)*0.5;ray.rotation=(echo_body.position-sprite.position).angle()-PI/2.0
			ray.set_meta("depth_point",echo_point.lerp(world.Entities.Heightfield.relative(world,impact_point),0.5))
			ray.scale.y=maxf(0.04,echo_body.position.distance_to(sprite.position)/128.0);ray.modulate.a=1.0-f;ray.visible=sprite.visible
		if age>=0.32:
			clear_echo()
			phase="shake";age=0.0
			if is_instance_valid(sprite):sprite.texture=closed;sprite.hframes=frames;sprite.frame=0;sprite.position=ground
	elif phase=="shake":
		project()
		if is_instance_valid(sprite):sprite.position=ground
		if is_instance_valid(sprite) and visible_gate.is_valid():sprite.visible=bool(visible_gate.call(sprite.position,32.0))
		var shakes:=int(result.get("shakes",0));var duration:=maxf(0.20,float(shakes)*0.36)
		if is_instance_valid(sprite):sprite.rotation=sin(age*TAU/0.36)*0.22 if age<duration-0.10 else 0.0
		if age>=duration:
			if result.get("caught",false):
				if is_instance_valid(sprite) and sprite.visible:FX.burst(sprite.get_parent(),sprite.position,Color("ffe9a2"))
				phase="done";age=0.0
			else:
				if is_instance_valid(sprite) and opened!=null:sprite.hframes=1;sprite.texture=opened;sprite.rotation=0.0
				reveal();phase="breakout";age=0.0
	elif phase in ["miss","done","breakout"]:
		if is_instance_valid(sprite):
			sprite.modulate.a=1.0-clampf(age/0.45,0.0,1.0)
			if phase=="miss":sprite.position=sprite.position.move_toward(ground,delta*120.0)
		if age>=0.45:finish()
