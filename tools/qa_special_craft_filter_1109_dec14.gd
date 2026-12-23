extends "res://tools/qa_formal_buildings_dec09.gd"
func run()->void:
	var g=load("res://runtime/formal_ecology.tscn").instantiate()
	g.autosave_enabled=false;g.ecology_clock_enabled=false;g.input_enabled=false
	root.add_child(g);await process_frame
	g.input_enabled=true
	g.open_craft()
	var cv=g.craft_view
	check(is_instance_valid(cv) and cv.visible,"actual native crafting window")
	if not is_instance_valid(cv):result();return
	cv.select_recipe("special_z_ring");cv.refresh(true)
	check(cv.page=="craft" and cv.category.get_selected_id()==cv.SPECIAL_GROUP,"actual special category selection")
	var ids:Array=[]
	for i in range(cv.recipes.item_count):ids.append(cv.recipes.get_item_metadata(i))
	check(ids.size()==41 and ids.all(func(id):return str(id).begins_with("special_")),"all 41 recipes only in special category")
	check(cv.icon.texture!=null and cv.info.text.length()>0,"original item icon and materials")
	var icon_ids:Array=["NORMALIUMZ","FIGHTINIUMZ","FLYINIUMZ","POISONIUMZ","GROUNDIUMZ","ROCKIUMZ","BUGINIUMZ","GHOSTIUMZ","STEELIUMZ","FIRIUMZ","WATERIUMZ","GRASSIUMZ","ELECTRIUMZ","PSYCHIUMZ","ICIUMZ","DRAGONIUMZ","DARKINIUMZ","FAIRIUMZ","PIKANIUMZ","ALORAICHIUMZ","EEVIUMZ","SNORLIUMZ","MEWNIUMZ","DECIDIUMZ","INCINIUMZ","PRIMARIUMZ","LYCANIUMZ","MIMIKIUMZ","KOMMONIUMZ","TAPUNIUMZ","SOLGANIUMZ","LUNALIUMZ","MARSHADIUMZ","ULTRANECROZIUMZ"]
	var unique_crystals:Dictionary={}
	for id in icon_ids:
		var row:Dictionary=g.PlayerUI.legacy_icon_row(id)
		var tex:Texture2D=g.PlayerUI.item_icon(id)
		check(row.get("file")==id+".png" and row.get("mode")=="exact_local" and tex!=null and not tex.get_image().is_empty(),"real local item icon "+id)
		if tex!=null:unique_crystals[tex.get_image().get_data().hex_encode()]=true
	check(unique_crystals.size()==34,"34 distinct Z crystal pixel images")
	cv.configure_mode("build")
	check(cv.category.get_item_index(cv.SPECIAL_GROUP)<0 and not cv.catalog_rows.is_empty(),"special category excluded from construction")
	cv.configure_mode("gear")
	check(cv.category.get_item_index(cv.SPECIAL_GROUP)<0,"special category excluded from wearable gear")
	cv.select_recipe("special_stone_charizarditex")
	check(cv.selected=="special_stone_charizarditex" and cv.category.get_selected_id()==cv.SPECIAL_GROUP,"existing craft selection opens special recipe")
	if DisplayServer.get_name()!="headless":await capture("special_craft_icons_1230_dec14")
	root.remove_child(g);g.free();result()
