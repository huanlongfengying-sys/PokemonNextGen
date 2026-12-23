extends "res://tools/qa_partner_lived_extra_1224.gd"
func attention()->void:
 var w:=fresh();var p:=point(w);var a:=make(w,p,"PIKACHU","STATIC","THUNDERSHOCK");var b:=make(w,p+Vector2i.RIGHT,"PIKACHU","STATIC","THUNDERSHOCK");var hero:=make(w,p+Vector2i.RIGHT*5,"CATERPIE","SHIELDDUST","TACKLE")
 if a.is_empty() or b.is_empty() or hero.is_empty():check(false,"attention placement");return
 prepare(w,a,"company",0);prepare(w,b,"company",0);a.trainer_mode="free";b.trainer_mode="free"
 a.hunger=30;b.hunger=25;b.social=25;b.direction=4;w.set_meta("native_player_uid",hero.uid)
 RT.Command.bind_direct(w,hero.uid)
 var bag=w.Trainer.bag(w,w.Trainer.PLAYER);bag.add("ORANBERRY",2);w.trainers[w.Trainer.PLAYER].bag=bag.snapshot()
 check(w.Entities.Berries.feed_from_bag(w,"ORANBERRY",a.uid,w.Trainer.PLAYER),"real feeding")
 check(not w.Experience.attention_request(b,w.Trainer.PLAYER,w.minute).is_empty(),"request created by witnessed feeding")
 var start:Vector2i=w.pos(b.cell);var old:float=b.energy;var trust:int=b.relationships[w.Trainer.PLAYER].trust
 var ok:=w.Experience.attention_tick(w,b);check(ok,"attention chooses actual path")
 if not ok:return
 for i in range(3600):
  w.advance_realtime(Motor.DT)
  if not b.has("rt_walk") and not b.has("rt_space"):w.Experience.attention_tick(w,b)
  if not w.recent_events("partner_attention_arrived").is_empty():break
 print("ATTENTION_ROUTE ",start," -> ",b.cell," hero=",hero.cell," energy=",old," -> ",b.energy," receipts=",w.recent_events("partner_attention_arrived"))
 check(not w.recent_events("partner_attention_arrived").is_empty() and w.distance(w.pos(b.cell),w.pos(hero.cell))<=2 and start!=w.pos(b.cell) and b.energy<old,"paid physical reunion")
 check(b.relationships[w.Trainer.PLAYER].trust==trust,"no fictitious trust reward")
 var before:=w.recent_events("partner_attention_arrived").size();w.Experience.attention_tick(w,b)
 check(w.recent_events("partner_attention_arrived").size()==before,"no replay")
 check(clone(w)!=null,"attention route restores")
func inherited_variation()->void:
 var w:=fresh();var p:=point(w);var a:=make(w,p,"BULBASAUR","OVERGROW","TACKLE");var b:=make(w,p+Vector2i.RIGHT,"BULBASAUR","CHLOROPHYLL","TACKLE")
 if a.is_empty() or b.is_empty():check(false,"parent placement");return
 b.gender="MALE"
 # Controlled parental exposure ledger. The real spawn and inheritance
 # owners create each egg, no child aptitude or gene is forced.
 var id:String=w.spawn("BULBASAUR",p+Vector2i.RIGHT*2,"FEMALE",true,[a.uid,b.uid],true)
 if id=="":check(false,"egg placement");return
 var egg:Dictionary=w.animals[id];var source:=egg.duplicate(true)
 var p1:=a.duplicate(true);var p2:=b.duplicate(true)
 LT.learn_lived(p1,"heat",2880);LT.learn_lived(p2,"heat",2880)
 var normal:=0;var adapted:=0;var unchanged:=true;var selected:Dictionary={}
 for i in range(512):
  var x:=source.duplicate(true);x.personal_id=100000+i;var y:=x.duplicate(true)
  if not w.individual.inherit(x,[a,b]) or not w.individual.inherit(y,[p1,p2]):unchanged=false;break
  if x.get("birth_acclimation",{}).has("heat"):normal+=1
  if y.get("birth_acclimation",{}).has("heat"):adapted+=1
  if x.iv!=y.iv or x.ability!=y.ability or x.nature!=y.nature or x.birth_aptitude!=y.birth_aptitude:unchanged=false;break
  if selected.is_empty() and y.get("birth_acclimation",{}).has("heat"):selected=y
 print("GENETIC_SAMPLE ",normal," vs ",adapted," of 512, unrelated genes=",unchanged)
 check(unchanged and adapted>normal and adapted<512 and not selected.is_empty(),"separate deterministic mutation chance no copied parental training")
 if selected.is_empty():return
 # Canonical egg/hatch path for a selected generated sample, not a natural birth.
 var latent:Dictionary=selected.birth_acclimation.duplicate(true)
 check(w.individual.valid_aptitude(selected) and w.individual.hatch(selected) and selected.birth_acclimation==latent,"selected inherited variant survives native hatch")
 var migrated:Dictionary=w.individual.migrate(JSON.parse_string(JSON.stringify(selected)),false)
 print("GENETIC_DIAG ",latent," live=",selected.get("practice_minutes",{})," size=",w.Profiles.Size.valid(selected)," reproduction=",w.individual.Reproduction.valid(selected)," aptitude=",w.individual.valid_aptitude(selected)," partner=",Partner.valid(selected)," individual=",w.individual.unit(selected).validate(selected)," migrated=",not migrated.is_empty()," bonus=",LT.thermal_bonus(selected,1.0))
 check(not migrated.is_empty() and migrated.birth_acclimation==latent and LT.lived(migrated,"heat")==0 and LT.thermal_bonus(migrated,1.0)>0,"heritable allele has actual tolerance without experience copy")
 var forged:=selected.duplicate(true);forged.birth_acclimation.heat=99
 check(not w.individual.valid_aptitude(forged),"invalid variant rejected")
func run()->void:
 attention();inherited_variation();print("CLOSURE ",checks," ",failures);quit(0 if failures.is_empty() else 1)
