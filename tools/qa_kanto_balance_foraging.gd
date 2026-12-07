extends "res://tools/qa_ecology_meat041.gd"
const Formal=preload("res://runtime/formal_ecology.gd")
func large()->W:
 var w:=W.new()
 w.configure_kanto_test_profile()
 w.environment_enabled=true; w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true
 w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true
 w.continuous_ground_enabled=true; w.continuous_space_enabled=true
 w.setup(20261205); w.minute=600
 return w
func actor(w:W,species:String,at:Vector2i)->Dictionary:
 var id:=w.spawn(species,at,"FEMALE",false,[],true)
 if id=="": return {}
 var a:Dictionary=w.animals[id]; a.size_value=0.0; a.hunger=30.0; a.thirst=5.0; a.energy=90.0; a.activity="rest"
 return a
func clearing(w:W)->Vector2i:
 for y in range(32,42):
  for x in range(6,26):
   var p:=Vector2i(x,y); var ok:=true
   for dx in range(-2,7):
    for dy in range(-2,3):
     if not w.walkable(p+Vector2i(dx,dy)) or w.resource_at(p+Vector2i(dx,dy))!="": ok=false
   if ok: return p
 return Vector2i(-1,-1)
func meal(species:String,distant:bool)->void:
 var w:=large(); var at:=clearing(w)
 check(at.x>=0,species+" legal clearing")
 if at.x<0: return
 var src:=actor(w,"CATERPIE",at)
 var a:=actor(w,species,at+Vector2i(5 if distant else 1,0))
 check(not src.is_empty() and not a.is_empty(),species+" legal native actors")
 if src.is_empty() or a.is_empty(): return
 w.die(src,"age")
 var grams:int=src.meat.initial_g
 var start:Vector2= w.Motor.point(a)
 var before:float=a.hunger
 for i in range(12):
  w.tick_animal(a)
  if src.meat.eaten_g>0: break
  if a.has("rt_walk") or a.has("rt_space"):
   for j in range(3):
    w.advance_realtime(0.8)
    if src.meat.eaten_g>0: break
  w.minute+=5
 check(src.meat.eaten_g>0 and a.hunger<before,species+" hungry autonomous meal, not direct debit")
 check(src.meat.eaten_g<=grams and w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute),species+" finite meat balance")
 if distant: check(w.Motor.point(a).distance_to(start)>32.0,species+" walked to distant visible meat")
func run()->void:
 var g:=Formal.new()
 check(g.autosave_path=="user://nextgen_kanto_formal_v2.json" and g.ecology_time_multiplier==10.0,"fresh official save namespace")
 g.free()
 var w:=large()
 check(w.initialized and w.need_factor()==0.55 and w.movement_energy_factor()==0.5,"balance enabled in real expanded world")
 var at:=clearing(w)
 var a:=actor(w,"CATERPIE",at)
 if a.is_empty():
  check(false,"real metabolism fixture")
 else:
  a.hunger=5.0; a.thirst=5.0; a.energy=80.0
  var p:Dictionary=w.Profiles.get_profile(a)
  var before:float=a.hunger; var water:float=a.thirst; var energy:float=a.energy
  w.tick_animal(a)
  print("NEEDS_AFTER ",a.hunger-before," ",a.thirst-water," ",a.energy-energy," action=",a.activity)
  check(absf(a.hunger-before-float(p.hunger_rate)*0.55)<0.001 and absf(a.thirst-water-float(p.thirst_rate)*0.55)<0.001,"actual five minute basal hunger and thirst reduced")
  check(a.energy>energy,"actual resting energy net positive")
 meal("RATTATA",false); meal("PIDGEY",false); meal("CHARMANDER",true)
 var v:=large(); var point:=clearing(v)
 var plant:=actor(v,"CATERPIE",point+Vector2i.RIGHT)
 var meat:=actor(v,"PIDGEY",point)
 if not plant.is_empty() and not meat.is_empty():
  v.die(meat,"age")
  check(not v.Meat.forage(v,plant) and meat.meat.eaten_g==0,"herbivore does not eat meat")
 else: check(false,"herbivore fixture")
 print("KANTO_BALANCE_FORAGING checks=",checks," failed=",failures)
 quit(0 if failures.is_empty() else 1)
