extends "res://tools/qa_environment049.gd"
const S=preload("res://runtime/ecology/ecology_spring_soil.gd")
func moisture(w:W)->int:
	var n:=0
	for soil in w.soil.values(): n+=int(soil.moisture)
	return n
func _initialize()->void:
	var a:=Vector2i(0,0); var b:=Vector2i(1,0); var c:=Vector2i(2,0); var far:=Vector2i(4,0)
	var levels:Dictionary={a:80,b:30,c:0,far:0}
	var delta:=S.spread(levels)
	check(delta.get(a)==-1 and delta.get(b,0)==0 and delta.get(c)==1 and not delta.has(far),"upstream deferred paired flow across existing neighbours only")
	check(levels[a]==80 and levels[b]==30 and levels[c]==0,"read-only donor step before commit")
	var w:=fixture()
	var spring:=first(w,"spring")
	var root:=w.pos(spring.cell)
	var soil:Dictionary=w.soil[w.key(root)]
	soil.moisture=10
	var old:int=spring.stock; var wet:=moisture(w); var previous:int=w.totals.get("spring_soil_draw",0)
	S.step(w)
	var draw:int=int(w.totals.get("spring_soil_draw",0))-previous
	check(draw>=1 and spring.stock==old-1 and moisture(w)==wet+4*draw,"actual spring stock funds local soil exactly")
	check(soil.moisture>10,"spring bed physically wets")
	check(audit(w) and clone(w)!=null,"spring depletion uses authoritative resource balance and reload")
	var reserved:int=spring.stock
	var loss:=reserved-S.RESERVE
	spring.stock-=loss; w.Entities.More.log_flow(w,"spring","used",loss)
	soil.moisture=10; S.step(w)
	check(spring.stock==S.RESERVE,"drinking reserve cannot be drained by irrigation")
	var before:int=w.totals.get("spring_soil_draw",0)
	var other:Dictionary={}
	for r in w.resources.values():
		if r.kind=="spring" and r.id!=spring.id: other=r; break
	if not other.is_empty():
		w.soil[w.key(w.pos(other.cell))].moisture=0
		w.minute+=60; E.hourly(w)
		check(int(w.totals.get("spring_soil_draw",0))>before,"real ecology hourly hook irrigates")
	else: check(false,"second spring exists")
	check(audit(w) and clone(w)!=null,"full hourly state remains valid")
	print("ENV051 ",checks," failed=",failed)
	quit(1 if failed else 0)
