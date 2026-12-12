extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
func _initialize():call_deferred("run")
func interrupt()->WeakRef:
 var w:=S.create_at_epoch("7,5",360*96)
 if w==null:return null
 w.configure_cohort_policy(Vector2i(-1,-1),32,"")
 O.admit(w)
 for i in range(48):
  w.begin_biology()
  var guard:=0
  while w.biology_pending() and guard<100000:
   w.advance_biology(1);guard+=1
   if not w.habitat_phase.is_empty() and int(w.habitat_phase.cursor)>0 and w.habitat_phase.shared.ledger.touch_record.is_valid():
    print("INTERRUPT_POINT ",w.minute," ",w.habitat_phase.cursor)
    return weakref(w)
 return null
func run():
 var ref:=interrupt()
 if ref==null:print("FIXTURE_MISSED");quit(2);return
 await process_frame
 var freed:bool=ref.get_ref()==null
 print("HABITAT_LIFETIME_RESULT ",JSON.stringify({"released":freed}))
 if not freed:
  # Explicit cleanup for the old regression fixture only.
  var w=ref.get_ref();w.habitat_phase.clear()
 quit(0 if freed else 1)

