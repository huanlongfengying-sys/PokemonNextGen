extends "res://runtime/ecology/ecology_animator.gd"
## One shared animator with a final, anchor-preserving readability pass.
## No simulation, reward, resource, occupancy or battle writes.
func make(a:Dictionary)->Node2D:
	var n:=super.make(a)
	var contact_outline:=line(n,"ContactOutline",Color("354b4a"),3.8)
	contact_outline.z_index=2
	n.get_node("MouthContact").z_index=3
	var ripple_inner:=line(n,"ContactRippleInner",Color("d8f5ed"),1.6)
	ripple_inner.z_index=1
	var voice_echo:=line(n,"VoiceEcho",Color("f8eed4"),1.5)
	voice_echo.z_index=2
	var care_contact:=line(n,"CareContact",Color("f1d6a0"),1.6)
	care_contact.z_index=3
	var leaf_shadow:=Sprite2D.new()
	leaf_shadow.name="LeafContactShadow"; leaf_shadow.texture=particle_texture("leaf")
	leaf_shadow.modulate=Color(0.12,0.21,0.12,0.76); leaf_shadow.hide(); n.add_child(leaf_shadow)
	n.get_node("FoodLeaf").z_index=3; n.get_node("CarriedLeaf").z_index=3
	leaf_shadow.z_index=2
	return n

func clear_readability(node:Node2D)->void:
	for name in ["ContactOutline","ContactRippleInner","VoiceEcho","CareContact","LeafContactShadow"]:
		node.get_node(name).hide()

func reset(node:Node2D,a:Dictionary)->void:
	super.reset(node,a)
	clear_readability(node)

func change(node:Node2D,a:Dictionary,transition:bool=false,near:bool=true)->void:
	var old:String=node.get_meta("activity","")
	super.change(node,a,transition,near)
	if old!=node.get_meta("activity",""): clear_readability(node)

func burst(node:Node2D,a:Dictionary,action:String,cycle:int)->void:
	# The original entry transition also called burst during preparation.
	# Leave the cycle unconsumed so actual execution owns the sound/FX.
	var age:float=float(node.get_meta("action_age",0.0))
	var phase:Dictionary=Actions.pose(action,age,a)
	# The actor may approach a resource for several frames before the world
	# debits it. Keep the cycle available until that receipt arrives; a pose
	# by itself cannot trigger food/water sound or particles.
	if action in ["eat_meat","eat_leaf","eat_seed","rodent_nibble","feed_chick","nectar","drink","eat_waste","absorb_charge","absorb_gas","absorb_life_energy","absorb_root_light","absorb_fruit"]:
		if phase.phase!="execute" or not node.has_meta("food_receipt") or not receipt_matches_action(action,node.get_meta("food_receipt")) or float(node.get_meta("food_age",0.0))>=0.85: return
	# Social play may show an anticipatory visual cue during preparation.
	# Contact sounds and feeding effects must wait for execution.
	if phase.phase!="execute" and action in ["drink","nectar","eat_leaf","eat_waste","call","answer","groom","bathe","splash","play_water"]: return
	super.burst(node,a,action,cycle)
	if action in ["crawl","race_run","chase","seek_play","game_ready"]:
		var fx:CPUParticles2D=node.get_node("ActionParticles")
		var size:float=maxf(fx.texture.get_width(),fx.texture.get_height()) if fx.texture!=null else 1.0
		fx.scale_amount_min=2.0/size; fx.scale_amount_max=4.0/size
		fx.initial_velocity_min=4.0; fx.initial_velocity_max=10.0

func hinge(s:Sprite2D,a:Dictionary,rotation:float,squash:Vector2,max_shift:float=4.0)->void:
	# Bend around the measured foot/contact anchor. Never move the
	# world-space body node, change its measured volume or expand wings.
	var foot:=body.anchor(s,a,"foot")
	var previous:=s.position
	s.rotation+=rotation
	s.scale*=squash
	s.position+=(foot-body.anchor(s,a,"foot"))
	s.position=previous+(s.position-previous).limit_length(max_shift)

static func receipt_matches_action(action:String,receipt:Dictionary)->bool:
	# Event names are ledger facts; the animator uses the visible action names.
	# Keep this mapping identical to the shared animator's paid-food check.
	return str(receipt.get("kind",""))==("meat_eaten" if action=="eat_meat" else "eat_seed" if action=="rodent_nibble" else "waste_eaten" if action=="eat_waste" else action)

func update(node:Node2D,a:Dictionary,delta:float,speed:float=1.0,near:bool=true)->void:
	super.update(node,a,delta,speed,near)
	clear_readability(node)
	if not near or not a.alive or a.is_egg or int(a.hp)<=0: return
	var action:String=node.get_meta("activity","")
	var s:Sprite2D=node.get_node("Sprite")
	var age:float=float(node.get_meta("action_age",0.0))
	var pose:=Actions.pose(action,age,a)
	var t:float=pose.t
	var has_food:bool=node.has_meta("food_receipt") and receipt_matches_action(action,node.get_meta("food_receipt")) and float(node.get_meta("food_age",0.0))<0.85
	if action=="drink" and (not has_food or float(node.get_meta("food_age",0.0))>=0.85):
		node.get_node("Ripple").hide()
	var grounded:bool=not Profiles.airborne(a)
	var changed:=false
	if has_food and action=="drink" and Profiles.aquatic_resident(a):
		# Water is already around the resident: no shore-reaching tether.
		var contact:Line2D=node.get_node("MouthContact"); contact.hide()
		var ripple:Line2D=node.get_node("Ripple")
		var intake:=body.anchor(s,a,"mouth")
		var sip:=sin(clampf((t-0.12)/0.76,0.0,1.0)*PI)
		ripple.visible=pose.phase=="execute"
		ripple.points=ring(intake,3.0+4.0*sip,1.5+2.0*sip); ripple.modulate.a=0.8*sip
	elif has_food and grounded and action in ["drink","nectar","eat_waste"] and node.has_meta("food_anchor"):
		var target:Vector2=node.to_local(node.get_meta("food_anchor"))
		var mouth:=body.anchor(s,a,"mouth")
		var direction:Vector2=(target-mouth).normalized()
		var hold:=sin(clampf((t-0.12)/0.76,0.0,1.0)*PI)
		var sip:=absf(sin(t*TAU*2.0))*hold
		# Shared head-pitch shader already bends the head. Add only a small
		# contact-oriented pivot, never a second full-body squash or slide.
		hinge(s,a,-direction.x*0.065*hold,Vector2.ONE,1.2)
		changed=true
		var contact:Line2D=node.get_node("MouthContact")
		if contact.visible:
			mouth=body.anchor(s,a,"mouth")
			# Waste receipt names its soil cell, not a solved mouth-contact point.
			var exact:bool=node.get_meta("food_receipt").data.has("stand") and action!="eat_waste"
			var reach:float=3.0*Profiles.Size.scale(a)+1.0 if exact else 38.0
			if exact and mouth.distance_to(target)>reach:
				contact.hide(); node.get_node("Ripple").hide(); return
			var end:=mouth+(target-mouth).limit_length(reach)
			var mid:=mouth.lerp(end,0.55)+Vector2(0,2.0+1.2*sip)
			var points:=PackedVector2Array([mouth,mid,end])
			contact.points=points; contact.width=0.8 if exact else 1.9
			contact.default_color=Color("f2d89a") if action=="nectar" else Color("a584a1") if action=="eat_waste" else Color("d5f7f0")
			var outline:Line2D=node.get_node("ContactOutline")
			outline.points=points; outline.visible=not exact
			if action=="drink" and end.distance_to(target)<1.0:
				var ripple:Line2D=node.get_node("Ripple")
				ripple.points=ring(target,5.0+8.0*sip,2.0+3.0*sip)
				ripple.modulate.a=0.75*hold
				var inner:Line2D=node.get_node("ContactRippleInner")
				inner.points=ring(target,2.5+4.0*sip,1.0+1.5*sip); inner.modulate.a=hold; inner.show()
	elif has_food and action in ["eat_leaf","eat_seed","rodent_nibble","eat_meat","feed_chick"] and grounded:
		# The primitive owns chewing. Keep the paid portion against the
		# measured mouth as its actual size shrinks in the shared animator.
		var food:Sprite2D=node.get_node("FoodLeaf")
		if food.visible:
			var facing:=Vector2.LEFT if s.frame_coords.y==1 else Vector2.RIGHT if s.frame_coords.y==2 else Vector2.UP if s.frame_coords.y==3 else Vector2.DOWN
			food.position=body.anchor(s,a,"mouth")+facing*(3.0+2.0*food.scale.x)+Vector2(0,1.5)
			food.rotation=s.rotation
		changed=true
	# The bird ledger has already removed the carried whole prey at delivery.
	# Keep its existing local atlas visible for this one paid handoff only.
	if has_food and action=="feed_chick" and node.has_meta("feed_prey_asset") and node.has_meta("care_anchor") and pose.phase=="execute":
		var prey:Sprite2D=node.get_node("FoodLeaf")
		var prey_image:Texture2D=prey_texture(str(node.get_meta("feed_prey_asset")))
		if prey_image!=null:
			var mouth:Vector2=body.anchor(s,a,"mouth")
			var target:Vector2=node.to_local(node.get_meta("care_anchor"))
			var reach:float=maxf(float(node.get_meta("care_range",18.0)),body.dimensions(s).x*1.6)
			if mouth.distance_to(target)<=reach:
				var portion:float=clampf(1.0-float(node.get_meta("food_age",0.0))/0.85,0.18,1.0)
				prey.texture=prey_image
				prey.scale=Vector2.ONE*(clampf(body.dimensions(s).x*0.38,7.0,15.0)*portion/maxf(prey_image.get_width(),prey_image.get_height()))
				prey.position=mouth.lerp(target,clampf((t-0.18)/0.54,0.0,0.82))
				prey.rotation=0.0
				prey.show()
				changed=true
	if has_food and action=="feed_chick" and node.has_meta("care_anchor") and pose.phase=="execute":
		var mouth:=body.anchor(s,a,"mouth")
		var target:Vector2=node.to_local(node.get_meta("care_anchor"))
		if mouth.distance_to(target)<=maxf(float(node.get_meta("care_range",18.0)),body.dimensions(s).x*1.6):
			var care:Line2D=node.get_node("CareContact")
			care.points=PackedVector2Array([mouth,mouth.lerp(target,0.5)+Vector2(0,-2.0),target])
			care.modulate.a=sin(clampf((t-0.18)/0.54,0.0,1.0)*PI)
			care.show()
	elif action=="groom" and grounded:
		# Preserve the shared curl and scrub; only refresh effect anchors.
		changed=true
	if changed:
		var foot:=body.anchor(s,a,"foot")
		var shadow:Polygon2D=node.get_node("GroundShadow")
		if a.attached!="": shadow.position=foot+Vector2(0,1)
		var fx:CPUParticles2D=node.get_node("ActionParticles")
		fx.position=body.anchor(s,a,"rear") if action=="groom" else effect_anchor(s,a,Actions.clip_for(action),action)
		var wound:Line2D=node.get_node("WoundMark")
		if wound.visible:
			var anchor:=body.anchor(s,a,"hit")
			var span:=clampf(body.dimensions(s).x*0.14,2.5,7.0)
			wound.points=PackedVector2Array([anchor+Vector2(-span,-span),anchor+Vector2(span*0.4,span),anchor+Vector2(span,span*0.2)])
	var item:Sprite2D=node.get_node("FoodLeaf") if node.get_node("FoodLeaf").visible else node.get_node("CarriedLeaf")
	if item.visible:
		var edge:Sprite2D=node.get_node("LeafContactShadow")
		edge.position=item.position+Vector2(1,1); edge.rotation=item.rotation; edge.scale=item.scale; edge.show()
	var voice:Line2D=node.get_node("VoiceWave")
	if voice.visible:
		voice.width=1.9
		if action=="answer":
			var echo:Line2D=node.get_node("VoiceEcho")
			var origin:=body.anchor(s,a,"mouth")
			var points:=PackedVector2Array()
			for pt in voice.points: points.append(origin+(pt-origin)*0.60)
			echo.points=points; echo.modulate.a=voice.modulate.a*0.8; echo.show()
