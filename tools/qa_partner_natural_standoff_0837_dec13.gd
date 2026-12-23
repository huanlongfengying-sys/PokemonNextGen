extends "res://tools/qa_partner_natural_boundary_0826_dec13.gd"
# A different, cautious player decision, not a forced encounter. Select the
# actual new F-menu action if a live rare clue is inside observation distance.
func shot(name:String)->void:
	await super.shot(name+"_standoff0837")
func select_menu(g,index:int)->bool:
	var chosen:Dictionary=g.trainer_menu_rows[index]
	if chosen.kind=="field":
		for i in range(g.trainer_menu_rows.size()):
			var item:Dictionary=g.trainer_menu_rows[i]
			if item.kind=="field_standoff" and item.value==chosen.value:
				print("NATURAL_STANDOFF_SELECTION ",JSON.stringify(g.fieldwork.rows[int(item.value)]))
				return await super.select_menu(g,i)
	return await super.select_menu(g,index)
