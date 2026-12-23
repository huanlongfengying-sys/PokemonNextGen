extends "res://tools/qa_partner_cohort_injury_1301.gd"
const H=preload("res://runtime/ecology/ecology_habitat_owner.gd")
const M=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
func run()->void:
 var w:=fresh();var p:=point(w);var a:=make(w,p,"CATERPIE","SHIELDDUST","TACKLE");var b:=make(w,p+Vector2i.RIGHT,"CATERPIE","SHIELDDUST","TACKLE")
 if a.is_empty() or b.is_empty():check(false,"placement");quit(1);return
 w.individual.update_level(a,16);a.hp=Vitals.maximum(a);w.individual.update_level(b,5);b.hp=Vitals.maximum(b)
 w.configure_cohort_policy(Vector2i(-1,-1),32,"")
 check(w.habitat_records.has(a.uid) and w.habitat_records.has(b.uid),"real habitat admission")
 if not w.habitat_records.has(b.uid) or not w.habitat_records.has(a.uid):quit(1);return
 var state:=H.ledger_state(w);var ledger:=M.Ledger.new(state,str(w.get_meta("region_id",M.Atlas.ANCHOR)),w);ledger.individual=w.individual;ledger.rng=w.rng
 var changed:Dictionary={};ledger.changed_record=func(uid):changed[uid]=true
 var prior:int=b.hp;var damage:=C.attack(ledger,a,b,RT.Program.native_recipe(w,"TACKLE"),"cohort:00000001",true)
 check(damage>0 and b.hp>0 and prior-b.hp==damage and H.medical_due(b) and changed.has(b.uid),"paid wound notifies owner")
 H.reindex(w,changed.keys());H.publish_pending(w)
 check(w.animals.has(b.uid) and not w.habitat_records.has(b.uid),"same settled boundary publishes injured actor once")
 if not w.animals.has(b.uid):quit(1);return
 b=w.animals[b.uid];b.activity="rest";b.hunger=5;b.thirst=5;b.cleanliness=100
 for i in range(80):
  w.minute+=5;w.Injury.tick(w,b)
  if b.get("wound",0)<=0:break
 print("HANDOFF_RESULT ",b.hp," wound=",b.get("wound",0)," resolve=",LT.lived(b,"resolve")," owner=",w.animals.has(b.uid)," wakes=",w.habitat_wakes)
 check(b.get("wound",0)==0 and LT.lived(b,"resolve")==1,"healing uses native owner")
 check(clone(w)!=null,"medical handoff restores")
 print("MEDICAL_CHECKS ",checks," ",failures);quit(0 if failures.is_empty() else 1)
