extends SceneTree
const Ref=preload("res://tools/qa_item_reference_dec11.gd")
const Use=preload("res://runtime/pokemon_item_use.gd")
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const T=preload("res://runtime/ecology/ecology_trainer.gd")
const V=preload("res://runtime/ecology/ecology_vitals.gd")
var failures:Array=[]
var checks:=0
func ck(ok:bool,label:String):
 checks+=1;print("PASS " if ok else "FAIL ",label)
 if not ok:failures.append(label)
func _initialize():call_deferred("run")
func run():
 var w:=S.create_at_epoch("7,5",720*96)
 if w==null:quit(2);return
 var c=w.individual.catalog
 var compared:=0;var diffs:Array=[]
 var r:=RandomNumberGenerator.new();r.seed=611
 for species in ["PIKACHU","DITTO","EEVEE","BULBASAUR"]:
  for level in [1,50,100]:
   var template:=NextGenPokemonIndividual.new(c)
   if not template.create(species,level,"qa:"+species,r):quit(2);return
   for condition in range(6):
    var raw:Dictionary=template.snapshot()
    raw.happiness=[0,100,255][condition%3]
    raw.nature=template.NATURES[(condition*4+level)%25];raw.stat_nature=raw.nature
    raw.contest.sheen=255 if condition==5 else 0
    raw.iv.HP=0 if condition==3 else 31 if condition==4 else raw.iv.HP
    raw.ev.HP=0 if condition==3 else 12
    raw.hp=int(template.stats_for(raw).HP) if condition in [0,5] else 0 if condition==1 else 1
    raw.status="POISON" if condition==2 else "SLEEP" if condition==3 else "NONE"
    raw.status_turns=3 if raw.status!="NONE" else 0
    for move in raw.moves:
     if condition in [2,3]:move.pp=0
     if condition==4:move.pp_ups=3
    for id in Use.programs:
     if Use.program(id).is_empty():continue
     var a:=NextGenPokemonIndividual.new(c);var b:=NextGenPokemonIndividual.new(c)
     if not a.restore(raw) or not b.restore(raw):
      print("INVALID_FIXTURE ",species," ",level," ",condition);quit(2);return
     var x:=RandomNumberGenerator.new();x.seed=993
     var y:=RandomNumberGenerator.new();y.seed=993
     var ref:Dictionary=Ref.apply_to_pokemon(id,a,0,{"time":"day"},x)
     var actual:=Use.apply_to_pokemon(id,b,0,{"time":"day"},y)
     compared+=1
     if a.state!=b.state or ref.ok!=actual.ok or ref.get("learnable_moves",[])!=actual.get("learnable_moves",[]) or x.state!=y.state or (not ref.ok and ref.reason!=actual.reason):
      if diffs.size()<20:diffs.append([id,species,level,condition,ref,actual,a.state.keys().filter(func(k):return a.state[k]!=b.state[k])])
 ck(diffs.is_empty() and compared>10000,"every existing executable legacy rule matches frozen reference across HP, status, level, IV, PP and nature fixtures")
 print("REFERENCE_DIFFERENCES ",JSON.stringify(diffs))
 # An entirely new ID-independent composition (no item-name dispatch).
 var p:=NextGenPokemonIndividual.new(c);p.create("PIKACHU",50,"qa:composition",r)
 p.state.hp=1;p.state.status="BURN";p.state.status_turns=3;p.state.happiness=10
 var recipe={"conditions":[{"field":"level","min":50}],"denied":"low_level","ops":[{"op":"heal","amount":15},{"op":"cure","statuses":["BURN"]},{"op":"happiness","amount":20},{"op":"contest","stat":"cool","amount":7.5}]}
 var out:=Use.execute(recipe,p)
 ck(out.ok and p.state.hp==16 and p.state.status=="NONE" and p.state.happiness==30 and p.state.contest.cool==7.5,"new composed recipe uses existing primitives without item-specific branch")
 var snapshot:=p.snapshot();recipe.conditions[0].min=51
 ck(not Use.execute(recipe,p).ok and p.state==snapshot,"declarative condition rejects before all effects")
 var rng_recipe={"ops":[{"op":"heal","amount":12},{"op":"iv","randomize":true}]}
 ck(not Use.execute(rng_recipe,p).ok and p.state==snapshot,"missing random source rejects before any effect")
 var invalid_recipe={"ops":[{"op":"heal","amount":20},{"op":"not_a_primitive"}]}
 ck(not Use.execute(invalid_recipe,p).ok and p.state==snapshot,"invalid primitive rejected before any effect")
 var malformed={"ops":[{"op":"heal","amount":20,"fraction":"bad"}]}
 ck(not Use.execute(malformed,p).ok and p.state==snapshot,"contradictory amount rejected")
 malformed={"conditions":[{"field":"level","minimum":1}],"ops":[{"op":"heal","amount":20}]}
 ck(not Use.execute(malformed,p).ok and p.state==snapshot,"unknown condition rejects rather than passing")
 var rollback_recipe={"ops":[{"op":"heal","amount":20},{"op":"iv","randomize":true},{"op":"pp_capacity","amount":1}]}
 var old_rng:int=r.state
 ck(not Use.execute(rollback_recipe,p,-1,{},r).ok and p.state==snapshot and r.state==old_rng,"later condition error rolls back compound HP, IV and RNG")
 ck(Use.program("PPUP",true).is_empty() and Use.program("ETHER",true).mode=="stamina" and Use.program("LEPPABERRY",true).is_empty(),"realtime PP adaptation and unsupported move capacity remain explicit")
 ck(Use.program("GRACIDEA",true).is_empty() and not Use.program("GRACIDEA").is_empty(),"uninstalled forms remain unavailable in ecology")
 print("ITEM_PRIMITIVES_RESULT ",JSON.stringify({"checks":checks,"failures":failures,"compared":compared,"rules":Use.programs.size()}))
 quit(0 if failures.is_empty() else 1)

