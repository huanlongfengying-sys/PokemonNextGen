extends "res://tools/qa_partner_growth_dec13.gd"
func variant()->String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--case="):return arg.trim_prefix("--case=")
	return "0958"
func nutrition_case()->void:
	var w:=fresh();var a:=make(w,point(w),"ABRA","INNERFOCUS","TELEPORT")
	if a.is_empty():check(false,"nutrition placement");return
	a.size_value=0.00814739428460598;a.hunger=31.938
	var before:int=a.exp;var level:int=a.level;var hunger:float=a.hunger
	check(w.Entities.Berries.nutrition(w,a,("ORANBERRY" if variant() in ["0955","0956"] else "MAGOBERRY"),1),"controlled physical nutrition receipt")
	var gain:int=a.exp-before;var retained:float=hunger-a.hunger
	print("NUTRITION_ALLOCATION ",JSON.stringify({"retained":retained,"gain":gain,"level_before":level,"level_after":a.level}))
	check(gain<=ceili(retained*3.2) and gain>0,"growth bounded by absorbed daily nutrition")
	check(clone(w)!=null,"nutrition save roundtrip")
func skin_case()->void:
	var w:=fresh();var mode:=variant()
	if mode!="0955":w.minute=720 if mode=="0956" else 60
	var p:=point(w)
	var species:String={"0955":"SQUIRTLE","0956":"SQUIRTLE","0957":"PSYDUCK"}.get(mode,"SLOWPOKE")
	var ability:String={"SQUIRTLE":"TORRENT","PSYDUCK":"DAMP","SLOWPOKE":"OBLIVIOUS"}[species]
	var a:=make(w,p,species,ability,"WATERGUN")
	var b:=make(w,p+Vector2i.RIGHT*2,"PARAS","DRYSKIN","SCRATCH")
	if a.is_empty() or b.is_empty():check(false,"dry skin placement");return
	var P=RT.Program
	var recipe:=P.compile({"carrier":"line","mix":{"WATER":100},"payload":[{"kind":"damage","share":100}]})
	check(not recipe.is_empty() and P.configure(w,a,recipe),"legal water carrier")
	print("SKIN_ADMISSION ",Combat.eligible(w,a)," ",Combat.eligible(w,b)," ",w.Climate.phase(a)," ",w.Climate.phase(b)," ",w.Realtime.native_ready(a)," ",w.Realtime.native_ready(b))
	var s:=duel(w,a,b)
	if s.is_empty():check(false,"dry skin battle");return
	RT.Command.bind_direct(w,b.uid)
	b.hp=maxi(1, floori(Vitals.maximum(b)*0.5));b.hp_residual=0.0
	var old:float=b.hp
	var d:=contact(w,s,a)
	var e:Array=w.recent_events("ability_element_heal")
	print("DRY_SKIN_CONTACT ",JSON.stringify({"receipt":d,"heals":e,"before":old,"after":b.hp}))
	check(not d.is_empty() and d.damage==0 and b.hp>old and e.size()==1,"actual water contact heals exactly once")
	check(not d.is_empty() and Stamina.valid_cost(d,d.move),"native energy payment")
	check(clone(w)!=null,"ability contact save roundtrip")
func run()->void:
	nutrition_case();skin_case()
	print("ALLOCATION_RESULT ",checks," failures=",failures)
	quit(0 if failures.is_empty() else 1)
