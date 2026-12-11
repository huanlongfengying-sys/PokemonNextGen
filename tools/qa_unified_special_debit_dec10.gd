extends "res://tools/qa_habitat_specialists_dec09.gd"

# Matching canonical input: same actual resource and actor, native and
# dormant transaction entry points. No artificial resource stock.
func run():
	var id:="8,3";var w:=S.create_at_epoch(id,0)
	if w==null:quit(2);return
	w.minute=w.Climate.storm_minute(w);w.AmbientTransport.storm(w)
	var a:Dictionary={};var node:=""
	for k in w.ambient_energy:
		if w.AmbientTransport.node_amount(w,k,"charge")<8:continue
		a=nearby(w,"MAGNEMITE",w.AmbientTransport.point(k),"GENDERLESS")
		if not a.is_empty():node=k;break
	ck(not a.is_empty(),"real storm source and charge eater")
	if not a.is_empty():
		condition(a)
		var s:Dictionary=w.snapshot();var l:=C.Ledger.new(s,id);l.load_identity()
		var b:Dictionary=s.animals[a.uid];var q:=w.AmbientTransport.point(node)
		var old:int=w.AmbientTransport.node_amount(w,node,"charge")
		var n:int=w.SpecialFood.ambient_debit(w,a,node)
		var r:=C.special_debit(s,l,b,{"kind":"ambient","id":node,"channel":"charge","source":q},w.pos(a.cell))
		ck(n>0 and r.get("amount",0)==n and w.AmbientTransport.node_amount(w,node,"charge")==old-8*n and w.ambient_energy==l.ambient_energy,"same finite ambient debit")
		ck(is_equal_approx(a.hunger,b.hunger) and a.energy_mastery==b.energy_mastery and w.totals.ambient_charge_sink==l.totals.ambient_charge_sink,"same hunger mastery and sink")
	w=S.create_at_epoch("7,5",720*96);id="7,5"
	if w==null:quit(2);return
	a={}
	for k in w.soil:
		var q:=C.Caves.point(k)
		if int(w.soil[k].fertility)<2 or int(w.soil[k].moisture)<2 or not w.walkable(q) or w.resources.get(w.resource_at(q),{}).get("kind","")=="tree":continue
		var uid:=w.spawn("EXEGGCUTE",q,"MALE",false,[],true)
		if uid!="":a=w.animals[uid];break
	ck(not a.is_empty(),"real rooted cluster with fertile soil")
	if not a.is_empty():
		condition(a);a.thirst=55.0
		var s:Dictionary=w.snapshot();var l:=C.Ledger.new(s,id);l.load_identity()
		var b:Dictionary=s.animals[a.uid];var k:String=w.key(w.pos(a.cell))
		var old:Dictionary=w.soil[k].duplicate(true)
		var near:bool=w.SpecialFood.root_light(w,a)
		var far:=C.root_intake(s,l,b,5)
		ck(near and far and w.soil[k].fertility==old.fertility-1 and w.soil[k].moisture==old.moisture-1 and w.soil[k]==l.soil[k],"same actual one-window root debit")
		ck(is_equal_approx(a.hunger,b.hunger) and is_equal_approx(a.thirst,b.thirst) and a.energy_mastery==b.energy_mastery,"same root nutrition hydration mastery")
		ck(S.restore_native(id,JSON.parse_string(JSON.stringify(s)))!=null,"dormant shared root transaction restores")
	print("UNIFIED_SPECIAL_DEBIT ",JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)
