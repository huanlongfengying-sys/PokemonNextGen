extends "res://tools/qa_ecology_realtime_tackle.gd"
const Partner=preload("res://runtime/ecology/ecology_partner.gd")
func run()->void:
	var w:=fixture();w.individual.load_kanto()
	var p:=point(w)
	var mother_id:=w.spawn("BULBASAUR",p,"FEMALE",false,[],true)
	var father_id:=w.spawn("BULBASAUR",p+Vector2i.RIGHT*2,"MALE",false,[],true)
	check(mother_id!="" and father_id!="","actual parents")
	if mother_id=="" or father_id=="":quit(1);return
	var mother:Dictionary=w.animals[mother_id];var father:Dictionary=w.animals[father_id]
	var row:Dictionary=w.individual.species(mother)
	var count_hidden:=0;var count_bad:=0;var total:=20000
	var begin:=Time.get_ticks_usec()
	for i in range(total):
		var id:="wild:caterpie:%06d"%i
		var roll:String=w.individual.wild_ability(row,id,i*7123+5)
		if roll in row.hidden_abilities:count_hidden+=1
		elif roll not in row.abilities:count_bad+=1
		if roll!=w.individual.wild_ability(row,id,i*7123+5):count_bad+=1
	check(count_bad==0 and count_hidden>=300 and count_hidden<=500,"20,000 deterministic founder draws use legal ability slots")
	print("RARITY_FOUNDER_DRAWS ",count_hidden,"/",total," us=",Time.get_ticks_usec()-begin)
	mother.ability="CHLOROPHYLL";father.ability="OVERGROW"
	mother.birth_aptitude={"learning":95,"energy":90,"reaction":85,"fertility":80}
	father.birth_aptitude=mother.birth_aptitude.duplicate(true)
	var hidden:=0;var learning:=0.0;var n:=300
	for i in range(n):
		var egg_id:=w.spawn("BULBASAUR",p,"FEMALE",true,[mother_id,father_id],true)
		if egg_id=="":check(false,"native egg creation "+str(i));break
		var egg:Dictionary=w.animals[egg_id]
		hidden+=int(egg.ability=="CHLOROPHYLL")
		learning+=float(egg.birth_aptitude.learning)
		w.animals.erase(egg_id)
	check(hidden>=135 and hidden<=220,"actual native inheritance favors hidden maternal ability")
	check(learning/float(n)>80.0,"actual offspring inherit parental learning aptitude")
	print("RARITY_INHERITED ",hidden,"/",n," learning_mean=",learning/float(n))
	quit(0 if failures.is_empty() else 1)
