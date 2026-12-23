extends RefCounted
## A read-only presentation publication, never a second simulation owner.
## Copies only render inputs; never restores/generates a region, never
## executes a tick or writes a journal. Large unchanged tables keep their
## previously detached copy. All nested containers are isolated.
const World=preload("res://runtime/ecology/caterpie_world.gd")
const SCALARS=["minute","rt_subtick","map_width","map_height","environment_enabled","caves_enabled","rodent_family_enabled","spatial_motion_enabled","size_variation_enabled","realtime_combat_enabled","continuous_ground_enabled","continuous_space_enabled","expanded_formal_kanto","kanto_test_profile","formal_predation_enabled","bird_family_enabled","player_obstacle","player_previous","native_ground_static_epoch","presentation_topology_revision","ambient_minute"]
const TABLES=["animals","resources","soil","water_cells","totals","events","duels","activities","tribes","trainers","space_segments","world_fields","field_requests","ambient_energy","caves","home_ranges","population_retired","habitat_records","cave_player","rampage_ids","resource_kind_index","resource_sections","resource_topology_cells","cell_index","crown_cell_index","banks","bank_sections","presentation_topology_events"]
const META=["region_id","regional_climate","presentation_turn","presentation_continuous","presentation_yaw","presentation_pitch","surface_height_cache","water_basin_index","human_combat_motor","native_player_uid","direct_control_uid","climate_day_cache"]
var model:World
var source_id:=0
var publications:=0
var copied_tables:=0
var capture_usec:=0
var delta_rows_enabled:=true
var copied_rows:=0
var reused_rows:=0
# A changed table is not a reason to clone its unchanged entities.
# The new top-level dictionary follows the authoritative insertion order;
# its unchanged nested rows are already detached from the live model.
func copy_changed_rows(value:Dictionary,prior:Dictionary)->Dictionary:
 var out:Dictionary={}
 for id in value:
  if prior.has(id) and prior[id]==value[id]:
   out[id]=prior[id];reused_rows+=1
  else:
   out[id]=copy_value(value[id]);copied_rows+=1
 return out
func copy_value(value:Variant)->Variant:
 if value is Dictionary or value is Array:return value.duplicate(true)
 return value
func capture(w:World)->void:
 var start:=Time.get_ticks_usec()
 if model==null or source_id!=w.get_instance_id():
  source_id=w.get_instance_id();model=World.new()
  model.individual.catalog.tables=w.individual.catalog.tables.duplicate(true)
  model.individual.ready=w.individual.ready
  model.individual.rodents_ready=w.individual.rodents_ready
  model.individual.kanto_ready=w.individual.kanto_ready
  model.kanto_catalog=w.kanto_catalog.duplicate(true)
  model.set_meta("presentation_owner_id",source_id)
 for k in SCALARS:model.set(k,w.get(k))
 model.rng.seed=w.rng.seed
 for k in TABLES:
  var value:Variant=w.get(k)
  var prior:Variant=model.get(k)
  if prior!=value:
   if delta_rows_enabled and k in ["resources","soil","animals","caves","water_cells"] and not prior.is_empty():
    model.set(k,copy_changed_rows(value,prior))
   else:model.set(k,copy_value(value))
   copied_tables+=1
 for k in META:
  if w.has_meta(k):
   var value:Variant=w.get_meta(k)
   if not model.has_meta(k) or model.get_meta(k)!=value:model.set_meta(k,copy_value(value))
  elif model.has_meta(k):model.remove_meta(k)
 model.duel_members_valid=false
 publications+=1;capture_usec+=Time.get_ticks_usec()-start

# Camera-only consumers reuse resident GPU data. Never pass this model to
# actor, terrain or gameplay synchronization.
var camera_model:World
var camera_source:=0
var camera_anchor:=Vector3.ZERO
var camera_support:=0.0
func capture_camera(w:World,uid:String,cell:Vector2i)->void:
 var start:=Time.get_ticks_usec()
 if camera_model==null or camera_source!=w.get_instance_id():
  camera_model=World.new()
  camera_source=w.get_instance_id()
 for key in ["minute","map_width","map_height","expanded_formal_kanto","environment_enabled"]:camera_model.set(key,w.get(key))
 camera_model.rng.seed=w.rng.seed
 camera_model.set_meta("climate_day_cache",w.Climate.daily(w).duplicate(true))
 var actor:Dictionary=w.animals.get(uid,{})
 camera_anchor=w.Motor.point3(w,actor) if not actor.is_empty() else Vector3(cell.x*32,cell.y*32,0)
 # Capture the exact live ground support, not a detached flat world.
 camera_support=w.Entities.Heightfield.display_elevation(w.Entities.Heightfield.sample(w,Vector2(camera_anchor.x,camera_anchor.y)))
 publications+=1
 capture_usec+=Time.get_ticks_usec()-start
