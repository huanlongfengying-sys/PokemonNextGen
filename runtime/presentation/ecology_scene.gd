extends "res://runtime/ecology/caterpie_lab.gd"
## The main world and the gallery instantiate this same scene.
const ReadableAnimator=preload("res://runtime/presentation/ecology_readable_animator.gd")
func _ready()->void:
	animator=ReadableAnimator.new()
	super._ready()

func shore_anchor(a:Dictionary)->Vector2:
	# feet() is the bottom edge, not the tile centre. The water contact
	# belongs on the actual shared edge of the two terrain tiles.
	var cell:Vector2i=world.pos(a.cell)
	var facing:Vector2i={2:Vector2i.DOWN,4:Vector2i.LEFT,6:Vector2i.RIGHT,8:Vector2i.UP}.get(int(a.direction),Vector2i.DOWN)
	var directions:Array=[facing]
	for d in world.DIRS:
		if d not in directions: directions.append(d)
	for d in directions:
		if world.water_cells.has(world.key(cell+d)):
			return feet(cell)-Vector2(0,16)+Vector2(d)*18.0
	return Vector2.INF

func sync_actors(animate:bool=true,fresh_only:bool=false,candidates:Variant=null)->void:
	super.sync_actors(animate,fresh_only,candidates)
	for uid in actors:
		var a:Dictionary=world.animals[uid]
		var node:Node2D=actors[uid]
		if node.has_meta("care_anchor"): node.remove_meta("care_anchor")
		if node.has_meta("care_range"): node.remove_meta("care_range")
		if node.has_meta("feed_prey_asset"): node.remove_meta("feed_prey_asset")
		if node.has_meta("food_receipt") and node.get_meta("food_receipt").kind=="feed_chick":
			var receipt:Dictionary=node.get_meta("food_receipt")
			var child_id:String=str(receipt.data.get("child",""))
			var prey_id:String=str(receipt.data.get("prey",""))
			if receipt.data.get("kind","")=="prey" and not receipt.data.get("meat",false) and world.animals.has(prey_id):
				node.set_meta("feed_prey_asset",world.Profiles.asset(world.animals[prey_id]))
			if actors.has(child_id):
				var child:Node2D=actors[child_id]
				var young:Dictionary=world.animals[child_id]
				var cave:String=str(receipt.data.get("cave",""))
				var valid_contact:=true
				if cave!="":
					var adult_place:Dictionary=a.get("underground",{})
					var young_place:Dictionary=young.get("underground",{})
					valid_contact=adult_place.get("cave","")==cave and young_place.get("cave","")==cave and not adult_place.has("motion") and not young_place.has("motion")
					if valid_contact:
						var from:Vector2i=world.Caves.pos(adult_place.cell)
						var to:Vector2i=world.Caves.pos(young_place.cell)
						valid_contact=from.distance_to(to)==1.0
					if valid_contact: node.set_meta("care_range",42.0)
				if valid_contact:
					var child_sprite:Sprite2D=child.get_node("Sprite")
					node.set_meta("care_anchor",child.to_global(animator.body.anchor(child_sprite,young,"mouth")))
		if a.target!="water:pond": continue
		var edge:=shore_anchor(a)
		if edge==Vector2.INF: continue
		node.set_meta("water_anchor",edge)
		if node.has_meta("food_receipt") and node.get_meta("food_receipt").kind=="drink" and not node.get_meta("food_receipt").data.has("contact"):
			node.set_meta("food_anchor",edge)

func start_leaf_transfer(receipt:Dictionary)->void:
	super.start_leaf_transfer(receipt)
	var id:String=receipt.data.resource
	if not leaf_transfers.has(id): return
	var item:Sprite2D=leaf_transfers[id].sprite
	var shadow:Sprite2D=item.get_node_or_null("ContactShadow")
	if shadow==null:
		shadow=Sprite2D.new(); shadow.name="ContactShadow"; shadow.z_index=-1
		shadow.modulate=Color(0.12,0.21,0.12,0.72)
		item.add_child(shadow)
	shadow.texture=item.texture
	shadow.position=Vector2(1.2,1.2)/item.scale
