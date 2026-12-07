extends SceneTree
const Vitals=preload("res://runtime/ecology/ecology_vitals.gd")
const Model=preload("res://runtime/ecology/caterpie_world.gd")
const Combat=preload("res://runtime/ecology/ecology_combat.gd")
var failures:Array[String]=[]
var checks:=0
func _initialize()->void: call_deferred("run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok: failures.append(label)
	print("PASS " if ok else "FAIL ",label)
func norm(v:Variant)->String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func fixture(species:String="CATERPIE")->Model:
	var w:=Model.new(); w.setup()
	for r in w.resources.values(): r.occupants.clear()
	w.animals.clear(); w.minute=420
	var at:=Vector2i(16,16)
	for y in range(10,22):
		for x in range(10,22):
			if w.walkable(Vector2i(x,y)) and w.walkable(Vector2i(x+1,y)): at=Vector2i(x,y); break
		if at!=Vector2i(16,16): break
	for p in [at,at+Vector2i.RIGHT]:
		var id:=w.spawn(species,p,"FEMALE")
		var a:Dictionary=w.animals[id]; a.activity="rest"; a.hunger=5; a.thirst=5; a.energy=98; a.entertainment=40; a.social=20; a.stress=0
		# Explicit fixture relationships, not a reward or a combat outcome.
		a.nature="JOLLY"
	var ids:=w.animals.keys(); ids.sort()
	for uid in ids:
		var a:Dictionary=w.animals[uid]; var b:Dictionary=w.animals[ids[1] if uid==ids[0] else ids[0]]
		a.relationships[b.uid]={"affinity":70,"trust":65,"contact_minutes":300,"last_contact":420}
	return w
func pp(a:Dictionary)->int:
	var n:=0
	for m in a.moves: n+=int(m.pp)
	return n
func run()->void:
	var w:=fixture(); var ids:=w.animals.keys(); ids.sort(); var a:Dictionary=w.animals[ids[0]]; var b:Dictionary=w.animals[ids[1]]
	var before_pp:=pp(a)+pp(b); var before_hp:int=a.hp+b.hp
	check(not Combat.start(w,a.uid,a.uid),"self challenge rejected")
	var old_stress:float=b.stress; b.stress=100
	check(not Combat.start(w,a.uid,b.uid),"stressed peer refuses invitation")
	b.stress=old_stress; a.spar_retry=0
	check(Combat.start(w,a.uid,b.uid),"mutually willing pair starts actual rendezvous")
	check(pp(a)+pp(b)==before_pp and a.hp+b.hp==before_hp,"no PP or damage during invitation")
	var id:String=w.duel_of(a.uid)
	check(not Combat.start(w,a.uid,b.uid),"duplicate session rejected")
	w.tick()
	check(w.duels.has(id) and w.duels[id].phase=="fight","actual assembly before first move")
	var stage:Dictionary=w.duels[id]
	check(not Combat.turn(w,stage,a,b,"GUST") and pp(a)+pp(b)==before_pp,"unlearned move rejected without PP loss")
	w.tick()
	check(int(w.totals.get("battle_serial",0))==1 and pp(a)+pp(b)==before_pp-1,"actual move consumes exactly one PP")
	var restored:=Model.new(); var mid:=w.snapshot()
	check(restored.restore(JSON.parse_string(JSON.stringify(mid))),"mid-fight snapshot restored")
	for i in range(8):
		w.tick(); restored.tick()
	check(norm(w.snapshot())==norm(restored.snapshot()),"deterministic mid-fight continuation and no replay")
	check(w.duels.is_empty() and int(w.totals.get("spar_completed",0))==1,"bounded bout reaches real result")
	check(a.alive and b.alive and w.totals.deaths==0,"friendly battle never produces death")
	var receipts:=0; var damage:=0
	for e in w.events:
		if e.kind=="battle_action":
			receipts+=1; damage+=int(e.data.damage)
			check(e.data.pp_before-e.data.pp_after==1 and e.data.hp_before-e.data.hp_after==e.data.damage,"move receipt actual PP and HP delta")
	check(receipts>0 and damage>0,"actual physical damage rather than only action labels")
	var bad:=mid.duplicate(true); bad.duels[id].turn=9
	var good:=restored.snapshot()
	check(not restored.restore(bad) and norm(restored.snapshot())==norm(good),"malformed battle rejected without mutating current world")
	bad=mid.duplicate(true)
	for e in bad.events:
		if e.kind=="battle_action": e.data.pp_after=e.data.pp_before
	check(not restored.restore(bad),"corrupt PP receipt rejected")
	# KO, recovery, mortality and corpses use the same individual record.
	var k:=fixture(); var k_ids:=k.animals.keys(); k_ids.sort(); var x:Dictionary=k.animals[k_ids[0]]; var y:Dictionary=k.animals[k_ids[1]]
	check(not k.hit(x.duplicate(true),y,1),"detached copies cannot mutate authoritative target")
	var max_hp:int=k.individual.stats(y).HP
	check(k.hit(x,y,max_hp,false) and y.hp==0 and y.alive and Vitals.percent(y)==0 and not y.has("health"),"KO preserves identity without a second life balance")
	var serial:int=k.totals.hit_serial
	check(not k.hit(x,y,1) and k.totals.hit_serial==serial,"cannot damage a knocked-out target again")
	for i in range(5): k.tick()
	check(y.hp==0 and y.alive,"KO cannot instantly recover before minimum rest")
	k.tick(); check(y.hp>0 and y.alive,"rest resumes original individual")
	y.hp=0; y.hp_residual=0.0; y.hunger=100
	k.tick_animal(y)
	check(y.alive,"starving KO is not instantly dead")
	for i in range(6): k.tick()
	check(not y.alive and y.hp==0 and k.visible_body(y) and k.totals.deaths==1,"actual health failure leaves persistent corpse")
	k.die(y); check(k.totals.deaths==1,"death is idempotent")
	var corpse:=Model.new(); check(corpse.restore(JSON.parse_string(JSON.stringify(k.snapshot()))) and corpse.visible_body(corpse.animals[y.uid]),"corpse survives save and reload")
	corpse.minute=int(corpse.animals[y.uid].corpse_until)
	check(not corpse.visible_body(corpse.animals[y.uid]) and corpse.animals.has(y.uid),"decay removes presentation but keeps identity history")
	var c:=fixture(); var ci:=c.animals.keys(); ci.sort(); var ca:Dictionary=c.animals[ci[0]]; var cb:Dictionary=c.animals[ci[1]]
	check(Combat.start(c,ca.uid,cb.uid),"interruption fixture actual accepted invitation")
	cb.hunger=90; var pre:=pp(ca)+pp(cb); c.tick()
	check(c.duels.is_empty() and pp(ca)+pp(cb)==pre and int(c.totals.get("spar_cancelled",0))==1,"urgent hunger cancels before move or reward")
	# Exact original type data and non-damage move stages.
	var z:=fixture("BUTTERFREE"); var zi:=z.animals.keys(); zi.sort(); var za:Dictionary=z.animals[zi[0]]; var zb:Dictionary=z.animals[zi[1]]
	check(Combat.effectiveness(z,za,zb,"BUG")==(1.0 if za.ability=="TINTEDLENS" else 0.5),"imported BUG versus BUG/FLYING chart and ability")
	check(Combat.effectiveness(z,za,zb,"FLYING")==2.0,"imported FLYING against BUG/FLYING")
	# Every supported move is learned through the canonical learn API in an
	# explicit isolated fixture. No fake PP or fake damage receipt.
	for move in Combat.SUPPORTED:
		var m:=fixture("BUTTERFREE" if move in ["GUST","BUGBITE","HARDEN"] else "CATERPIE")
		var mi:=m.animals.keys(); mi.sort(); var ma:Dictionary=m.animals[mi[0]]; var mb:Dictionary=m.animals[mi[1]]
		if move not in Combat.moves(m,ma): m.individual.unit(ma).learn_move(move,0)
		check(Combat.start(m,ma.uid,mb.uid),move+" legitimate bout")
		m.tick(); var session:Dictionary=m.duels[m.duel_of(ma.uid)]
		# Prepare a controlled turn for the real initiative winner.
		if session.first!=ma.uid:
			var swap:=ma; ma=mb; mb=swap
			if move not in Combat.moves(m,ma): m.individual.unit(ma).learn_move(move,0)
		m.minute+=5
		var hp:int=mb.hp; var total:=pp(ma)
		check(Combat.turn(m,session,ma,mb,move) and pp(ma)==total-1,move+" consumes canonical PP")
		var receipt:Dictionary=m.events.back()
		check(receipt.kind=="battle_action" and receipt.data.move==move and receipt.data.hp_before==hp and receipt.data.hp_after==mb.hp,move+" honest outcome")
		if move=="HARDEN": check(session.stages[ma.uid].def==1 and mb.hp==hp,"Harden affects defense stage only")
		if move=="STRINGSHOT": check(mb.hp==hp and (session.stages[mb.uid].speed==-2 or receipt.data.effect=="miss"),"String Shot stage or real miss")
		check(not Combat.turn(m,session,mb,ma,move),"duplicate same-minute turn rejected")
		var unchanged:=norm(m.snapshot())
		check(not m.apply_battle_hit(session.id,int(receipt.data.turn),ma.uid,mb.uid,move,hp,1) and norm(m.snapshot())==unchanged,move+" replayed authoritative result cannot change HP, injury, PP or memory")
		var reload:=Model.new()
		check(reload.restore(JSON.parse_string(JSON.stringify(m.snapshot()))) and not reload.apply_battle_hit(session.id,int(receipt.data.turn),ma.uid,mb.uid,move,hp,1),move+" old turn rejected across save reload")
	print("COMBAT_QA ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
