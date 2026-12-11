extends "res://tools/qa_ecology_realtime_tackle.gd"
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func run()->void:
	var w:=S.model("4,3");w.setup(int(S.Atlas.tile("4,3").seed));w.next_uid=S.Atlas.initial_uid("4,3");w.minute=720
	var actors:=pair(w,0.0,0.0);var a:Dictionary=actors[0];var b:Dictionary=actors[1]
	if not Combat.start(w,a.uid,b.uid):check(false,"native pair admission");quit(1);return
	var sid:String=w.duel_of(a.uid);var s:Dictionary=w.duels[sid]
	# A native admitted session enters realtime through its original owner.
	for i in range(480):
		if s.phase=="realtime":break
		w.advance_realtime(Motor.DT)
	check(s.phase=="realtime","native combat session reaches realtime")
	if s.phase!="realtime":quit(1);return
	w.set_meta("lod_motion_stride",6)
	var before:int=s.rt.ticks;var pa:=Motor.point(a);var pb:=Motor.point(b)
	for i in range(5):w.advance_realtime(Motor.DT)
	check(s.rt.ticks==before+5 and s.rt.get("lod_ready_wait",0)==5,"five real ready ticks elapse at lower decision cadence")
	check(pa==Motor.point(a) and pb==Motor.point(b) and s.rt.launched==0,"no free motion or attack during pending interval")
	var copy:=S.model("4,3")
	check(copy.restore(JSON.parse_string(JSON.stringify(w.snapshot()))),"pending fight restores through native validation")
	if not failures.is_empty():print("LOD_COMBAT_CONTEXT ",JSON.stringify({"status_a":a.status,"status_b":b.status,"session":s}));quit(1);return
	copy.set_meta("lod_motion_stride",6)
	w.advance_realtime(Motor.DT);copy.advance_realtime(Motor.DT)
	check(not s.rt.has("lod_ready_wait") and s.rt.ticks==before+6,"sixth tick runs real decisions")
	check(norm(w.snapshot())==norm(copy.snapshot()),"remote ready cadence reload is deterministic")
	var launched:=false;var resolved:=false
	for i in range(600):
		w.advance_realtime(Motor.DT)
		if not w.recent_events("rt_move_released").is_empty():launched=true
		if not w.recent_events("battle_action").is_empty():resolved=true;break
	check(launched and resolved,"natural ready phase reaches real paid attack and resolution")
	check(w.Meat.valid(w,w.animals,w.totals,w.caves,w.minute),"unchanged real resource ledger")
	print("LOD_COMBAT_RESULT ",checks," failed=",failures)
	quit(0 if failures.is_empty() else 1)
