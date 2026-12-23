extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const F=preload("res://runtime/ecology/ecology_fieldwork_core.gd")
var bad:Array=[]
var count:=0
func ck(ok:bool,label:String)->bool:
 count+=1;print("GUARD ",label," ",ok)
 if not ok:bad.append(label)
 return ok
func done():
 print("GUARD_RESULT ",JSON.stringify({"checks":count,"failures":bad}))
 quit(0 if bad.is_empty() else 1)
func _initialize():call_deferred("run")
func run():
 var w:=S.create_at_epoch("7,5",0)
 if not ck(w!=null,"real world"):done();return
 var at:=Vector2i(-1,-1)
 for y in range(10,mini(80,w.map_height-8)):
  for x in range(10,mini(80,w.map_width-10)):
   var p:=Vector2i(x,y)
   var good:=true
   for i in range(-2,9):
    var q:=p+Vector2i.RIGHT*i
    if not w.walkable(q) or w.resource_at(q)!="" or w.region_id(q)!=w.region_id(p):good=false;break
   if not good:continue
   if w.animals.values().any(func(a):return w.distance(w.pos(a.cell),p)<12):continue
   at=p;break
  if at.x>=0:break
 if not ck(at.x>=0,"legal clear local ground"):done();return
 var hid:String=w.spawn("HUMAN",at+Vector2i.RIGHT*4,"MALE",false,[],true)
 var id:String=w.spawn("ARBOK",at,"MALE",false,[],true)
 if not ck(hid!="" and id!="","native human NPC and solitary Arbok"):done();return
 var h:Dictionary=w.animals[hid];var a:Dictionary=w.animals[id]
 var who:String=w.HumanNPC.owner(h)
 a.ecology_home=w.xy(at);a.nature="BRAVE";w.individual.update_level(a,60);a.hp=w.Vitals.maximum(a);a.hp_residual=0.0
 a.energy=100.0;a.hunger=10.0;a.thirst=10.0;a.stress=0.0
 h.energy=100.0;h.hunger=10.0;h.thirst=10.0
 w.motion_grid.clear();w.motion_index_cache={}
 var pol:Dictionary=w.Defense.human_policy(w,a,who,w.pos(h.cell))
 print("POL ",pol," visible ",w.Defense.human_visible(w,a,h)," traits ",w.Combat.Traits.traits(a))
 ck(pol.get("guard",false),"claimed range is defended")
 w.Defense.observe_enemies(w,a)
 if not ck(a.get("defense",{}).get("kind")=="intruder" and a.defense.source==hid,"normal perception detects actual NPC, not coordinate proxy"):done();return
 var f=F.new()
 var lead:Dictionary={"kind":"aid","id":id,"p":at,"token":""}
 var old:Dictionary=f.state.duplicate(true)
 var energy:float=h.energy
 h.cell=w.xy(at+Vector2i.RIGHT);h.erase("rt_position")
 w.motion_grid.clear()
 ck(not w.Trainer.greet(w,who,w.pos(h.cell),id),"native greeting denied to stranger")
 a.hp=maxi(1,int(w.Vitals.maximum(a)*0.70));a.bleeding=1.0;a.wound=3.0
 var hp:int=a.hp
 ck(not f.perform(w,h,lead).ok and a.hp==hp and h.energy==energy and f.state==old,"aid refused before mutation")
 a.hp=w.Vitals.maximum(a);a.hp_residual=0.0;a.bleeding=0.0;a.wound=0.0
 h.cell=w.xy(at+Vector2i.RIGHT*4);h.erase("rt_position");w.motion_grid.clear()
 ck(w.Defense.tick(w,a) and a.activity=="startle" and w.duel_of(id)=="","holds territory and warns at distance")
 var snap:Dictionary=w.snapshot()
 var clone:=S.restore_native("7,5",snap)
 ck(clone!=null and clone.animals[id].defense.source==hid,"native intruder state survives snapshot")
 h.cell=w.xy(at+Vector2i.RIGHT*8);h.erase("rt_position");w.motion_grid.clear()
 w.Defense.tick(w,a)
 ck(not w.Defense.active(a),"retreat clears warning")
 # Distant observation is physical and does not grant direct trust.
 var obs:Dictionary={"kind":"scout","id":id,"p":at,"token":""}
 var rr:Dictionary=f.perform(w,h,obs)
 print("DISTANT ",rr)
 ck(rr.ok and w.Trainer.relation(a,who).trust==0,"safe observation without forced contact")
 # Re-enter and let native guard use the existing hostile field combat.
 h.cell=w.xy(at+Vector2i.RIGHT*2);h.erase("rt_position");w.motion_grid.clear();w.motion_index_cache={}
 w.Defense.observe_enemies(w,a)
 w.Defense.tick(w,a)
 var sid:String=w.duel_of(id)
 ck(sid!="" and w.duel_of(hid)==sid and w.duels[sid].get("hostile",false),"continued intrusion starts real hostile group combat")
 if sid!="":
  ck(w.duels[sid].conflict_edges.any(func(e):return e.source==id and e.target==hid),"guard is actual attacker")
  ck(S.restore_native("7,5",w.snapshot())!=null,"real hostile session restores")
 # Separate independent wild subjects, and another human away from guard.
 var w2:=S.create_at_epoch("7,5",0)
 var human:String=w2.spawn("HUMAN",at+Vector2i.RIGHT*2,"MALE",false,[],true)
 var shy:String=w2.spawn("CATERPIE",at,"MALE",false,[],true)
 var gentle:String=w2.spawn("CATERPIE",at+Vector2i.RIGHT*4,"FEMALE",false,[],true)
 if not ck(human!="" and shy!="" and gentle!="","independent subjects"):done();return
 var sh:Dictionary=w2.animals[shy];var ge:Dictionary=w2.animals[gentle];var person:Dictionary=w2.animals[human]
 var owner:String=w2.HumanNPC.owner(person)
 sh.nature="TIMID";sh.stress=60.0
 ge.nature="JOLLY";ge.stress=0.0
 # Choose a naturally compatible personality from allowed fixture values.
 for n in ["JOLLY","NAIVE","GENTLE","DOCILE"]:
  ge.nature=n
  if w2.Defense.human_contact_allowed(w2,ge,owner,w2.pos(person.cell)):break
 ck(not w2.Defense.human_policy(w2,sh,owner,w2.pos(person.cell)).is_empty(),"timid stranger is wary")
 w2.Defense.observe_enemies(w2,sh);w2.Defense.tick(w2,sh)
 ck(w2.Defense.active(sh) and w2.duel_of(shy)=="" and (sh.has("rt_walk") or sh.has("rt_space") or sh.has("underground") or sh.activity in ["hide","startle"]),"weak subject flees or hides rather than charging")
 ck(w2.Defense.human_contact_allowed(w2,ge,owner,w2.pos(person.cell)),"gentle and nonterritorial exception")
 w2.Relations.interaction(sh,owner,"aid",1,w2.minute)
 w2.Defense.clear(w2,sh,"fixture")
 ck(w2.Defense.human_policy(w2,sh,owner,w2.pos(person.cell)).is_empty(),"real remembered assistance changes tolerance")
 ck(w2.Defense.human_policy(w2,sh,owner,w2.pos(person.cell)+Vector2i.RIGHT*20).is_empty(),"far actor cheap reject")
 done()

