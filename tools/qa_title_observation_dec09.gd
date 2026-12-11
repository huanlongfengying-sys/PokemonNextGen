extends SceneTree
const Title=preload("res://runtime/presentation/ecology_title.tscn")
var failures:=0
var menu:Node2D
func _initialize()->void:call_deferred("run")
func check(ok:bool,label:String)->void:
	print("TITLE_QA ","PASS " if ok else "FAIL ",label)
	if not ok:failures+=1
func run()->void:
	menu=Title.instantiate();root.add_child(menu)
	for i in range(200):
		await process_frame
		if menu.ready_for_view:break
	check(menu.ready_for_view,"production observation initialized")
	if not menu.ready_for_view:quit(1);return
	await create_timer(0.6).timeout
	check(not menu.game.autosave_enabled and menu.game.autosave_store==null,"journal disabled")
	check(menu.ambience.size()==3 and menu.ambience[0].amount+menu.ambience[1].amount+menu.ambience[2].amount==102,"three real particle emitters")
	var names:Dictionary={}
	for i in range(8):
		if i>0:menu.choose_shot(true)
		await create_timer(0.8).timeout
		var uid:String=menu.focus_uid
		check(menu.visible_subject(uid),"shot %d actual rendered subject %s"%[i,uid])
		if menu.game.ecology.animals.has(uid):names[menu.game.ecology.animals[uid].species_id]=true
		if i in [0,2,5]:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://.motion-unification/title-focus-dec09-%d.png"%i)
	check(menu.checked_shots>=8,"at least eight accepted compositions")
	check(names.size()>=3,"species variety")
	menu.focus_uid="missing-test-subject"
	await create_timer(0.8).timeout
	check(menu.visible_subject(menu.focus_uid),"missing subject recovers to actual Pokemon")
	check(not menu.game.player_hud.visible and not menu.game.sprite.visible,"no trainer HUD or trainer sprite")
	print("TITLE_QA_RESULT failures=",failures," shots=",menu.checked_shots," rejected=",menu.invalid_shots," species=",names.keys())
	quit(0 if failures==0 else 1)
