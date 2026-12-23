extends SceneTree
const INTAKE="res://qa_reports/special_form_intake_0534/"
const OUT="res://runtime/ecology/data/special_forms/"
func _initialize()->void:
	var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(INTAKE+"manifest.json"))
	var rows:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(INTAKE+"rows.json"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var ready:Dictionary={}
	for id in rows:
		var converted:Dictionary={}
		for variant in ["normal","shiny"]:
			var p:Dictionary=manifest.forms[id][variant]
			var src:=Image.load_from_file(INTAKE+p.file)
			if src==null or src.is_empty():break
			src.convert(Image.FORMAT_RGBA8)
			var w:=int(p.width);var h:=int(p.height);var count:=int(p.frames)
			if src.get_width()<w*count or src.get_height()<h*8:break
			var atlas:=Image.create_empty(256,256,false,Image.FORMAT_RGBA8)
			var okay:=true
			for row in range(4):
				for col in range(4):
					var dir:int=[0,2,6,4][row]
					var frame:=src.get_region(Rect2i(mini(count-1,floori(float(col*count)/4.0))*w,dir*h,w,h))
					if frame.get_used_rect().size==Vector2i.ZERO:okay=false;break
					var ratio:=minf(1.0,minf(64.0/w,64.0/h))
					if ratio<1.0:frame.resize(maxi(1,roundi(w*ratio)),maxi(1,roundi(h*ratio)),Image.INTERPOLATE_NEAREST)
					atlas.blit_rect(frame,Rect2i(Vector2i.ZERO,frame.get_size()),Vector2i(col*64,row*64)+(Vector2i(64,64)-frame.get_size())/2)
				if not okay:break
			if not okay:break
			converted[variant]=atlas
		if converted.size()!=2:
			print("REJECTED ",id);continue
		var ok:=true
		for variant in converted:
			var name:String=id+("_shiny" if variant=="shiny" else "")+".png"
			if converted[variant].save_png(OUT+name)!=OK:ok=false;break
			manifest.forms[id][variant].output=OUT+name
		if ok:
			ready[id]=rows[id];print("ATLAS_OK ",id)
	if not ready.has("CHARIZARD_1"):quit(1);return
	for id in manifest.forms.keys():
		if not ready.has(id):manifest.forms.erase(id)
	var f:=FileAccess.open("res://runtime/ecology/ecology_battle_form_data.gd",FileAccess.WRITE)
	f.store_string("extends RefCounted\n## Native old XP Mega rules with validated SpriteCollab atlases.\nconst ROWS="+JSON.stringify(ready)+"\n")
	f.close()
	f=FileAccess.open("res://runtime/ecology/data/special_form_assets.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(manifest,"  "));f.close()
	print("MEGA_ATLASES ",ready.size());quit()

