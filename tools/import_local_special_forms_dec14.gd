extends SceneTree
const ZIP="D:/PKSA-final/ecology_donors_20261203/Eclipse.zip"
const OUT="res://runtime/ecology/data/special_forms/"
const DATA="res://runtime/ecology/ecology_battle_form_data.gd"
const MANIFEST="res://runtime/ecology/data/special_form_assets.json"
func _initialize()->void:
	var zip:=ZIPReader.new()
	if zip.open(ZIP)!=OK:quit(1);return
	var intake:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/local_special_forms_intake_dec14.json"))
	var rows:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(DATA).split("const ROWS=")[1].strip_edges())
	var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	var added:=0
	for id in intake:
		if rows.has(id) and "--refresh" not in OS.get_cmdline_user_args():continue
		var row:Dictionary=intake[id]
		var converted:Dictionary={}
		for variant in ["normal","shiny"]:
			var sides:Array[Image]=[]
			for side in ["Front","Back"]:
				var source:Dictionary=row.assets[variant][side]
				var im:=Image.new()
				if im.load_png_from_buffer(zip.read_file(source.path))!=OK:break
				im.convert(Image.FORMAT_RGBA8)
				strip_matte(im)
				var bounds:=im.get_used_rect()
				if bounds.size.x<=2 or bounds.size.y<=2:break
				im=im.get_region(bounds)
				var ratio:=minf(1.0,minf(62.0/im.get_width(),62.0/im.get_height()))
				if ratio<1.0:im.resize(maxi(1,roundi(im.get_width()*ratio)),maxi(1,roundi(im.get_height()*ratio)),Image.INTERPOLATE_NEAREST)
				sides.append(im)
			if sides.size()!=2:break
			var left:Image=sides[0].duplicate();left.flip_x()
			var atlas:=Image.create_empty(256,256,false,Image.FORMAT_RGBA8)
			# Source contains authentic front/back battlers, not walk cycles.
			# Existing motion animator supplies translation; mirrored sides are explicit.
			var directions:Array[Image]=[sides[0],left,sides[0],sides[1]]
			for y in range(4):
				for x in range(4):
					var im:Image=directions[y]
					var at:=Vector2i(x*64+(64-im.get_width())/2,y*64+63-im.get_height())
					atlas.blit_rect(im,Rect2i(Vector2i.ZERO,im.get_size()),at)
			converted[variant]=atlas
		if converted.size()!=2:
			print("DECODE_REJECTED ",id);continue
		for variant in converted:
			var path:String=OUT+id+("_shiny" if variant=="shiny" else "")+".png"
			if converted[variant].save_png(path)!=OK:quit(2);return
			row.assets[variant].output=path
		rows[id]=row.row
		manifest.forms[id]={"source_archive":ZIP,"source_archive_sha256":"9d6269e89ad481ed4bac52e6a34ddb380f71247fea952d01da694bf50a9b293f","conversion":"original front/back static battler images, edge-connected white matte removed where present, mirrored side, no authored walk frames; local private project donor, distribution rights not verified","assets":row.assets}
		added+=1
		print("LOCAL_FORM_READY ",id)
	zip.close()
	var f:=FileAccess.open(DATA,FileAccess.WRITE)
	f.store_string("extends RefCounted\n## Native XP battle forms and retained source atlases.\nconst ROWS="+JSON.stringify(rows)+"\n");f.close()
	f=FileAccess.open(MANIFEST,FileAccess.WRITE);f.store_string(JSON.stringify(manifest,"  "));f.close()
	print("LOCAL_FORMS_ADDED ",added);quit(0 if added>0 else 1)


# Some donor PNGs use a flat white matte. Remove only edge-connected
# near-white pixels; preserve enclosed white markings, no art synthesis.
func strip_matte(im:Image)->void:
	var w:=im.get_width();var h:=im.get_height()
	var queue:Array[Vector2i]=[]
	var seen:Dictionary={}
	for x in range(w):
		queue.append(Vector2i(x,0));queue.append(Vector2i(x,h-1))
	for y in range(h):
		queue.append(Vector2i(0,y));queue.append(Vector2i(w-1,y))
	var i:=0
	while i<queue.size():
		var p:Vector2i=queue[i];i+=1
		if p.x<0 or p.y<0 or p.x>=w or p.y>=h or seen.has(p):continue
		seen[p]=true
		var c:=im.get_pixelv(p)
		if c.a>0.01 and minf(c.r,minf(c.g,c.b))<0.97:continue
		if c.a>0.01:im.set_pixelv(p,Color(0,0,0,0))
		for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:queue.append(p+d)
