extends RefCounted
static func entries(w,cave:String)->Array:
	var out:Array=[]
	for a in w.animals.values():
		if not a.has("meat"): continue
		for i in range(a.meat.lots.size()):
			var lot:Dictionary=a.meat.lots[i]
			if lot.holder!="" or lot.g<=0 or (lot.anchor and (a.has("corpse_height") or a.attached!="")): continue
			var loc:Dictionary=w.Meat.lot_location(a,lot)
			if loc.cave!=cave: continue
			out.append({"id":a.uid+":"+str(i),"source":a,"lot":lot,"loc":loc})
	return out
static func sync(w,layer:Node2D,views:Dictionary,animator,cave:String,region:Rect2i)->void:
	var active:Dictionary={}
	for e in entries(w,cave):
		if not region.has_point(w.pos(e.loc.cell)): continue
		active[e.id]=true
		if not views.has(e.id) or not is_instance_valid(views[e.id]):
			var s:=Sprite2D.new(); s.texture=animator.texture("meat_raw")
			if s.texture==null: s.free(); continue
			s.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST; layer.add_child(s); views[e.id]=s
		var node:Sprite2D=views[e.id]
		node.position=Vector2(float(e.loc.point[0])+16.0,float(e.loc.point[1])+26.0)
		var size:=clampf(pow(float(e.lot.g)/1000.0,0.333)*15.0,8.0,36.0)
		node.scale=Vector2.ONE*size/maxf(1.0,maxf(node.texture.get_width(),node.texture.get_height()))
		var quality:float=w.Meat.freshness(w,e.source.meat)
		node.modulate=Color(0.62+0.38*quality,0.67+0.33*quality,0.48+0.52*quality)
		node.z_index=1
	for key in views.keys():
		if active.has(key): continue
		if is_instance_valid(views[key]): views[key].queue_free()
		views.erase(key)
static func describe_at(w,cave:String,at:Vector2i,radius:int=0)->String:
	var chosen:Dictionary={}; var best:=radius+1
	for e in entries(w,cave):
		var d:int=absi(at.x-int(e.loc.cell[0]))+absi(at.y-int(e.loc.cell[1]))
		if d<best: best=d; chosen=e
	return "" if chosen.is_empty() else w.Meat.description(w,chosen.source,chosen.lot)