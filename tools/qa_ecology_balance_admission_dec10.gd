extends "res://tools/qa_habitat_owner_dec09.gd"
const G=preload("res://runtime/ecology/ecology_kanto_region_generation.gd")
func run():
	var w:=S.create_at_epoch("8,5",60*96)
	if w==null:quit(2);return
	config(w,true)
	var small:Dictionary={"species_id":"CLEFAIRY","size_value":0.5}
	var large:Dictionary={"species_id":"MANKEY","size_value":0.5}
	var small_cap:=G.fruit_meal_limit(w,small)
	var big_cap:=G.fruit_meal_limit(w,large)
	var units:Dictionary={"COBABERRY":1.0}
	ck(big_cap>small_cap and G.fruit_energy(w,units,small_cap)==small_cap,"indivisible high-energy berry limited to a real meal")
	var old_small:=G.capacity_report(w,"CLEFAIRY")
	var old_big:=G.capacity_report(w,"MANKEY")
	var cap:=minf(small_cap,big_cap)
	for a in G.resident_records(w):
		if a.alive and not w.Trainer.contained(a) and G.land_food_mask(w,a)>0 and G.land_daily_energy(w,a)>0:
			cap=minf(cap,G.fruit_meal_limit(w,a))
	var src:=G.capacity_sources(w)
	ck(is_equal_approx(old_small.land_supply[4],G.fruit_energy(w,src.fruit_units,cap)) and is_equal_approx(old_big.land_supply[4],old_small.land_supply[4]),"candidate body cannot inflate shared fruit stock value")
	ck(old_small.shared_food_deficit_after>=old_small.shared_food_deficit_before and old_big.shared_food_deficit_after>=old_big.shared_food_deficit_before,"admission adds demand on the same finite stock")
	var patch:Dictionary={}
	for r in w.resources.values():
		if r.kind=="grass" and r.stock>20 and r.environment.health>=15:
			patch=r;break
	ck(not patch.is_empty(),"real stocked grass fixture")
	if not patch.is_empty():
		var h:float=patch.environment.health
		var pre:=G.capacity_sources(w)
		patch.environment.health=14.0
		var post:=G.capacity_sources(w)
		ck(float(pre.land[1])-float(post.land[1])>=float(patch.stock)*2.0/G.RESERVE_DAYS-0.00001,"inedible grass cannot authorize new births")
		patch.environment.health=h
		ck(G.capacity_sources(w).land==pre.land,"health restoration restores only forecast, no resource credit")
	Owner.admit(w)
	var s:=Owner.ledger_state(w);var idx:=Owner.event_index(w,s);var chosen:Dictionary={};var group:=""
	for uid in w.habitat_records:
		var a:Dictionary=w.habitat_records[uid]
		if not a.alive or a.is_egg or a.has("underground") or a.attached!="" or w.Profiles.bird(a) or w.Profiles.aquatic_resident(a):continue
		if w.Climate.active(w,a,w.minute+20):continue
		var k:String=w.habitat_member_keys[uid]
		if not Owner.supply_order(s,idx.groups[k],idx,a).is_empty():
			chosen=a;group=k;break
	ck(not chosen.is_empty(),"real dormant nonbird with funded food during rest window")
	if not chosen.is_empty():
		var uid:String=chosen.uid
		chosen.hunger=35.0;chosen.thirst=0.0;chosen.energy=95.0
		ck(w.Climate.rest_window(w,chosen,w.minute+20),"moderate hunger is below emergency threshold")
		for i in range(4):w.tick()
		var meals:Array=w.recent_events("remote_cohort_meal").filter(func(e):return e.uid==uid and e.data.amount>0)
		ck(not meals.is_empty() and chosen.hunger<35.0,"resting actor eats before reaching crisis")
		ck(not w.recent_events("breeding_attempt").any(func(e):return e.uid==uid and e.minute==w.minute),"rest-only intake grants no elective breeding time")
		ck(S.restore_native("8,5",JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"real changed habitat snapshot restores")
	print("BALANCE_ADMISSION_QA ",JSON.stringify({"checks":checks,"fails":fails,"small_cap":small_cap,"large_cap":big_cap,"shared_fruit":old_small.land_supply[4],"rest_uid":chosen.get("uid","")}))
	quit(0 if fails.is_empty() else 1)
