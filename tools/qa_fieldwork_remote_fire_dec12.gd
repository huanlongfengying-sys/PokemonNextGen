extends "res://tools/qa_fieldwork_six_native_dec12.gd"
const Cohort=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const A=preload("res://runtime/ecology/ecology_ambient_transport.gd")
func run():
 var w:=S.create_at_epoch("7,5",0)
 if not ck(w!=null,"native region"):done();return
 var fuel:Dictionary={}
 for r in w.resources.values():
  if r.kind not in ["grass","flower"] or r.stock<15 or r.get("environment",{}).get("health",0)<=0:continue
  var p:Vector2i=w.pos(r.cell)
  if not w.walkable(p) or w.animals.values().any(func(a):return w.distance(w.pos(a.cell),p)<7):continue
  if not w.DIRS.any(func(d):return w.walkable(p+d) and w.resource_at(p+d)==""):continue
  fuel=r;break
 if not ck(not fuel.is_empty(),"actual reachable fuel patch"):done();return
 var here:Vector2i=w.pos(fuel.cell)
 var uid:String=w.spawn("RATTATA",here,"MALE",false,[],true)
 if not ck(uid!="","native exposed actor"):done();return
 var a:Dictionary=w.animals[uid]
 a.energy=100.0;a.hunger=10.0;a.thirst=10.0
 var day:=-1
 for n in range(1,120):
  if w.Climate.daily(w,n*1440).weather=="clear":day=n;break
 if not ck(day>=0,"real dry day"):done();return
 w.minute=day*1440+720
 w.Entities.soil_at(w,here).moisture=5
 ck(A.ignite(w,here,720),"actual conserved fuel heat")
 ck(S.restore_native("7,5",w.snapshot())!=null,"pre-escape snapshot valid")
 var snap:Dictionary=w.snapshot()
 var ledger:=Cohort.Ledger.new(snap,"7,5")
 var ra:Dictionary=snap.animals[uid];var before:float=ra.energy
 ledger.Defense.remember_hazard(ledger,ra,here,"fire")
 ck(Cohort.risk_retreat(snap,ledger,ra,here,10,"fire"),"existing remote physical retreat accepts hot-cell escape")
 ck(ledger.pos(ra.cell)!=here and ra.energy<before and A.amount(ledger,ledger.pos(ra.cell),"heat")<A.amount(ledger,here,"heat"),"remote actor moves to cooler cell and pays cost")
 ck(snap.events.any(func(e):return e.kind=="fire_escape_started" and e.uid==uid),"remote physical escape receipt")
 ck(S.restore_native("7,5",snap)!=null,"coarse escape and real memory restore")
 # Actual coarse scheduler entry on a fresh pre-escape snapshot.
 var result:Dictionary=Cohort.advance(w.snapshot(),Cohort.clock(w.snapshot())+480,"7,5")
 ck(result.get("ok",false),"actual whole coarse step")
 if result.get("ok",false):
  var row:Dictionary=result.snapshot.animals[uid]
  ck(row.memories.any(func(e):return e.kind=="hazard_sighted") and row.cell!=a.cell,"whole coarse scheduler perceives and escapes heat")
 done()

