extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const H=preload("res://runtime/ecology/ecology_heightfield.gd")
const T=preload("res://runtime/ecology/ecology_terrain.gd")
const R=preload("res://runtime/ecology/ecology_region_surface.gd")
const M=preload("res://runtime/ecology/ecology_orbit_mesh.gd")
class Owner extends "res://runtime/ecology/caterpie_lab.gd":
 func _ready():pass
class Reference extends Node2D:
 const SECTION_SIZE=16
 var world
 var render_region:Rect2i
 var snow_layer:TileMapLayer
 var waterfall_candidates:Dictionary={}
 var owner_view:Node2D
 func texture(id:String)->Texture2D:return owner_view.texture(id)
var failures:Array=[]
var checks:=0
func _initialize():call_deferred("run")
func ck(ok:bool,label:String):
 checks+=1;print("PASS " if ok else "FAIL ",label)
 if not ok:failures.append(label)
func describe(nodes:Array)->Array:
 var out:Array=[]
 for n in nodes:
  var ar:Array=n.get_meta("orbit_mesh_arrays")
  out.append([n.texture.get_instance_id(),n.z_index,n.get_meta("face_direction",Vector2.ZERO),n.material.get_shader_parameter("animation_step"),n.material.get_shader_parameter("animation_frames"),n.material.get_shader_parameter("animation_duration"),n.material.get_shader_parameter("opacity"),ar[Mesh.ARRAY_VERTEX],ar[Mesh.ARRAY_TEX_UV],ar[Mesh.ARRAY_COLOR],n.get_meta("orbit_world_bounds")])
 return out
func run():
 var owner:=Owner.new();root.add_child(owner)
 var w:=S.model(S.Atlas.ANCHOR);w.setup();w.minute=720;owner.world=w
 var p:=Vector2i(-1,-1)
 for value in w.water_cells.values():
  var q:Vector2i=w.pos(value)
  if T.fall_direction(w,q)!=Vector2i.ZERO:p=q;break
 if p.x<0:root.remove_child(owner);owner.free();quit(2);return
 var n:int=0;var vertices:=0;var falls:=0;var old_us:=0;var new_us:=0
 var before:Dictionary=w.snapshot()
 for row in [[w,Rect2i(Vector2i(p.x/16,p.y/16)*16,Vector2i(32,32)),Vector2(16000,12000),Vector2(1.0,1.0)],[S.create_at_epoch("4,3",720*96),Rect2i(16,16,32,32),Vector2(-12000,16000),Vector2(1.5,2.0)]]:
  var actual=row[0];var area:Rect2i=row[1];var payload:=R.capture(actual,R.rect_data(area))
  var strip:=R.new();root.add_child(strip)
  if not strip.initialize(owner,payload,row[2],row[3]):quit(2);return
  strip.mesh.native_batches=true
  var ref:=Reference.new();ref.world=strip.world;ref.render_region=strip.render_region;ref.owner_view=owner;root.add_child(ref)
  var layer:=TileMapLayer.new();layer.name="Terrain";layer.tile_set=strip.tileset;ref.add_child(layer)
  var mesh:=M.new();mesh.native_batches=true;mesh.map_scale=row[3];mesh.map_offset=row[2];ref.add_child(mesh)
  var required:Array=strip.remaining.duplicate()
  var t:=Time.get_ticks_usec()
  for k in required:
   var section:=Rect2i(k*16,Vector2i.ONE*16).intersection(strip.render_region)
   for y in range(section.position.y,section.end.y):
    for x in range(section.position.x,section.end.x):
     var q:=Vector2i(x,y);var spec:=strip.spec_at(q);T.apply_material(layer.tile_set,spec)
     layer.set_cell(q,spec[0],Vector2i(spec[1],0),spec[2])
     if spec[4]>0:ref.waterfall_candidates[q]=M.DIRS[spec[4]-1];falls+=1
   mesh.build_chunk(ref,k)
  old_us+=Time.get_ticks_usec()-t
  t=Time.get_ticks_usec()
  while not strip.advance():pass
  new_us+=Time.get_ticks_usec()-t
  ck(not strip.has_node("Terrain") and strip.remaining.is_empty(),"direct strip no hidden tile map, all sections submitted")
  for k in required:
   var a:=describe(mesh.chunks[k]);var b:=describe(strip.mesh.chunks[k])
   ck(a==b,"identical native vertex/UV/color/material/bounds in "+str(k))
   for g in b:vertices+=g[7].size()
   n+=1
  root.remove_child(ref);ref.free();root.remove_child(strip);strip.free()
 ck(n>0 and vertices>0 and falls>0 and w.snapshot()==before,"real falls, terrain and authoritative snapshot retained")
 print("DIRECT_STRIP_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"chunks":n,"vertices":vertices,"falls":falls,"reference_us":old_us,"direct_us":new_us,"snapshot_same":w.snapshot()==before}))
 root.remove_child(owner);owner.free();quit(0 if failures.is_empty() else 1)

