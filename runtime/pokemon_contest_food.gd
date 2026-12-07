class_name NextGenPokemonContestFood
extends RefCounted
## Source: DMHopeDB3Items.install_blocks. Only explicit recipes, no random food grants.
const FLAVORS := {"RED":["cool",[1,2,3,4],[5,10,15,20]],"BLUE":["beauty",[15,16,17,19],[3,8,13,24]],"PINK":["cute",[10,11,13,14],[2,7,17,22]],"GREEN":["smart",[20,21,22,23],[4,9,14,19]],"YELLOW":["tough",[5,7,8,9],[1,11,16,21]]}
const MIXED := {"PURPLE":["RED","cute"],"INDIGO":["BLUE","smart"],"BROWN":["PINK","tough"],"LITEBLUE":["GREEN","cool"],"OLIVE":["YELLOW","beauty"]}
const GOLD := [["cool","cute","beauty"],["cool","smart","beauty"],["cool","tough","beauty"],["cool","cute","smart"],["cool","tough","cute"],["cool","tough","smart"],["beauty","cute","smart"],["beauty","tough","cute"],["beauty","tough","smart"],["cute","tough","smart"]]
const ALL := ["cool","beauty","cute","smart","tough"]
const IDS := ["REDPOKEBLOCK1","REDPOKEBLOCK2","REDPOKEBLOCK3","BLUEPOKEBLOCK1","BLUEPOKEBLOCK2","BLUEPOKEBLOCK3","PINKPOKEBLOCK1","PINKPOKEBLOCK2","PINKPOKEBLOCK3","GREENPOKEBLOCK1","GREENPOKEBLOCK2","GREENPOKEBLOCK3","YELLOWPOKEBLOCK1","YELLOWPOKEBLOCK2","YELLOWPOKEBLOCK3","PURPLEPOKEBLOCK1","PURPLEPOKEBLOCK2","PURPLEPOKEBLOCK3","INDIGOPOKEBLOCK1","INDIGOPOKEBLOCK2","INDIGOPOKEBLOCK3","BROWNPOKEBLOCK1","BROWNPOKEBLOCK2","BROWNPOKEBLOCK3","LITEBLUEPOKEBLOCK1","LITEBLUEPOKEBLOCK2","LITEBLUEPOKEBLOCK3","OLIVEPOKEBLOCK1","OLIVEPOKEBLOCK2","OLIVEPOKEBLOCK3","WHITEPOKEBLOCK","RADIOPOKEBLOCK","AZUREHEARTPOKEBLOCK","GOLDPOKEBLOCK1","GOLDPOKEBLOCK2","GOLDPOKEBLOCK3","GOLDPOKEBLOCK4","GOLDPOKEBLOCK5","GOLDPOKEBLOCK6","GOLDPOKEBLOCK7","GOLDPOKEBLOCK8","GOLDPOKEBLOCK9","GOLDPOKEBLOCK10","BLACKPOKEBLOCK"]

static func apply(id:String,p:NextGenPokemonIndividual) -> bool:
	if id not in IDS or p.state.is_egg or p.state.contest.sheen>=255: return false
	var stats:Array=[]; var gain:=10.0; var sheen:=8.5
	if id.begins_with("GOLDPOKEBLOCK"):
		stats=GOLD[int(id.trim_prefix("GOLDPOKEBLOCK"))-1]
	elif id in ["WHITEPOKEBLOCK","RADIOPOKEBLOCK","AZUREHEARTPOKEBLOCK","BLACKPOKEBLOCK"]:
		stats=ALL
		gain=float({"WHITEPOKEBLOCK":10,"RADIOPOKEBLOCK":15,"AZUREHEARTPOKEBLOCK":20,"BLACKPOKEBLOCK":3.5}[id])
	else:
		var parts:=id.split("POKEBLOCK"); var color:=str(parts[0]); var grade:=int(parts[1]); var base:=color
		if MIXED.has(color): base=str(MIXED[color][0])
		var rule:Array=FLAVORS[base]; stats=[rule[0]]
		if MIXED.has(color): stats.append(MIXED[color][1])
		var nature:=p.NATURES.find(str(p.state.nature))
		if nature in rule[1]: gain=10.0*grade; sheen=17.0
		elif nature in rule[2]: gain=[3.5,5.0,7.5][grade-1]; sheen=4.25
		else: gain=5.0*grade
	for stat in stats:
		if p.state.contest[stat]>=255: return false
	# Intentional repair of native PURPLE clamp typo: each stat clamps itself.
	for stat in stats: p.change_contest(str(stat),gain)
	p.change_contest("sheen",sheen)
	return true
