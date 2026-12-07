extends SceneTree
## Actual GPU timed sampling of every defined clip in the shared gallery.
## This is an animation-motion audit, not evidence of natural invocation.
const Actions=preload("res://runtime/ecology/ecology_actions.gd")
const Body=preload("res://runtime/ecology/ecology_body.gd")
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
var checks:=0
var failures:Array[String]=[]
var index:Array=[]
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func run()->void:
	var g=load("res://runtime/ecology/ecology_gallery.tscn").instantiate()
	root.add_child(g); await process_frame
	g.controls.hide(); g.playing=false
	var metrics:Dictionary={}
	for species in g.FAMILY:
		var p:Dictionary=Profiles.FAMILY[species]
		metrics[species]=g.lab.animator.body.atlas_metrics(g.lab.animator.texture(species),float(p.scale))
		check(metrics[species].min_px.x>0 and metrics[species].min_px.y>0 and metrics[species].max_px.x<80,species+" all 16 real opaque frame sizes")
	for template in Body.TEMPLATES:
		var t:Dictionary=Body.TEMPLATES[template]
		check(Body.CAPABILITIES.has(template) and Body.SEGMENTS.has(template) and ["mouth","foot","wing"].all(func(k):return t.has(k) and Vector2(t[k][0],t[k][1]).clamp(Vector2.ZERO,Vector2.ONE)==Vector2(t[k][0],t[k][1])),"body contract "+template)
	var ids:=Actions.action_ids(); var count:=0; var moving:=0; var static_clips:Array=[]
	# Seven samples avoid aliasing five-cycle shakes into a static pose.
	var sheet:=Image.create_empty(1400,960,false,Image.FORMAT_RGBA8); sheet.fill(Color(0.06,0.08,0.08))
	var page:=0
	for clip in ids:
		var species_index:=-1
		for i in [0,2,1,3,4,5,6,7]:
			if g.allowed(g.FAMILY[i],clip): species_index=i; break
		if species_index<0: check(false,"missing gallery clip "+clip); continue
		g.choose(species_index,clip,1); g.playing=false; g.controls.hide(); g.lab.animator.particles_enabled=false; g.lab.animator.sounds_enabled=false
		if g.preview_ids.is_empty(): check(false,"missing preview "+clip); continue
		var uid:String=g.preview_ids[0]; var a:Dictionary=g.lab.world.animals[uid]; var node:Node2D=g.lab.actors[uid]; var sprite:Sprite2D=node.get_node("Sprite")
		if clip=="egg": a.stage_age=1300
		if clip=="corpse": g.lab.world.die(a); node.set_meta("corpse_settled",true)
		var signatures:Dictionary={}; var phases:Dictionary={}
		var duration:float=Actions.clip_for(clip)[0]
		for f in range(7):
			g.advance_visual(duration/7.0)
			await process_frame
			await RenderingServer.frame_post_draw
			var sig:=str(sprite.frame_coords)+str(sprite.position.snapped(Vector2(0.01,0.01)))+str(sprite.scale.snapped(Vector2(0.001,0.001)))+str(snappedf(sprite.rotation,0.001))
			for key in ["head_pitch","amplitude","crawl_compress","crawl_arch","wing_flex"]: sig+=str(snappedf(float(sprite.material.get_shader_parameter(key)),0.001))
			signatures[sig]=true; phases[node.get_meta("phase","")]=true
			var im:=root.get_texture().get_image(); var screen:=root.get_canvas_transform()*(node.global_position+Vector2(0,-18))
			var rect:=Rect2i(clampi(int(screen.x)-100,0,im.get_width()-200),clampi(int(screen.y)-96,0,im.get_height()-192),200,192)
			sheet.blit_rect(im.get_region(rect),Rect2i(0,0,200,192),Vector2i(f*200,(count%5)*192))
		var nonstatic:=signatures.size()>1
		if nonstatic: moving+=1
		else: static_clips.append(clip)
		check(node.get_meta("activity","")==clip or clip in ["dead","hatch","emerge"],"shared playback "+clip)
		index.append({"clip":clip,"species":g.FAMILY[species_index],"sheet":page,"row":count%5,"distinct_subject_poses":signatures.size(),"phases":phases.keys()})
		count+=1
		if count%5==0 or count==ids.size():
			check(sheet.save_png(ProjectSettings.globalize_path("res://.motion-unification/gm037_animation_audit_7frames_%02d.png"%page))==OK,"GPU frames sheet "+str(page))
			page+=1; sheet.fill(Color(0.06,0.08,0.08))
	var report:=FileAccess.open("res://.motion-unification/gm037_animation_audit_7frames_index.json",FileAccess.WRITE)
	report.store_string(JSON.stringify({"metrics":metrics,"clips":index,"moving":moving,"static":static_clips},"\t")); report.close()
	print("ANIMATION_AUDIT ",checks," clips=",count," moving=",moving," static=",static_clips," failures=",failures)
	quit(0 if failures.is_empty() else 1)
