extends "res://tools/qa_partner_cohort_injury_1301.gd"
const H=preload("res://runtime/ecology/ecology_habitat_owner.gd")
const M=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
func run()->void:
 var w:=S.create("4,3",720,0);var a:Dictionary={};var b:Dictionary={}
 for y in range(4,w.map_height-4):
  for x in range(4,w.map_width-4):
   var p:=Vector2i(x,y)
   if not w.walkable(p) or not w.walkable(p+Vector2i.RIGHT):continue
   if w.animals.values().any(func(z):return w.distance(w.pos(z.cell),p)<4):continue
   a=make(w,p,"CATERPIE","SHIELDDUST","TACKLE");b=make(w,p+Vector2i.RIGHT,"CATERPIE","SHIELDDUST","TACKLE")
   if not a.is_empty() and not b.is_empty():break
  if not a.is_empty() and not b.is_empty():break
 if a.is_empty() or b.is_empty():check(false,"placement");quit(1);return
 w.individual.update_level(a,16);a.hp=Vitals.maximum(a);w.individual.update_level(b,5);b.hp=Vitals.maximum(b)
 w.configure_cohort_policy(Vector2i(-1,-1),32,"")
 check(w.habitat_records.has(a.uid) and w.habitat_records.has(b.uid),"real habitat admission")
 if not w.habitat_records.has(b.uid) or not w.habitat_records.has(a.uid):quit(1);return
 var delayed:bool="--delayed" in OS.get_cmdline_user_args()
 if delayed:w.minute+=5
 var state:=H.ledger_state(w);var ledger:=M.Ledger.new(state,str(w.get_meta("region_id",M.Atlas.ANCHOR)),w);ledger.individual=w.individual;ledger.rng=w.rng
 var changed:Dictionary={};ledger.changed_record=func(uid):changed[uid]=true
 var prior:int=b.hp;var damage:=C.attack(ledger,a,b,RT.Program.native_recipe(w,"TACKLE"),"cohort:00000001",true)
 check(damage>0 and b.hp>0 and prior-b.hp==damage and H.medical_due(b) and changed.has(b.uid),"paid wound notifies owner")
 H.reindex(w,changed.keys());H.publish_pending(w)
 if delayed:
  var key:String=w.habitat_member_keys[b.uid];var due:int=w.habitat_groups[key].due
  print("DELAYED_HANDOFF ",w.minute," due=",due," base=",w.habitat_groups[key].base)
  check(w.habitat_records.has(b.uid) and due<=w.minute+5,"unsettled prefix retains owner and schedules earliest legal boundary")
  w.minute=due
  for i in range(10000):
   if H.advance(w):break
  H.publish_pending(w)
  check(w.animals.has(b.uid) and not w.habitat_records.has(b.uid),"next settled boundary publishes injured actor once")
 else:
  check(w.animals.has(b.uid) and not w.habitat_records.has(b.uid),"same settled boundary publishes injured actor once")
 if not w.animals.has(b.uid):quit(1);return
 b=w.animals[b.uid];b.activity="rest";b.hunger=5;b.thirst=5;b.cleanliness=100
 for i in range(80):
  w.minute+=5;w.Injury.tick(w,b)
  if b.get("wound",0)<=0:break
 print("HANDOFF_RESULT ",b.hp," wound=",b.get("wound",0)," resolve=",LT.lived(b,"resolve")," owner=",w.animals.has(b.uid)," wakes=",w.habitat_wakes)
 check(b.get("wound",0)==0 and LT.lived(b,"resolve")==1,"healing uses native owner")
 check(S.restore_native("4,3",JSON.parse_string(JSON.stringify(w.snapshot())))!=null,"medical handoff restores")
 print("MEDICAL_CHECKS ",checks," ",failures);quit(0 if failures.is_empty() else 1)
