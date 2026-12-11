extends RefCounted
## One presentation vocabulary. Original atlas, no per-species extra frames.
## Action recipes select timed primitives; only the model owns world motion.
const Profiles=preload("res://runtime/ecology/ecology_profiles.gd")
const GROUPS={
	"quiet":["rest","sleep","sunbathe","companion","branch_rest","pupa","pupa_rest","egg","tired","sad"],
	"gait":["crawl","climb","rock_climb","swim","water_dive","hover","race_run","seek_play","chase","play_crawl","leaf_carry","branch_step","shore_step","obstacle_step"],
	"wing":["fly","takeoff","land","race_fly","play_flight","aerial_show","formation_fly","glide","dive","pull_up","courtship"],
	"contact":["eat_meat","eat_seed","feed_chick","eat_leaf","drink","nectar","sniff","scent_check","leaf_push","leaf_pick","leaf_toss","leaf_balance","nest_deposit","leaf_pass","leaf_receive","nest_build","play_leaf","spin","silk_cast"],
	"attention":["observe","watch","flower_watch","pond_watch","dawn_watch","listen","pupa_sense","game_search","search_failed"],
	"social":["chat","greet","call","answer","dance","happy","game_found","mirror_bow","mirror_twist"],
	"care":["groom","bathe","play_water","splash","shake","stretch","wake","hide","hop","roll"],
	"reaction":["startle","flinch","pupa_react","hurt","game_ready","guard","knockdown","dead","corpse"],
	"attack":["lunge","bite","slash","fatal_hit","gust","throw"],
	"lifecycle":["hatch","emerge"],
	"rodent_detail":["burrow_dig","rodent_sniff","rodent_nibble","rodent_carry"],
	"bird_detail":["bank_turn","preen","dust_bath","beak_rub","chick_beg","alarm_call","nest_guard"]
}
static func group(action:String)->String:
	for key in GROUPS:
		if action in GROUPS[key]: return key
	return ""
static func pulse(t:float,start:float,end:float)->float:
	return pow(sin(clampf((t-start)/maxf(0.001,end-start),0,1)*PI),2.0)
static func hold(t:float,start:float,end:float,edge:float=0.12)->float:
	return smoothstep(start,start+edge,t)*(1.0-smoothstep(end-edge,end,t))
static func head(p:Dictionary,amount:float)->void:
	p.head_pitch=clampf(amount,-0.16,0.14)
static func settle(p:Dictionary,amount:float,breath:float=0.0)->void:
	p.scale=Vector2(1.0+amount*0.30,1.0-amount+breath)
static func expression(p:Dictionary,key:String,frame:int)->void:
	p.sequence=key; p.sequence_frame=frame
static func wing(p:Dictionary,t:float,cycles:float,bank:float=0.0)->void:
	p.frame=int(fposmod(t*cycles,1.0)*4.0)
	p.rotation=bank
static func pose(action:String,age:float,duration:float,a:Dictionary)->Dictionary:
	var t:=fposmod(maxf(age,0.0),duration)/duration
	var u:=sin(t*TAU); var arc:=pulse(t,0,1)
	var facing:Vector2={2:Vector2.DOWN,4:Vector2.LEFT,6:Vector2.RIGHT,8:Vector2.UP}.get(int(a.direction),Vector2.DOWN)
	var flying:=Profiles.airborne(a); var has_wings:=Profiles.flies(a)
	var fixed:bool=Profiles.get_profile(a).get("body","")=="fixed"
	var p:Dictionary={"position":Vector2.ZERO,"scale":Vector2.ONE,"rotation":0.0,"frame":0,"row":int(a.direction)/2-1,"height":-30.0 if flying else -20.0,"phase":"prepare" if t<0.18 else "execute" if t<0.72 else "finish","t":t,"sequence":"","sequence_frame":0,"head_pitch":0.0,"flex":0.0,"primitive":group(action)}
	match p.primitive:
		"rodent_detail":
			match action:
				"burrow_dig":
					var stroke:=pow(absf(sin(t*TAU*2.0)),2.0)
					settle(p,0.07*stroke); head(p,-0.13*stroke); p.frame=int(t*4)
				"rodent_sniff": head(p,0.06*sin(t*TAU*3.0)); p.rotation=0.025*u
				"rodent_nibble": head(p,-0.11-0.035*sin(t*TAU*3.0)); settle(p,0.018*arc)
				"rodent_carry": p.frame=int(t*4); head(p,-0.015)
		"bird_detail":
			match action:
				"bank_turn": wing(p,t,2.5,0.17*facing.x*arc)
				"preen": head(p,-0.14*arc); p.rotation=0.10*u; p.frame=int(t*4)
				"dust_bath": settle(p,0.08*arc); p.rotation=0.08*sin(t*TAU*3); wing(p,t,3.0,p.rotation)
				"beak_rub": head(p,-0.13*arc); p.rotation=0.035*sin(t*TAU*4)
				"chick_beg": head(p,0.14*absf(sin(t*TAU*3))); p.frame=1 if u>0 else 0
				"alarm_call": head(p,0.14*arc); expression(p,"question",2)
				"nest_guard": head(p,0.07*u); p.rotation=0.04*u
		"quiet":
			var breathing:=0.012*u
			match action:
				"rest": settle(p,0.0,breathing)
				"sleep": settle(p,0.12,breathing*0.5); head(p,-0.06); expression(p,"sleep",int(t*4))
				"sunbathe": settle(p,0.07,breathing); head(p,0.035)
				"companion": settle(p,0.04,breathing); expression(p,"heart",int(t*4))
				"branch_rest": settle(p,0.09,breathing); head(p,-0.025)
				"pupa": p.rotation=0.012*u
				"pupa_rest": expression(p,"sleep",int(t*4))
				"egg": pass # near-hatch motion comes from the actual stage age
				"tired": settle(p,0.16,breathing); head(p,-0.10)
				"sad": settle(p,0.07,breathing); head(p,-0.13*arc-0.02)
		"gait":
			# Ground frame phase is overwritten by actual distance in the renderer.
			if has_wings: wing(p,t,2.0,0.06*facing.x if action=="chase" else 0.0)
			else: p.frame=int(t*4)
			if action in ["swim","water_dive"]:
				head(p,0.04*u); settle(p,0.035*arc); p.rotation=0.035*u
			if action=="hover":
				# The actual motor owns z. Only an attitude change here.
				p.frame=0; p.rotation=0.035*u*facing.x; settle(p,0.012*arc)
		"wing":
			match action:
				"fly": wing(p,t,2.0)
				"takeoff": wing(p,t,3.0,-0.07*facing.x*arc); p.height=-20-10*smoothstep(0,1,t)
				"land": wing(p,t,2.0,0.06*facing.x*arc); p.height=-30+10*smoothstep(0,1,t)
				"race_fly": wing(p,t,3.0,0.09*facing.x)
				"play_flight": wing(p,t,2.0,0.09*u)
				"aerial_show": wing(p,t,3.0,0.12*u); expression(p,"music",4+int(t*4))
				"formation_fly": wing(p,t,2.0,0.035*u)
				"glide": p.frame=2; p.rotation=0.025*u; p.height=-42
				"dive": wing(p,t,1.0,0.12*arc*facing.x); p.height=-46+24*smoothstep(0,1,t)
				"pull_up": wing(p,t,3.0,-0.12*arc*facing.x); p.height=-22-24*smoothstep(0,1,t)
				"courtship":
					if has_wings: wing(p,t,2.0,0.10*u)
					else: settle(p,0.035*arc); p.rotation=0.055*u*facing.x
					head(p,0.06*arc); expression(p,"heart",int(t*4))
		"contact":
			var touch:=hold(t,0.12,0.85)
			match action:
				"eat_meat":
					var chew:=absf(sin(t*TAU*3.0))*touch
					head(p,-0.13*touch+0.045*chew)
					settle(p,0.025*chew)
				"eat_seed","feed_chick","eat_leaf": head(p,-0.045*touch-0.085*absf(sin(t*TAU*3))*touch); p.frame=1 if sin(t*TAU*3)>0 and touch>0 else 0
				"drink": head(p,-0.13*touch-0.025*absf(sin(t*TAU*2))*touch)
				"nectar":
					head(p,-0.065*touch)
					if has_wings: wing(p,t,1.0)
				"sniff","scent_check": head(p,0.065*pulse(t,0.1,0.48)+0.07*pulse(t,0.52,0.92)); p.rotation=0.04*u*facing.x
				"leaf_push": head(p,-0.13*touch); settle(p,0.05*touch)
				"leaf_pick": head(p,-0.14*pulse(t,0.05,0.48)+0.10*pulse(t,0.48,0.96))
				"leaf_toss": head(p,-0.09*pulse(t,0,0.40)+0.14*pulse(t,0.40,0.85)); p.rotation=-0.10*facing.x*arc
				"leaf_balance": head(p,0.07); p.rotation=0.055*u
				"nest_deposit": head(p,-0.12*touch)
				"leaf_pass": head(p,0.08*touch); p.rotation=-0.05*facing.x*touch
				"leaf_receive": head(p,0.10*pulse(t,0.1,0.55)-0.09*pulse(t,0.55,0.9))
				"nest_build":
					head(p,-0.10*absf(sin(t*TAU*2))*touch)
					if has_wings: wing(p,t,1.0)
				"play_leaf": head(p,-0.08*pulse(t,0,0.48)+0.11*pulse(t,0.48,1)); p.rotation=0.07*u*facing.x
				"spin": head(p,0.06*u); p.rotation=0.07*u*facing.x; p.flex=0.025*touch
				"silk_cast": head(p,0.14*pulse(t,0.18,0.74)); settle(p,0.045*pulse(t,0,0.3))
		"attention":
			match action:
				"observe","game_search": head(p,0.075*arc); p.rotation=0.06*u; expression(p,"question",2+int(t*2)%2)
				"search_failed":
					# Look around, then lower the head when no resource was found.
					# No fake walk or change to the world-owned position.
					var scan:=pulse(t,0.0,0.48)
					var disappointment:=pulse(t,0.48,1.0)
					head(p,0.075*scan-0.12*disappointment)
					p.rotation=0.045*sin(t*TAU*2)*scan
					settle(p,0.055*disappointment)
					if t<0.55: expression(p,"question",2+int(t*2)%2)
				"watch": head(p,0.045*arc)
				"flower_watch": head(p,0.045*pulse(t,0.1,0.7))
				"pond_watch": head(p,-0.075*hold(t,0.05,0.95))
				"dawn_watch": head(p,0.10*hold(t,0.1,0.95))
				"listen": p.rotation=0.045*arc; head(p,0.035*arc)
				"pupa_sense": p.rotation=0.035*arc; expression(p,"question",2+int(t*2)%2)
		"social":
			match action:
				"chat": head(p,0.07*absf(sin(t*TAU*2))*arc); expression(p,"heart",int(t*4))
				"greet": head(p,-0.10*pulse(t,0.12,0.8)); expression(p,"heart",int(t*4))
				"call": head(p,0.13*pulse(t,0.22,0.86)); settle(p,-0.035*pulse(t,0,0.24))
				"answer": head(p,0.12*(pulse(t,0.22,0.49)+pulse(t,0.50,0.86)))
				"dance":
					p.rotation=0.12*u; head(p,0.06*absf(u))
					if has_wings: wing(p,t,2.0,p.rotation)
				"happy","game_found": head(p,0.13*pulse(t,0.12,0.48)+0.08*pulse(t,0.52,0.9)); expression(p,"music",4+int(t*4))
				"mirror_bow": head(p,-0.14*arc); settle(p,0.06*arc)
				"mirror_twist": p.rotation=0.13*u
			if action=="dance": expression(p,"music",4+int(t*4))
		"care":
			match action:
				"groom":
					var curl:=hold(t,0.04,0.90); var rub:=sin(t*TAU*5.0)*hold(t,0.3,0.72,0.08)
					p.rotation=(-0.19*curl+0.045*rub)*(1 if facing.x<=0 else -1)
					head(p,-0.085*curl+0.04*rub); p.flex=0.045*curl
					if has_wings: wing(p,t,1.0,p.rotation)
					if t>0.65 and t<0.9: expression(p,"polish",6 if t<0.8 else 7)
				"bathe": settle(p,0.08*hold(t,0.1,0.95)); p.rotation=0.045*sin(t*TAU*3)*arc; head(p,-0.06*arc)
				"play_water": head(p,0.10*pulse(t,0.12,0.5)-0.08*pulse(t,0.5,0.8)); p.rotation=0.06*u
				"splash": head(p,-0.10*pulse(t,0.05,0.32)+0.12*pulse(t,0.32,0.75)); settle(p,0.045*pulse(t,0,0.32))
				"shake": p.rotation=0.085*sin(t*TAU*5)*arc
				"stretch": settle(p,-0.055*arc); head(p,0.10*arc)
				"wake": settle(p,0.12*(1.0-smoothstep(0,0.7,t))); head(p,0.09*pulse(t,0.35,0.95))
				"hide": settle(p,0.10*arc); head(p,-0.08*arc)
				"hop": settle(p,0.08*pulse(t,0,0.3)+0.07*pulse(t,0.7,1)); head(p,0.10*pulse(t,0.30,0.74))
				"roll": p.rotation=TAU*smoothstep(0.08,0.92,t); settle(p,0.06*arc)
		"reaction":
			match action:
				"startle","flinch":
					var reflex:=pulse(t,0,0.48 if action=="startle" else 0.65)
					head(p,-0.11*reflex); settle(p,0.08*reflex); p.rotation=-0.08*facing.x*reflex
					if action=="startle": expression(p,"question",2)
				"pupa_react": p.rotation=0.06*sin(t*TAU*2)*arc; expression(p,"question",int(t*2))
				"hurt":
					var shock:=pulse(t,0,0.66); settle(p,0.08*shock); head(p,-0.08*shock); p.rotation=-0.12*facing.x*shock; p.position.x=-3*shock
				"game_ready": settle(p,0.10*arc); head(p,-0.075*arc)
				"guard": settle(p,0.07*hold(t,0.04,0.96)); expression(p,"polish",6 if t<0.6 else 7)
				"knockdown","dead","corpse":
					var fall:=1.0 if action=="corpse" else smoothstep(0.0,0.32,t)
					p.rotation=(PI*0.28 if action=="knockdown" else PI*0.5)*fall
					settle(p,0.07*fall)
		"attack":
			var load:=pulse(t,0,0.25); var release:=pulse(t,0.22,0.84)
			settle(p,0.10*load-0.04*release); head(p,-0.08*load+0.12*release)
			if action=="throw":
				p.frame=0 if age<0.06 else 1 if age<0.18 else 2 if age<0.32 else 3
				p.position=facing*(2.0*release-load);p.rotation=facing.x*(0.08*release-0.06*load)
			elif action=="gust": wing(p,t,4.0,0.08*facing.x*release)
			elif action=="slash": p.rotation=0.18*facing.x*release; p.position=facing*3*release
			else: p.position=facing*4*release-facing*1.5*load
		"lifecycle":
			# Shell pieces and actual old/new atlas replacement are renderer-owned.
			var open:=smoothstep(0.25,0.75,t)
			p.scale=Vector2.ONE*(0.83+0.17*open); head(p,0.08*pulse(t,0.35,0.85))
			if action=="emerge": wing(p,t,1.0)
			expression(p,"polish",6 if t<0.5 else 7)
		_: settle(p,0.0,0.01*u)
	# A fixed body never takes an unsupported gait, spin or wing pose.
	if fixed and action not in ["hurt","knockdown","dead","corpse","emerge","hatch"]:
		p.frame=0; p.position=Vector2.ZERO; p.rotation=clampf(float(p.rotation),-0.07,0.07); p.head_pitch=0.0
	return p
