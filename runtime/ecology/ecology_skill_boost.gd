extends RefCounted
## Scalar port of Pokemon Showdown sim/pokemon.ts getStat boost table
## and stage caps. MIT notice in third_party/SHOWDOWN_LICENSE.txt.
## Temporary derived stats only; never modifies base IV/EV or HP.
const TABLE=[1.0,1.5,2.0,2.5,3.0,3.5,4.0]
const Registry=preload("res://runtime/ecology/ecology_skill_registry.gd")
const MOVES=Registry.BOOSTS
const NATIVE=Registry.BOOST_TYPES
## Each non-native contribution redirects part of the original stage budget.
## This is a game design extension, not an upstream Pokemon effect.
const CHANNEL={"NORMAL":"ATTACK","FIRE":"ATTACK","WATER":"SPECIAL_DEFENSE","ELECTRIC":"SPEED","GRASS":"SPECIAL_DEFENSE","ICE":"DEFENSE","FIGHTING":"ATTACK","POISON":"SPECIAL_ATTACK","GROUND":"DEFENSE","FLYING":"SPEED","PSYCHIC":"SPECIAL_ATTACK","BUG":"DEFENSE","ROCK":"DEFENSE","GHOST":"SPECIAL_DEFENSE","DRAGON":"SPECIAL_ATTACK","DARK":"ATTACK","STEEL":"DEFENSE","FAIRY":"SPECIAL_DEFENSE"}
const DURATION=300
static func modified(stat:float,boost:float)->float:
	boost=clampf(boost,-6,6)
	var magnitude:=absf(boost); var lo:=floori(magnitude); var hi:=mini(6,lo+1)
	var factor:=lerpf(TABLE[lo],TABLE[hi],magnitude-lo)
	return maxf(1.0,floorf(stat*factor if boost>=0 else stat/factor))
static func distribution(move:String,mix:Dictionary)->Dictionary:
	var stages:Dictionary=MOVES.get(move,{})
	if stages.is_empty(): return {}
	var out:Dictionary={}; var sum:=0; var total_stages:=0
	for k in stages: total_stages+=int(stages[k])
	for t in mix:
		if not CHANNEL.has(t) or not (mix[t] is int or mix[t] is float) or not is_finite(float(mix[t])) or mix[t]<5 or mix[t]>100 or mix[t]!=int(mix[t]) or int(mix[t])%5!=0: return {}
		var share:=int(mix[t]); sum+=share
		if t==NATIVE[move]:
			for k in stages: out[k]=int(out.get(k,0))+share*int(stages[k])
		else:
			var channel:String=CHANNEL[t]
			out[channel]=int(out.get(channel,0))+share*total_stages
	return out if sum==100 else {}
static func effect(s:Dictionary,m:Dictionary,recipe:Dictionary,scale:int=10000,w=null)->Dictionary:
	if scale<1 or scale>10000: return {}
	var move:String=recipe.base
	if move=="GROWTH" and preload("res://runtime/ecology/ecology_skill_environment.gd").weather(s,w)!="sun":scale=int(scale/2)
	var stages:=scaled_distribution(move,recipe.mix,scale)
	if stages.is_empty(): return {}
	var old:Dictionary=m.get("body_boost",{})
	if int(old.get("until",0))>int(s.rt.ticks): return {}
	var result:Dictionary={"move":move,"stages":stages,"mix":recipe.mix.duplicate(),"until":int(s.rt.ticks)+DURATION}
	if scale!=10000: result.scale=scale
	m.body_boost=result.duplicate(true)
	return result
## Composite boost uses one native motor state and the existing stage
## formula; each constituent allocation has its own learned technique.
static func composite_state(components:Array,tick:int)->Dictionary:
	if components.size()<2 or components.size()>20: return {}
	var stages:Dictionary={}; var seen:Dictionary={}; var total:=0
	for c in components:
		if not c is Dictionary or c.size()!=3 or not MOVES.has(c.get("move")) or seen.has(c.move) or not c.get("mix") is Dictionary: return {}
		var scale:Variant=c.get("scale")
		if not (scale is int or scale is float) or not is_finite(float(scale)) or scale!=int(scale) or scale<0 or scale>10000: return {}
		total+=int(scale); seen[c.move]=true
		if distribution(c.move,c.mix).is_empty(): return {}
		var d:=scaled_distribution(c.move,c.mix,int(scale))
		for k in d:
			stages[k]=int(stages.get(k,0))+int(d[k])
	if total>10000 or stages.is_empty(): return {}
	return {"move":"COMPOSITE","components":components.duplicate(true),"stages":stages,"until":tick+DURATION}
static func composite(s:Dictionary,m:Dictionary,components:Array)->Dictionary:
	if active(s,m): return {}
	var result:=composite_state(components,int(s.rt.ticks))
	if not result.is_empty(): m.body_boost=result.duplicate(true)
	return result
static func scaled_distribution(move:String,mix:Dictionary,scale:int)->Dictionary:
	var out:=distribution(move,mix)
	for key in out.keys():
		out[key]=int(float(out[key])*scale/10000.0)
		if out[key]==0: out.erase(key)
	return out
static func active(s:Dictionary,m:Dictionary)->bool:
	return int(m.get("body_boost",{}).get("until",0))>int(s.rt.ticks)
static func stage(s:Dictionary,m:Dictionary,stat:String)->float:
	var p:Dictionary=m.get("body_boost",{})
	return (float(p.get("stages",{}).get(stat,0))+float(p.get("cleared",{}).get(stat,0)))/100.0 if active(s,m) else 0.0
static func valid(p:Variant,tick:int)->bool:
	if p is Dictionary and p.has("cleared"):
		if not preload("res://runtime/ecology/ecology_skill_secondary.gd").valid_mask(p,-1):return false
		p=p.duplicate(false);p.erase("cleared")
	if p is Dictionary and p.get("move")=="COMPOSITE":
		if p.size()!=4 or not p.get("components") is Array or not p.get("stages") is Dictionary or not (p.get("until") is int or p.get("until") is float) or not is_finite(float(p.until)) or p.until!=int(p.until) or p.until<DURATION or p.until>tick+DURATION: return false
		var expected:=composite_state(p.components,int(p.until)-DURATION)
		return not expected.is_empty() and JSON.stringify(JSON.parse_string(JSON.stringify(expected)),"",true)==JSON.stringify(JSON.parse_string(JSON.stringify(p)),"",true)
	if not p is Dictionary or p.size()!=(5 if p.has("scale") else 4) or not MOVES.has(p.get("move")) or not p.get("stages") is Dictionary or not p.get("mix") is Dictionary: return false
	if not (p.get("until") is int or p.get("until") is float) or p.until!=int(p.until) or p.until<1 or p.until>tick+DURATION: return false
	var scale:Variant=p.get("scale",10000)
	if not (scale is int or scale is float) or not is_finite(float(scale)) or scale!=int(scale) or scale<1 or scale>10000 or p.has("scale") and scale==10000: return false
	var expected:=scaled_distribution(p.move,p.mix,int(scale))
	if expected.is_empty(): return false
	if p.stages.size()!=expected.size(): return false
	for k in expected:
		if p.stages.get(k)!=expected[k]: return false
	return true
static func valid_active(duels:Dictionary,events:Array)->bool:
	for id in duels:
		var s:Dictionary=duels[id]
		if s.phase!="realtime": continue
		for uid in s.ids:
			var m:Dictionary=s.rt.motors[uid]
			var p:Dictionary=m.get("body_boost",{})
			var expected:Dictionary={}
			for e in events:
				if e.kind=="z_power_released" and e.uid==uid and e.data.get("session")==id and e.data.has("stage_reset"):
					var reset:Dictionary=e.data.stage_reset
					if reset.has("parts"):
						var replay:Dictionary=preload("res://runtime/ecology/ecology_skill_secondary.gd").reset_replay(reset,int(e.data.tick))
						if replay.is_empty():return false
						expected=replay.parts.get("body_boost",{})
					else:expected={}
					continue
				if e.kind not in ["battle_action","skill_area_contact"]:continue
				var d:Dictionary=e.data
				if d.get("session")!=id: continue
				if preload("res://runtime/ecology/ecology_skill_secondary.gd").resets(d,uid):expected={}
				if e.uid!=uid:continue
				if d.get("rt",{}).get("reason")=="boost" and d.rt.has("boost"): expected=d.rt.boost
				elif d.get("rt",{}).has("payload_fortify"): expected=d.rt.payload_fortify
			if int(expected.get("until",0))>int(s.rt.ticks) and expected!=p: return false
			if active(s,m) and p!=expected: return false
	return preload("res://runtime/ecology/ecology_skill_environment.gd").valid_active(duels,events)
