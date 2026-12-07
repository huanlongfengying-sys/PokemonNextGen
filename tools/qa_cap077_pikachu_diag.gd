extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
func _initialize(): call_deferred("run")
func run():
	var w:=Model.new()
	w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true; w.environment_enabled=true; w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true; w.setup(20261203)
	var u:=""
	for row in [["WEEDLE",Vector2i(15,15)],["PIKACHU",Vector2i(19,20)],["SPEAROW",Vector2i(23,23)],["BEEDRILL",Vector2i(32,20)],["FEAROW",Vector2i(36,25)]]:
		var id:=w.spawn(row[0],row[1],"FEMALE",false,[],true)
		if row[0]=="PIKACHU": u=id
	var a:Dictionary=w.animals[u]
	print("START ",a)
	for i in range(288):
		for sub in range(w.realtime_clock_steps()/48): w.advance_realtime(0.8)
		if i%12==0 or a.hunger>=45 and i%6==0:
			var n:=w.nearest(a,"seed"); var m:=w.nearest(a,"water")
			print("P ",w.minute," cell=",a.cell," hunger=",a.hunger," thirst=",a.thirst," energy=",a.energy," hp=",a.hp," activity=",a.activity," seed=",n," water=",m," pos=",w.Motor.point(a)," motion=",a.has("rt_walk"),"/",a.has("rt_space")," defense=",a.defense if a.has("defense") else {})
		if w.minute>=600 and a.hunger>=60: break
	quit()
