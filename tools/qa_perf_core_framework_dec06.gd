extends SceneTree
const F=preload("res://runtime/ecology/ecology_skill_framework.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var game=load("res://runtime/formal_ecology.tscn").instantiate()
	game.autosave_enabled=false;game.input_enabled=false;game.ecology_clock_enabled=false
	root.add_child(game);await process_frame
	if not preload("res://tools/qa_formal_dense_fixture.gd").prepare(game):quit(1);return
	var w=game.ecology
	if w==null or w.animals.size()!=296:quit(1);return
	var program:Dictionary={"mode":"selector","when":"always","steps":[{"when":"near","recipe":{"base":"TACKLE"}},{"when":"always","mode":"sequence","steps":[{"when":"far","recipe":{"base":"GUST"}},{"when":"always","recipe":{"base":"PROTECT"}}]}]}
	var old_us:=0;var new_us:=0;var selected:=0
	for i in range(1500):
		var guard:Callable=func(when):return when=="always" or when=="near" and i%3==0 or when=="far" and i%3==1
		var eligible:Callable=func(p):return (i%7!=0) and (p.base!="TACKLE" or i%5!=0)
		var stamp:=Time.get_ticks_usec();var old:=F.choose(program,[],guard,eligible);old_us+=Time.get_ticks_usec()-stamp
		stamp=Time.get_ticks_usec();var new:=F.choose_cached(w,"fixture:chain",program,[],guard,eligible);new_us+=Time.get_ticks_usec()-stamp
		if old!=new:print("FRAMEWORK_DIFF ",i," ",old," ",new);quit(1);return
		if not new.is_empty():selected+=1
	# Ring rollover and ordered receipt identity.
	var checks:=0
	for i in range(530):
		w.event("qa_receipt_a" if i%3==0 else "qa_receipt_b","fixture",{"serial":i})
		for kind in ["qa_receipt_a","qa_receipt_b"]:
			if w.recent_events(kind)!=w.events.filter(func(e):return e.kind==kind):print("RECEIPT_DIFF ",i);quit(1);return
			checks+=1
	print("FRAMEWORK_CACHE_EXACT choices=1500 selected=",selected," receipts=",checks," old_ms=",old_us/1000.0," new_ms=",new_us/1000.0)
	w.remove_meta("framework_chain_cache")
	root.remove_child(game);game.free();quit(0 if selected>0 else 1)
