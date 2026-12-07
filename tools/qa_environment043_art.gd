extends "res://tools/qa_environment039.gd"
func _initialize()->void:
	var w:=world()
	var data:="res://runtime/ecology/data/"
	var manifest:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(data+"environment043_manifest.json"))
	var good:=true; var unique:Dictionary={}
	for id in manifest:
		var path:=data+str(id)+".png"
		var im:=Image.load_from_file(path)
		if im==null or im.is_empty() or im.get_width()!=int(manifest[id].width) or im.get_height()!=int(manifest[id].height) or FileAccess.get_sha256(path).to_upper()!=str(manifest[id].sha256).to_upper():
			good=false
		else: unique[id]=im.get_size()
	check(good and unique.size()==manifest.size(),"all sourced art dimensions and SHA256 match")
	var t:Dictionary={}
	var shrub:Dictionary={}
	for r in w.resources.values():
		if r.kind=="tree" and r.occupants.is_empty() and t.is_empty(): t=r
		if r.kind=="shrub" and shrub.is_empty(): shrub=r
	t.environment.art_revision=2
	var old:Vector3=w.SpatialMotion.branch_position(w,t,0)
	var old_art:=E.art(t)
	var a:Dictionary=w.animals.values()[0]
	w.detach(a); a.cell=w.xy(w.available_cells(t,false)[0]); a.attached=t.id; a.branch_slot=0; t.occupants.append(a.uid)
	w.minute=1440; E.hourly(w)
	check(t.environment.art_revision==2 and E.art(t)==old_art and w.SpatialMotion.branch_position(w,t,0)==old,"occupied revision2 canopy stays stable")
	w.detach(a); w.minute=2880; E.hourly(w)
	check(t.environment.art_revision==3 and E.art(t).begins_with("env3_"),"vacant tree upgrades to sourced revision3")
	shrub.environment.health=100.0; shrub.environment.size=1.4; shrub.environment.age=1440; shrub.environment.variant=0
	shrub.environment.products.fruit=0
	var empty:=E.art(shrub)
	shrub.environment.products.fruit=1
	var few:=E.art(shrub)
	shrub.environment.products.fruit=7
	var full:=E.art(shrub)
	check(empty=="env3_shrub" and few=="env3_bush_blueberry_1" and full=="env3_bush_blueberry_3","fruit stock selects actual visual abundance")
	shrub.environment.variant=1
	check(E.art(shrub)=="env3_bush_strawberry_3","red fruit species keeps distinct native art")
	var alpha_ok:=true
	for id in ["env3_young_oak","env3_young_pine","env3_oak","env3_ancient_oak","env3_broadleaf","env3_pine","env3_bush_blueberry_3","env3_bush_strawberry_3","env3_flower","env3_flower_alt"]:
		var im:=Image.load_from_file(data+id+".png")
		if im==null or im.is_empty(): alpha_ok=false; continue
		var clear:=0; var opaque:=0
		for y in range(im.get_height()):
			for x in range(im.get_width()):
				var v:=im.get_pixel(x,y).a
				if v<=0.01: clear+=1
				elif v>=0.99: opaque+=1
		if clear==0 or opaque==0: alpha_ok=false
	check(alpha_ok,"native transparency retained without baked ground")
	print("ENV043_ART ",checks," failed=",failed)
	quit(1 if failed else 0)
