extends "res://tools/qa_partner_natural_materials_0944_dec13.gd"
const WOOD="res://qa_reports/partner_natural_wood_0945_dec13.json"
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	var doc:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(MATERIALS));var uid:String=doc.uid
	var g=load("res://runtime/formal_ecology.tscn").instantiate();g.autosave_enabled=false;g.ecology_clock_enabled=true
	root.add_child(g);await process_frame;key(root,KEY_1);await settle(g)
	if not g.apply_snapshot(doc.state):quit(4);return
	var w=g.ecology
	var logs:Array=[]
	for r in w.resources.values():
		if r.kind in ["log","driftwood"] and r.stock>0 and w.distance(g.cell,w.pos(r.cell))<=50:logs.append(r)
	logs.sort_custom(func(a,b):return w.distance(g.cell,w.pos(a.cell))<w.distance(g.cell,w.pos(b.cell)))
	for r in logs.slice(0,4):
		for i in range(5):
			if await resource_click(g,r.id,"resource_material"):
				print("WOOD_CLICK ",r.id," ",g.cell," count=",quantity(g,"ECO_WOOD")," ",g.ecology_view.interaction_notice)
				if quantity(g,"ECO_WOOD")>=5:break
			if not await approach_resource(g,r):
				# The visible resource can be adjacent diagonally to the player.
				# Test one ordinary legal key direction, not an injected move.
				var q:Vector2i=w.pos(r.cell);var before:Vector2i=g.cell
				var choices:Array=[Vector2i(signi(q.x-before.x),0),Vector2i(0,signi(q.y-before.y))]
				for d in choices:
					if d==Vector2i.ZERO or not g.player_nav_candidate(before+d):continue
					var action:String={Vector2i.LEFT:"ui_left",Vector2i.RIGHT:"ui_right",Vector2i.UP:"ui_up",Vector2i.DOWN:"ui_down"}[d]
					Input.action_press(action);await create_timer(0.22).timeout;Input.action_release(action);await settle(g)
					if g.cell!=before:break
		if quantity(g,"ECO_WOOD")>=5:break
	print("WOOD_RESULT ",quantity(g,"ECO_WOOD")," fiber=",quantity(g,"ECO_FIBER")," minute=",w.minute)
	write_journal(g,uid,WOOD);await shot("natural_wood_0945")
	quit(0 if quantity(g,"ECO_WOOD")>=5 else 1)
