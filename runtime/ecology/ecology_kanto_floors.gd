extends RefCounted
## Generic indoor storeys use the existing connected local-space graph,
## native actor, movement, snapshot and map publication. No new clock.
const KEY="kanto_towers_v1"
const MAP_BASE=291000
# Compact new generation; historical saves retain their original topology.
const COUNTS={"silph":2,"department_store":1,"pokemon_tower":2,"indigo":2,"oak_lab":1,"bill_lab":1,"power_plant":1,"cinnabar_lab":1,"ss_anne":1}
const HISTORICAL_COUNTS={"silph":11,"department_store":6,"pokemon_tower":7,"indigo":3,"oak_lab":2,"bill_lab":2,"power_plant":2,"cinnabar_lab":2,"ss_anne":2}
const STAIR="ECO_BUILD_PUBLIC_STAIR"
const ART=["floor","stone_floor","brick_floor","steel_floor","mat","shelf","cabinet","table","chair","bench","bed","stairs","window","column","pc","pokemon_pc","training_target","lamp","sign","pokemon_healer"]
static func map_id(id:String)->int:
 if not id.begins_with("interior:"):return -1
 var n:=id.trim_prefix("interior:")
 if not n.is_valid_int() or int(n)<0 or int(n)>=96 or id!="interior:%02d"%int(n):return -1
 return MAP_BASE+int(n)
static func id_for(n:int)->String:return "interior:%02d"%n
static func name_of(c:Dictionary)->String:
 var t:Dictionary=c.get("interior",{})
 return "%s · %dF · %s"%[t.get("name","建筑"),t.get("level",2),t.get("purpose","大厅")]
static func purpose(mark:String,level:int)->String:
 var uses:Dictionary={"silph":["接待大厅","研发实验室","电子部","设备部","技术资料室","测试中心","办公区","通信部","设计部","会议厅","顶层办公室"],"department_store":["入口","训练用品","道具展区","家居用品","休息区","观景厅"],"pokemon_tower":["入口","纪念大厅","纪念廊","纪念廊","静思厅","纪念堂","顶层纪念堂"],"indigo":["接待","训练大厅","冠军大厅"]}
 var rows:Array=uses.get(mark,["大厅","工作厅"])
 return rows[mini(level-1,rows.size()-1)]
static func floor_art(mark:String,level:int)->String:
 return "steel_floor" if mark in ["silph","power_plant"] else "brick_floor" if mark=="pokemon_tower" else "floor" if mark in ["oak_lab","bill_lab","ss_anne"] else "stone_floor"
static func make(w,mark:String,label_:String,level:int,count:int,anchor:Vector2i,size:Vector2i,id:String,previous:String,next:String)->Dictionary:
 var C=w.Caves
 var down:=Vector2i(2,size.y-3);var up:=Vector2i(size.x-3,2)
 var c:Dictionary={"id":id,"kind":"interior","size":[size.x,size.y],"tiles":{},"portals":[{"surface":w.xy(anchor),"inside":w.xy(down),"width":96,"open":true}],"owner":"","cache":[],"excavated":0,"created":w.minute,"last_used":w.minute,"dig":{}}
 var decor:Dictionary={}
 # Alternating service/meeting alcoves, leaving at least a three-cell
 # main corridor. Furniture occupies real non-walkable cells.
 for y in range(2,size.y-2):
  for x in range(2,size.x-2):
   var p:=Vector2i(x,y)
   var item:=""
   if p!=down and p!=up and y%3==0 and (x==3 or x==size.x-4):
    var choices:Array=["shelf","table","chair","cabinet"] if mark=="department_store" else ["column","bench","sign"] if mark=="pokemon_tower" else ["table","cabinet","chair","pc"]
    item=choices[posmod(x+y+level,choices.size())]
    if item=="pc":item="pokemon_pc"
   if item!="":decor[C.key(p)]=item
   else:C.carve(c,p,"hall",96)
 c.interior={"mark":mark,"name":label_,"level":level,"count":count,"down":w.xy(down),"up":w.xy(up),"previous":previous,"next":next,"floor_art":floor_art(mark,level),"purpose":purpose(mark,level),"decor":decor}
 return c
static func install(w,row:Dictionary)->void:
 var mark:String=row.landmark
 var count:int=COUNTS.get(mark,1)
 if count<2:return
 var B=w.Entities.Buildings
 var r:=Rect2i(row.rect[0],row.rect[1],row.rect[2],row.rect[3])
 var d:Vector2i=w.pos(row.entry)-w.pos(row.front)
 var axis:=Vector2i(-d.y,d.x)
 var anchor:=r.get_center()+axis
 if not B.layer_at(w,anchor,2).is_empty():anchor=r.get_center()
 if not B.layer_at(w,anchor,2).is_empty():return
 var rid:String=B.placement_id(w,anchor,STAIR)
 w.add_resource(rid,"structure",anchor,1);w.resources[rid].erase("environment")
 w.resources[rid].building=B.initial_state(STAIR,w.minute,"trainer:public_works")
 if not w.totals.has(KEY):w.totals[KEY]={}
 var ids:Array=[]
 var cursor:=0
 for level in range(2,count+1):
  while w.caves.has(id_for(cursor)):cursor+=1
  ids.append(id_for(cursor));cursor+=1
 var size:=Vector2i(r.size.x+2,r.size.y+2)
 var label_:String=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd").Layout.LANDMARKS[mark].label
 for i in range(ids.size()):
  var id:String=ids[i]
  w.caves[id]=make(w,mark,label_,i+2,count,anchor,size,id,ids[i-1] if i>0 else "",ids[i+1] if i+1<ids.size() else "")
 w.totals[KEY][mark]={"rect":row.rect.duplicate(),"anchor":w.xy(anchor),"ids":ids,"count":count}
 row.storeys=count
 for y in range(r.position.y,r.end.y):
  for x in range(r.position.x,r.end.x):
   var p:=Vector2i(x,y)
   for layer in [0,2]:
    var b:Dictionary=B.layer_at(w,p,layer)
    if not b.is_empty() and (layer==0 or B.TYPES[B.type_of(b)].get("boundary",false)):
     b.building.tower=mark
static func invalid_floor(w,c:Dictionary,reason:String)->bool:
 if "--restore-diagnostics" in OS.get_cmdline_user_args():print("FLOOR_RESTORE_REJECT ",w.get_meta("region_id","local")," ",c.id," ",c.get("interior",{}).get("mark","")," ",reason)
 return false
static func valid_floor(w,c:Dictionary,cs:Dictionary,totals:Dictionary)->bool:
 var t:Variant=c.get("interior")
 if not t is Dictionary or map_id(c.id)<0:return invalid_floor(w,c,"2")
 var mark:String=t.get("mark","")
 var tower:Dictionary=totals.get(KEY,{}).get(mark,{})
 if tower.is_empty() or not tower.get("ids") is Array or not c.id in tower.ids:return invalid_floor(w,c,"5")
 var level:int=tower.ids.find(c.id)+2
 # JSON numeric values may be floats. Verify integrality before using
 # integer table membership (Array.has is type-sensitive in GDScript).
 if not w.Caves.integral(t.get("level")) or not w.Caves.integral(t.get("count")) or not w.Caves.integral(tower.get("count")):return invalid_floor(w,c,"floor_numeric")
 if int(t.level)!=level or int(t.count) not in [int(COUNTS.get(mark,0)),int(HISTORICAL_COUNTS.get(mark,0))] or int(tower.count)!=int(t.count) or tower.ids.size()!=int(t.count)-1:return invalid_floor(w,c,"floor_count")
 if t.get("previous")!=(tower.ids[level-3] if level>2 else "") or t.get("next")!=(tower.ids[level-1] if level<int(t.count) else ""):return invalid_floor(w,c,"8")
 if tower.ids.any(func(id):return not cs.has(id) or cs[id].get("kind")!="interior"):return invalid_floor(w,c,"9")
 if c.portals.size()!=1 or c.portals[0].surface!=tower.get("anchor",[]) or c.portals[0].inside!=t.get("down",[]):return invalid_floor(w,c,"10")
 if not w.Caves.coord(t.get("up")) or not w.Caves.coord(t.get("down")) or not c.tiles.has(w.key(w.pos(t.up))) or not c.tiles.has(w.key(w.pos(t.down))):return invalid_floor(w,c,"11")
 if not t.get("floor_art") in ART or not t.get("decor") is Dictionary:return invalid_floor(w,c,"12")
 for k in t.decor:
  if not k is String or not t.decor[k] in ART or c.tiles.has(k) or not w.Caves.inside(c,w.Caves.point(k)):return invalid_floor(w,c,"14")
 return true
static func height_for(w,r:Dictionary)->int:
 var mark:String=r.building.get("tower","")
 if mark=="":return 0
 var t:Dictionary=w.totals.get(KEY,{}).get(mark,{})
 if t.is_empty():return 0
 var box:=Rect2i(t.rect[0],t.rect[1],t.rect[2],t.rect[3])
 if box.grow(-1).has_point(w.player_obstacle):return 0
 return maxi(0,int(t.count)-1)
static func transition(w,a:Dictionary)->bool:
 if not a.get("player_avatar",false) or not a.has("underground") or not a.alive or a.hp<=0 or w.duel_of(a.uid)!="":return false
 var u:Dictionary=a.underground
 if u.has("motion") or u.has("point_goal") or u.has("local_point"):return false
 var c:Dictionary=w.caves[u.cave]
 if c.kind!="interior":return false
 var t:Dictionary=c.interior
 var here:Vector2i=w.pos(u.cell)
 var up:bool=here==w.pos(t.up)
 var down:bool=here==w.pos(t.down)
 if not up and not down:return false
 var target:String=t.next if up else t.previous
 if target=="" or not w.caves.has(target):return false
 var n:Dictionary=w.caves[target]
 var at:Vector2i=w.pos(n.interior.down if up else n.interior.up)
 if not w.Caves.fits(n,at,w.Caves.required_width(a)) or w.Caves.occupied(w,target,at,a.uid):return false
 u.cave=target;u.cell=w.xy(at);u.entry=0
 a.activity="idle";n.last_used=w.minute
 w.Profiles.Size.pay_energy(a,maxf(0.0,float(a.energy)-0.5))
 w.event("building_floor_changed",a.uid,{"mark":t.mark,"from":t.level,"to":n.interior.level})
 return true
