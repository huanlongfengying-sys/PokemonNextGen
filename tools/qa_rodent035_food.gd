extends "res://tools/qa_ecology_food_extremes.gd"
func fixture()->Model:
 var w:=Model.new()
 w.bird_family_enabled=true; w.rodent_family_enabled=true; w.caves_enabled=true; w.spatial_motion_enabled=true; w.size_variation_enabled=true; w.realtime_combat_enabled=true; w.continuous_ground_enabled=true; w.continuous_space_enabled=true
 w.setup(); w.animals.clear(); w.tribes.clear(); w.activities.clear(); w.space_segments.clear()
 for r in w.resources.values(): r.occupants.clear()
 return w
func clone(w:Model)->Model:
 var c:=Model.new()
 c.caves_enabled=true; c.rodent_family_enabled=true; c.bird_family_enabled=true; c.spatial_motion_enabled=true; c.size_variation_enabled=true; c.realtime_combat_enabled=true; c.continuous_ground_enabled=true; c.continuous_space_enabled=true
 return c if c.restore(JSON.parse_string(JSON.stringify(w.snapshot()))) else null
func run()->void:
 for species in ["RATTATA","RATICATE"]:
  for q in [0.0,0.5,1.0]:
   food_case(species,"seed",q)
   water_case(species,q)
 print("RODENT_FOOD_QA ",checks," failed=",failures)
 quit(0 if failures.is_empty() else 1)