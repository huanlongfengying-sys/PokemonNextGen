extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const M=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const T=preload("res://runtime/ecology/ecology_tribes.gd")
var checks:=0;var fails:Array=[]
func _initialize():call_deferred("run")
func ck(ok:bool,label:String)->void:
 checks+=1
 if not ok:fails.append(label)
 print("SOCIAL_GROWTH ","PASS " if ok else "FAIL ",label)
func ready(a:Dictionary)->void:
 a.age=4320;a.stage_age=4320;a.hunger=0.0;a.thirst=0.0;a.energy=98.0;a.sleep_pressure=0.0;a.stress=0.0;a.activity="rest";a.spar_retry=0
func spawn_pair(w,sp:String,peer:String,isolated:bool=false)->Array:
 for y in range(20,w.map_height-20):
  for x in range(20,w.map_width-20):
   var p:=Vector2i(x,y);var q:=p+Vector2i(2,0)
   if not [p,p+Vector2i.RIGHT,q].all(func(n):return w.walkable(n)):continue
   if isolated and w.animals.values().any(func(a):return w.distance(w.pos(a.cell),p)<28):continue
   var a:String=w.spawn(sp,p,"MALE",false,[],true)
   if a=="":continue
   var b:String=w.spawn(peer,q,"FEMALE",false,[],true)
   if b=="":return []
   return [a,b]
 return []
func run():
 var w:=S.create_at_epoch("8,5",3360*96)
 if w==null:quit(2);return
 var pair:=spawn_pair(w,"AERODACTYL","RATTATA",true)
 ck(pair.size()==2,"legal isolated native predator and prey bodies")
 if pair.size()!=2:quit(1);return
 var a:Dictionary=w.animals[pair[0]];var b:Dictionary=w.animals[pair[1]]
 ready(a);ready(b);w.individual.update_level(a,12);w.individual.update_level(b,5);a.hp=w.Vitals.maximum(a);a.hunger=80.0;b.hp=1
 var base:Dictionary=w.snapshot()
 var hit:=false;var miss:=false;var kill:=false
 for seed in range(1,25):
  var s:Dictionary=base.duplicate(true);var l:=M.Ledger.new(s,"8,5");l.load_identity();l.rng.seed=seed
  var hunter:Dictionary=l.animals[pair[0]];var prey:Dictionary=l.animals[pair[1]]
  var old:int=hunter.exp;var before:int=l.totals.get("exp_earned",0)
  var idx:=M.index(s)
  M.hunt(s,l,hunter,{},idx)
  var rows:Array=l.events.filter(func(e):return e.uid==hunter.uid and e.kind=="remote_cohort_hunt")
  if rows.is_empty():continue
  var data:Dictionary=rows.back().data
  var xp:Array=l.events.filter(func(e):return e.uid==hunter.uid and e.kind=="experience_gained" and e.data.reason in ["battle_victory","battle_practice"])
  if data.damage>0:
   hit=true
   ck(xp.size()==1 and hunter.exp>old and xp[0].data.proof.damage==data.damage and int(l.totals.exp_earned)>before,"actual paid hunting damage grants canonical combat XP once")
   if data.success:
    kill=true
    ck(not prey.alive and xp[0].data.reason=="battle_victory","actual kill owns victory experience before carcass consumption")
    s.rng_state=str(l.rng.state)
    ck(S.restore_native("8,5",JSON.parse_string(JSON.stringify(s)))!=null,"hunter XP and prey death restore canonically")
  elif not miss:
   miss=true
   ck(xp.is_empty() and hunter.exp==old,"escaped or missed prey grants no combat XP")
  if hit and miss and kill:break
 ck(hit and miss and kill,"both actual hit and miss cases exercised")
 w=S.create_at_epoch("7,5",3360*96)
 pair=spawn_pair(w,"PIKACHU","PIKACHU")
 ck(pair.size()==2,"actual legal tribe challenge pair")
 if pair.size()!=2:quit(1);return
 a=w.animals[pair[0]];b=w.animals[pair[1]];ready(a);ready(b)
 for x in [a,b]:
  var other:Dictionary=b if x.uid==a.uid else a
  x.relationships[other.uid]={"affinity":80,"trust":80,"contact_minutes":180,"last_contact":w.minute}
 var tid:=T.create(w,a,b)
 ck(tid!="","mutual relationship forms original tribe")
 if tid=="":quit(1);return
 var g:Dictionary=w.tribes[tid]
 T.elect(w,g);w.minute+=120;T.elect(w,g)
 ck(g.leader!="","confirmed election before challenge")
 if g.leader=="":quit(1);return
 var s:Dictionary=w.snapshot();var l:=M.Ledger.new(s,"7,5");l.load_identity()
 g=l.tribes[tid];var incumbent:String=g.leader;var challenger:String=pair[0] if pair[1]==incumbent else pair[1]
 var budgets:Dictionary={incumbent:5,challenger:5}
 ck(not T.cohort_challenge(l,g,challenger,budgets),"insufficient budget cannot manufacture challenge")
 budgets={incumbent:20,challenger:20}
 var old_hp:Array=[l.animals[incumbent].hp,l.animals[challenger].hp]
 var old_energy:Array=[l.animals[incumbent].energy,l.animals[challenger].energy]
 var fought:=T.cohort_challenge(l,g,challenger,budgets)
 ck(fought and budgets[incumbent]==10 and budgets[challenger]==10,"real remote challenge spends existing budgets")
 ck(g.leader==incumbent,"combat does not force social succession")
 ck(fought and l.events.any(func(e):return e.kind=="cohort_bout_action" and e.data.event.begins_with("tribe_challenge:")) and l.events.any(func(e):return e.kind=="remote_tribe_challenge_resolved"),"challenge carries real attack and result receipts")
 ck(not T.cohort_challenge(l,g,challenger,budgets),"daily challenge cooldown prevents duplicate event")
 print("CHALLENGE_DIAG ",JSON.stringify({"before_hp":old_hp,"after_hp":[l.animals[incumbent].hp,l.animals[challenger].hp],"before_energy":old_energy,"after_energy":[l.animals[incumbent].energy,l.animals[challenger].energy],"leader":g.leader,"budgets":budgets}))
 s.rng_state=str(l.rng.state)
 ck(S.restore_native("7,5",JSON.parse_string(JSON.stringify(s)))!=null,"challenge outcome and original leadership restore")
 print("SOCIAL_GROWTH_RESULT ",JSON.stringify({"checks":checks,"fails":fails}))
 quit(0 if fails.is_empty() else 1)
