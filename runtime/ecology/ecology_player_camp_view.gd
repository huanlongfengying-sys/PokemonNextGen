extends Node2D
## Existing licensed sprites and one native Godot light, no canvas redraw or
## generated decorative art. Node is parented to the actual moving player.
const UI=preload("res://runtime/ecology/ecology_player_ui.gd")
const E=preload("res://runtime/ecology/ecology_player_equipment.gd")
const ROOT="res://runtime/ecology/data/camp_assets/"
var light:PointLight2D
var torch:Sprite2D
var bed:Sprite2D
var frames:Array[Texture2D]=[]
var burning:=false
var sleeping:=false
var elapsed:=0.0
var frame:=0
var light_item:=""
const VisualScope=preload("res://runtime/ecology/ecology_visual_scope.gd")
var embers:CPUParticles2D
var flicker_time:=0.0
func _ready()->void:
	name="PlayerCamp"
	light=PointLight2D.new();light.name="TorchLight";light.color=Color("ffcc82");light.energy=1.25;light.blend_mode=Light2D.BLEND_MODE_ADD
	var radial:=GradientTexture2D.new();radial.width=256;radial.height=256;radial.fill=GradientTexture2D.FILL_RADIAL;radial.fill_from=Vector2(0.5,0.5);radial.fill_to=Vector2(1.0,0.5)
	var gradient:=Gradient.new();gradient.offsets=PackedFloat32Array([0.0,0.34,1.0]);gradient.colors=PackedColorArray([Color(1,1,1,1),Color(1,1,1,0.68),Color(1,1,1,0)]);radial.gradient=gradient
	light.texture=radial;light.texture_scale=1.4;light.position=Vector2(8,-15);light.enabled=false;add_child(light)
	torch=Sprite2D.new();torch.name="HeldTorch";torch.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;torch.position=Vector2(10,-13);torch.z_index=1;torch.hide();add_child(torch)
	bed=Sprite2D.new();bed.name="DeployedSleepingBag";bed.texture=UI.item_icon("ECO_SLEEPING_BAG");bed.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST;bed.position=Vector2(0,-8);bed.scale=Vector2.ONE*1.3;bed.hide();add_child(bed)
	for i in range(1,5):
		var im:=Image.load_from_file(ProjectSettings.globalize_path(ROOT+"Torch_%d.png"%i))
		if im!=null and not im.is_empty():frames.append(ImageTexture.create_from_image(im))
	if not frames.is_empty():torch.texture=frames[0]
	embers=CPUParticles2D.new();embers.name="TorchEmbers";embers.texture=preload("res://runtime/ecology/ecology_animator.gd").new().particle_texture("spark");embers.amount=18;embers.lifetime=0.85;embers.position=Vector2(10,-23);embers.gravity=Vector2(0,-36);embers.direction=Vector2(0,-1);embers.spread=32;embers.initial_velocity_min=8;embers.initial_velocity_max=23;embers.scale_amount_min=0.045;embers.scale_amount_max=0.11;embers.color=Color(1.0,0.58,0.16,0.85);embers.z_index=3;embers.emitting=false;add_child(embers)
func sync(g,delta:float)->void:
	if g.ecology==null:return
	var lit:=E.torch_lit(g.ecology,g.player_equipment,g.player_survival,g.is_cave_map(g.map_id))
	var lamp:=E.equipped(g.ecology,g.player_equipment,"offhand")
	var id:String=lamp.get("id","") if lit else ""
	if light_item!=id:
		light_item=id
		light.texture_scale=float(lamp.get("light_scale",1.4))
		torch.texture=UI.item_icon(id) if id!="" else null
		if id=="ECO_TORCH" and not frames.is_empty():torch.texture=frames[0]
		torch.scale=Vector2.ONE
		if id!="ECO_TORCH" and torch.texture!=null:
			var extent:=torch.texture.get_size()
			torch.scale=Vector2.ONE*minf(1.0,18.0/maxf(extent.x,extent.y))
	if lit!=burning:
		burning=lit;light.enabled=lit;torch.visible=lit
	light.enabled=lit and VisualScope.intersects(self,light.global_position,Vector2.ONE*light.texture_scale*128.0)
	var onscreen:=VisualScope.intersects(self,torch.global_position,Vector2.ONE*20.0)
	embers.emitting=lit and id=="ECO_TORCH" and onscreen
	embers.process_mode=Node.PROCESS_MODE_INHERIT if embers.emitting else Node.PROCESS_MODE_DISABLED
	if lit and light.enabled:
		flicker_time+=delta
		light.energy=1.35+(0.08*sin(flicker_time*17.0)+0.045*sin(flicker_time*31.0) if id=="ECO_TORCH" else 0.0)
	var laid:bool=g.player_survival.activity=="sleep" and g.player_survival.hp>0 and not E.equipped(g.ecology,g.player_equipment,"camp").is_empty()
	if laid!=sleeping:
		sleeping=laid;bed.visible=laid;g.sprite.visible=not laid
	if burning and onscreen and light_item=="ECO_TORCH" and not frames.is_empty():
		elapsed+=delta
		if elapsed>=0.12:
			elapsed=0;frame=(frame+1)%frames.size();torch.texture=frames[frame]
