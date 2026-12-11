extends Node2D
## Presentation of documented influence, not a territorial claim or a simulation owner.
var cells:Array[Rect2]=[]
var signature:String=""
func update_selection(w,uid:String,cave:String="")->void:
	var a:Dictionary=w.animals.get(uid,{})
	var d:Dictionary=a.get("strategic_self",{})
	var key:String=""
	if not d.is_empty() and w.Tribes.Strategy.venue(a)==cave and w.Tribes.Strategy.influence(w,a).active:
		key=str([uid,w.minute,d,w.Tribes.Strategy.location(w,a),cave,w.caves.get(cave,{}).get("tiles",{}).size() if cave!="" else 0])
	if key==signature:return
	signature=key;cells.clear()
	if key!="":
		var sectors:Dictionary={}
		for row in d.rivals.values():
			if not row.won or w.minute-int(row.minute)>w.Tribes.Strategy.MEMORY_DAYS*1440:continue
			var q:Vector2i=w.pos(row.cell)
			sectors[Vector2i(floori(q.x/6.0),floori(q.y/6.0))]=true
		for sector in sectors:
			var area:=Rect2i(sector*6,Vector2i(6,6))
			if cave=="":
				area=area.intersection(Rect2i(0,0,w.map_width,w.map_height))
				if area.has_area():cells.append(Rect2(Vector2(area.position)*32.0,Vector2(area.size)*32.0))
			elif w.caves.has(cave):
				var c:Dictionary=w.caves[cave]
				for y in range(area.position.y,area.end.y):
					for x in range(area.position.x,area.end.x):
						if c.tiles.has(w.Caves.key(Vector2i(x,y))):cells.append(Rect2(x*32.0,y*32.0,32.0,32.0))
	queue_redraw()
func _draw()->void:
	for rect in cells:
		draw_rect(rect,Color(1.0,0.76,0.18,0.13))
		draw_rect(rect,Color(1.0,0.81,0.30,0.68),false,1.5)
