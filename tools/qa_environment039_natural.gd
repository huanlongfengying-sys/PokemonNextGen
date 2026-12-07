extends SceneTree
const W=preload("res://runtime/ecology/caterpie_world.gd")
const C=preload("res://runtime/ecology/ecology_caves.gd")
func _initialize()->void:
 var w:=W.new()
 w.environment_enabled=true; w.caves_enabled=true; w.rodent_family_enabled=true; w.bird_family_enabled=true
 var physical:= "--physical" in OS.get_cmdline_user_args()
 w.spatial_motion_enabled=physical; w.size_variation_enabled=physical; w.realtime_combat_enabled=physical; w.continuous_ground_enabled=physical; w.continuous_space_enabled=physical
 var seed:=20261204
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--seed="): seed=int(arg.get_slice("=",1))
 w.setup(seed)
 if not w.initialized: quit(1); return
 var ticks:=288 if physical else 1440
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--ticks="): ticks=maxi(1,int(arg.get_slice("=",1)))
 var affected:Dictionary={}; var counts:Dictionary={}; var seen:Dictionary={}; var severe:=0; var rodent_counts:Dictionary={}
 for i in range(ticks):
  if physical:
   for j in range(int(w.realtime_clock_steps()/48)): w.advance_realtime(0.8)
  else: w.tick()
  for a in w.animals.values():
   if a.alive and not a.is_egg and (a.hunger>=95 or a.thirst>=95):
    severe+=5; affected[a.uid]=int(affected.get(a.uid,0))+5
  for e in w.events:
   if not e.kind.begins_with("burrow") and not e.kind.begins_with("cave") and not e.kind.begins_with("rodent") and e.kind not in ["egg_laid","hatch","feed_chick","evolution","battle_action"]: continue
   var k:String=str(e.minute)+":"+e.uid+":"+e.kind+":"+JSON.stringify(e.data)
   if seen.has(k): continue
   seen[k]=true; counts[e.kind]=int(counts.get(e.kind,0))+1
   if w.animals.has(e.uid) and w.Profiles.rodent(w.animals[e.uid]): rodent_counts[e.kind]=int(rodent_counts.get(e.kind,0))+1
  if (i+1)%288==0 or i+1==ticks:
   print("AFFECTED ",affected); print("DAY ",(i+1)/288," rodent=",rodent_counts," all=",counts," severe=",severe)
   for a in w.animals.values():
    if true: print(a.uid," ",a.species_id," lv",a.level," ",a.activity," ",a.cell," ",a.get("underground",{})," hunger=",a.hunger," thirst=",a.thirst," energy=",a.energy," hp=",a.hp," alive=",a.alive)
   var c:=W.new()
   c.environment_enabled=true; c.caves_enabled=true; c.rodent_family_enabled=true; c.bird_family_enabled=true
   c.spatial_motion_enabled=physical; c.size_variation_enabled=physical; c.realtime_combat_enabled=physical; c.continuous_ground_enabled=physical; c.continuous_space_enabled=physical
   if not c.restore(JSON.parse_string(JSON.stringify(w.snapshot()))): print("FAIL restore"); quit(1); return
 print("ENVIRONMENT_NATURAL_END minute=",w.minute," physical=",physical," severe=",severe)
 quit(0 if severe==0 else 1)