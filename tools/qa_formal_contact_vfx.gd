extends "res://tools/qa_ecology_realtime_tackle.gd"
const FX=preload("res://runtime/ecology/ecology_battle_vfx.gd")
const A=preload("res://runtime/ecology/ecology_animator.gd")
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
func live_fx(n:Node,stage:String)->bool:
 if n.name=="BattleVFX" and n.active and n.mode==stage:return true
 for child in n.get_children():
  if live_fx(child,stage):return true
 return false
func capture(name:String)->void:
 await process_frame
 await RenderingServer.frame_post_draw
 var out:="res://.codex-maker/contact_vfx_20261206/"
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
 var code:=root.get_texture().get_image().save_png(out+name+".png")
 check(code==OK,"GPU capture "+name)
func run()->void:
 if DisplayServer.get_name()=="headless":quit(2);return
 var game=load("res://runtime/formal_ecology.tscn").instantiate()
 game.autosave_enabled=false;game.ecology_clock_enabled=false;game.input_enabled=false
 root.add_child(game);await process_frame
 var w:Model=game.ecology
 check(preload("res://tools/qa_formal_founder_policy.gd").valid(w),"current formal world")
 # Controlled two-body encounter, on the production scene and same
 # authority; no test journal, no mutation of the player's saved state.
 w.animals.clear();w.duels.clear();w.activities.clear();w.tribes.clear();w.space_segments.clear()
 w.motion_index_cache={};w.motion_grid={}
 for r in w.resources.values():r.occupants.clear()
 w.minute=420
 var at:=point(w);check(w.inside(at),"actual legal terrain")
 if not w.inside(at):game.free();quit(1);return
 var a:=add_actor(w,at,1.0);var b:=add_actor(w,at+Vector2i.RIGHT,0.0)
 a.relationships[b.uid]={"affinity":85,"trust":85,"contact_minutes":300,"last_contact":w.minute};b.relationships[a.uid]=a.relationships[b.uid].duplicate(true)
 a.iv.SPEED=31;b.iv.SPEED=0
 check(game.load_map(Model.region_id(at),at+Vector2i.DOWN*2,2),"production camera")
 await process_frame
 var view=game.ecology_view
 view.hud_canvas.hide()
 check(Combat.start(w,a.uid,b.uid),"actual TACKLE invitation")
 Combat.tick(w)
 var id:=w.duel_of(a.uid)
 for i in range(32):
  if id=="" or not w.duels.has(id) or w.duels[id].phase=="realtime":break
  w.advance_realtime(1.0)
  if i%4==0:await process_frame
 check(id!="" and w.duels.has(id) and w.duels[id].phase=="realtime","actual physical assembly")
 if id=="" or not w.duels.has(id) or w.duels[id].phase!="realtime":game.free();quit(1);return
 var session:Dictionary=w.duels[id]
 var windup_seen:=false;var dash_seen:=false;var impact_seen:=false;var bad_burst:=false;var contact_particles:=0;var contact_extent:=0.0
 var animator:Variant=view.animator
 for i in range(240):
  w.advance_realtime(Motor.DT)
  view.sync_actors(false);view.sync_realtime_actors();view.animate_actors(Motor.DT)
  var na:Node=view.actors.get(a.uid);var nb:Node=view.actors.get(b.uid)
  if na==null or nb==null:continue
  for n in [na,nb]:
   if live_fx(n,"charge") or live_fx(n,"release"):bad_burst=true
  var phase:String=session.rt.motors[a.uid].phase
  if phase=="windup" and not windup_seen:
   windup_seen=true;await capture("tackle_windup")
  if phase=="dash" and not dash_seen:
   dash_seen=true;await capture("tackle_dash")
  if not hits(w).is_empty() and not impact_seen:
   var target:Node=view.actors.get(hits(w)[0].uid)
   var impact:Sprite2D=target.get_node("SkillImpact")
   var fx=impact.get_node_or_null("BattleVFX")
   if fx!=null and fx.active:
    impact_seen=true
    contact_particles=0
    for stream in fx.streams:
     if stream.emitting:contact_particles+=stream.amount
    contact_extent=maxf(fx.art.texture.get_width(),fx.art.texture.get_height())*maxf(absf(fx.art.global_scale.x),absf(fx.art.global_scale.y))
    check(not fx.halo.visible and not fx.accent.visible and fx.art.texture!=animator.skill_atlas.frame("VFX_BLAST",0) and contact_extent<=18.1 and contact_particles<=6,"TACKLE local flash and <=6 sparks, no ring or blast")
    check(target.get_node("MaterialHit").amount<=5 and target.get_node("MaterialHit").lifetime<=0.181,"secondary hit emission bounded")
    await capture("tackle_paid_impact")
    break
  await process_frame
 check(windup_seen and dash_seen and impact_seen and not bad_burst,"actual three stages, no charge/release explosion")
 check(not releases(w).is_empty() and not hits(w).is_empty(),"paid release and actual HP hit")
 # Every registered skill receives semantic carrier-specific VFX.
 var fake:=Node2D.new();root.add_child(fake)
 var tested:=0
 for move in P.FORMS:
  var recipe:=P.native_recipe(w,move)
  if recipe.is_empty():continue
  var form:String=recipe.carrier
  FX.sync(fake,animator,recipe,form,"impact",Vector2.ZERO,42,Vector2.RIGHT,0,1.0,move)
  var fx=fake.get_node_or_null("BattleVFX")
  if fx==null:continue
  var is_blast:bool=fx.art.texture==animator.skill_atlas.frame("VFX_BLAST",0)
  check(is_blast==FX.explosive(recipe,"impact"),"blast routing "+move)
  if FX.contact(recipe):
   check(not fx.halo.visible and not fx.accent.visible and fx.streams[0].amount<=6 and not fx.streams[1].emitting and not fx.streams[2].emitting,"contact budget "+move)
   FX.sync(fake,animator,recipe,form,"charge",Vector2.ZERO,42,Vector2.RIGHT,0,1.0,move)
   check(not fx.active,"no contact charge "+move)
   FX.sync(fake,animator,recipe,form,"release",Vector2.ZERO,42,Vector2.RIGHT,0,1.0,move)
   check(not fx.active,"no contact release "+move)
  tested+=1
 fake.free()
 var before:=norm(w.snapshot())
 for i in range(4):view.sync_realtime_actors();view.animate_actors(Motor.DT);await process_frame
 check(norm(w.snapshot())==before,"render cannot change authoritative world")
 game.free();await process_frame
 check(FX.active_count==0,"visual budget cleanup")
 print("FORMAL_CONTACT_VFX checks=",checks," failed=",failures," routes=",tested," contact_extent=",contact_extent," particles=",contact_particles)
 quit(0 if failures.is_empty() and tested>=40 else 1)
