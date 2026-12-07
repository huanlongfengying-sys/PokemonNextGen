extends "res://tools/qa_ecology_realtime_tackle.gd"
const Formal=preload("res://runtime/formal_ecology.gd")
func press(game,key:int)->void:
 var e:=InputEventKey.new()
 e.pressed=true; e.keycode=key
 game._unhandled_key_input(e)
func speed()->void:
 var game=Formal.new()
 game.autosave_enabled=false
 check(game.ecology_time_multiplier==10.0,"formal default x10")
 press(game,KEY_1); check(game.ecology_time_multiplier==1.0,"1 switches x1")
 press(game,KEY_3); check(game.ecology_time_multiplier==10.0,"3 switches x10")
 press(game,KEY_2); check(game.ecology_time_multiplier==5.0,"2 switches x5")
 press(game,KEY_T); check(game.ecology_time_multiplier==1.0,"T switches to x1")
 press(game,KEY_T); check(game.ecology_time_multiplier==10.0,"T switches back to x10")
 game.free()
func rampage()->void:
 var w:=fixture(); var at:=point(w)
 var a:=add_actor(w,at,0.8); var b:=add_actor(w,at+Vector2i.RIGHT,0.2)
 b.hunger=88.0; b.energy=5.0
 w.individual.damage(b,int(b.hp)-1)
 check(a.species_id==b.species_id and not w.Rampage.fighting(b) and w.Rampage.toggle(w,a.uid,true),"same species fatigued target fixture")
 check(w.Rampage.ground_candidate(w,a,b),"same species weak victim not filtered")
 var before:int=w.totals.deaths
 for i in range(1800):
  w.advance_realtime(Motor.DT)
  if not b.alive: break
 check(not b.alive and b.hp==0 and w.totals.deaths==before+1,"paid rampage KO becomes actual death")
 var contact:=hits(w).any(func(e):return e.uid==b.uid and e.data.attacker==a.uid and e.data.hp_after==0)
 check(contact and b.has("meat") and b.meat.killer==a.uid,"lethal hit and source owned meat")
 if b.has("meat"):
  var g:int=w.totals.meat_generated_g
  w.die(b,"battle",a.uid)
  check(g>0 and w.totals.meat_generated_g==g,"death cannot duplicate meat")
  check(w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute),"carcass mass ledger conserves")
  check(clone(w)!=null,"completed lethal session restores")
func hunt()->void:
 var w:=Model.new()
 w.configure_kanto_test_profile()
 w.environment_enabled=true; w.caves_enabled=true
 w.spatial_motion_enabled=true; w.size_variation_enabled=true
 w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true
 w.setup(); w.minute=480
 check(w.initialized and w.Birds.prey_floor(w)==0,"Kanto has no artificial last-four protection")
 var at:=point(w)
 var aid:=w.spawn("PIDGEY",at,"MALE",false,[],true)
 var bid:=w.spawn("CATERPIE",at+Vector2i(2,0),"FEMALE",false,[],true)
 check(aid!="" and bid!="","legal hunter and prey spawned")
 if aid=="" or bid=="": return
 var a:Dictionary=w.animals[aid]; var b:Dictionary=w.animals[bid]
 a.size_value=0.0; b.size_value=0.0; a.hunger=50.0; a.energy=98.0; a.thirst=5.0; a.activity="rest"
 b.energy=90.0; b.hunger=5.0; b.thirst=5.0; b.activity="rest"
 # Lower health as a controlled fixture; the actual final hit must come from the motor.
 w.individual.damage(b,int(b.hp)-1)
 check(w.individual.update_level(a,9),"hunter reaches native Gust level")
 var unit=w.individual.unit(a); unit.learn_move("GUST",0); a.merge(unit.state,true)
 a.moves=a.moves.filter(func(m):return m.id=="GUST")
 check(w.Realtime.native_ready(a),"hunter has a real paid ranged attack")
 check(w.Profiles.prey_for(a,b) and w.Birds.prey_count(w,a)==1,"Pidgey hunts a lone Caterpie")
 check(not w.Combat.Traits.willing(a,b,"social") and not w.Combat.Traits.willing(b,a,"social"),"predator and prey reject friendly invitations")
 # Find an actual legal spacing using the original motor.
 for d in w.DIRS:
  var q:=w.pos(a.cell)+d*w.Combat.spacing(a,b,d)
  if w.SpatialMotion.landing_clear(w,b,q):
   b.cell=w.xy(q); b.rt_position=Motor.pack(Vector2(q*32)); break
 check(w.Birds.hunt_tick(w,a),"actual hunger initiates hunt")
 for i in range(1800):
  w.advance_realtime(Motor.DT)
  if not b.alive: break
 print("HUNT_EVENTS ",w.events.filter(func(e):return e.kind in ["hunt_started","hunt_contact_started","hunt_contact_ended","hunt_kill","death","meat_created","hit","battle_action"]))
 check(not b.alive and b.hp==0 and b.has("meat"),"natural hunt KO directly settles death and meat")
 if b.has("meat"):
  check(b.meat.cause=="predation" and b.meat.killer==a.uid and w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute),"predation source and mass proof")
  var c:=Model.new(); c.configure_kanto_test_profile(); c.environment_enabled=true; c.caves_enabled=true; c.spatial_motion_enabled=true; c.size_variation_enabled=true; c.realtime_combat_enabled=true; c.continuous_ground_enabled=true; c.continuous_space_enabled=true
  check(c.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"predation snapshot restore")
func run()->void:
 speed(); rampage(); hunt()
 print("FORMAL_PREDATION_SPEED checks=",checks," failed=",failures)
 quit(0 if failures.is_empty() else 1)
