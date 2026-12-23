extends "res://tools/qa_partner_seam_escape_1235.gd"
func multi_escape()->void:
 var w:=fresh();var p:=point(w);var a:=make(w,p,"CATERPIE","SHIELDDUST","TACKLE")
 if a.is_empty():check(false,"legend actor placement");return
 var ids:Array=[]
 for trial in range(3):
  # Controlled real resting interval. Heal through the native rest owner,
  # then admit a distinct physical hostile opponent next to the actor.
  for i in range(320):
   if float(a.get("wound",0))<=0 and Vitals.percent(a)>=95 and a.energy>=85:break
   w.minute+=5;a.activity="rest";w.Injury.tick(w,a);w.individual.rest_recovery(w,a);w.Vitals.restore_energy(a,1.5)
  a.hunger=5.0;a.thirst=5.0
  var origin:Vector2i=w.pos(a.cell);var b:Dictionary={}
  for d in w.DIRS:
   var at:Vector2i=origin+d
   if not w.inside(at) or not w.walkable(at):continue
   b=make(w,at,"CATERPIE","SHIELDDUST","TACKLE")
   if not b.is_empty() and w.distance(origin,w.pos(b.cell))==1:break
   b={}
  if b.is_empty():check(false,"distinct hostile placement "+str(trial));return
  ids.append(b.uid)
  var opts:Dictionary={"hostile":true,"move":"TACKLE"}
  if not "--no-trauma" in OS.get_cmdline_user_args():opts.trauma=true
  var hit:=w.hit(b,a,ceili(Vitals.maximum(a)*0.3),false,opts)
  if not hit:check(false,"hostile damage "+str(trial));return
  RT.Command.bind_direct(w,b.uid)
  for i in range(3500):
   w.advance_realtime(Motor.DT)
   if not a.has("rt_walk") and not a.has("rt_space") and w.Defense.active(a):w.Defense.tick(w,a)
   if not w.Defense.active(a) and LT.lived(a,"escape")>trial:break
  print("LEGEND_ESCAPE ",trial," ",b.uid," ",origin," -> ",a.cell," learned=",LT.lived(a,"escape")," wounds_recovered=",LT.lived(a,"resolve"))
  if LT.lived(a,"escape")!=trial+1:check(false,"native escape "+str(trial));return
 check(ids.size()==3 and LT.lived(a,"legend_escape")==1 and LT.lived(a,"resolve")>=2 and LT.acclaim(a)!="","three real escapes and recovery earn title")
 check(clone(w)!=null,"legend title and histories restore")
func run()->void:
 multi_escape();print("NATIVE_LEGEND ",checks," ",failures);quit(0 if failures.is_empty() else 1)


