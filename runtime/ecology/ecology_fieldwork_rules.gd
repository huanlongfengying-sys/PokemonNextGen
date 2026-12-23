extends RefCounted
# One source of truth for organic growth. Receipts are data, not commands.
# Ownership is checked at emission; no mutable actor lookup at settlement.
const RECEIPTS={
	"trainer_contact":{"topic":"scout","owner":"trainer","token":"uid"},
	"wild_offering_accepted":{"topic":"bond","owner":"owner","token":"uid"},
	"trainer_joined":{"topic":"bond","owner":"trainer","token":"uid","repute":"voluntary"},
	"trainer_trade":{"topic":"trade","owner":"uid","token":"actor"},
	"human_task_receipt":{"topic":"bond","owner":"hero","token":"#feeding","task":"social:feed"},
	"cave_entered":{"topic":"den","owner":"hero","token":"cave","region":true,"suffix":"|entered"},
	"experience_gained":{"topic":"command","owner":"party","token":"proof","region":true},
	"berry_picked_up":{"topic":"camp","owner":"uid","token":"resource","region":true},
	"player_material_collected":{"topic":"camp","owner":"owner","token":"resource","region":true},
	"player_crop_tended":{"topic":"camp","owner":"owner","token":"resource","region":true},
	"player_crafted":{"topic":"camp","owner":"owner","token":"item","region":true},
	"player_built":{"topic":"camp","owner":"owner","token":"item","region":true},
}
static func receipt(w,e:Dictionary,trainer:String,hero:String)->Dictionary:
	if hero=="" or not w.animals.has(hero) or not RECEIPTS.has(e.kind):return {}
	var rule:Dictionary=RECEIPTS[e.kind];var d:Dictionary=e.data
	match rule.owner:
		"uid":
			if e.uid!=trainer:return {}
		"hero":
			if e.uid!=hero:return {}
		"party":
			if e.uid!=hero and w.animals.get(e.uid,{}).get("trainer_id","")!=trainer:return {}
		_:
			if d.get(rule.owner,"")!=trainer:return {}
	if rule.has("task") and (not d.get("ok",false) or d.get("task","")!=rule.task):return {}
	var token:String
	match rule.token:
		"uid":token=e.uid
		"proof":
			if d.get("reason","") not in ["battle_victory","battle_practice","escape"]:return {}
			var proof:Dictionary=d.get("proof",{})
			token=str(proof.get("session",proof.get("enemy","escape")))
		_:
			token=rule.token.substr(1) if rule.token.begins_with("#") else str(d.get(rule.token,""))
	if token=="":return {}
	if rule.get("region",false):token=str(w.get_meta("region_id","local"))+"|"+token
	token+=rule.get("suffix","")
	return {"kind":rule.topic,"token":token,"rep":int(d.get(rule.get("repute",""),false)),"minute":e.minute}
