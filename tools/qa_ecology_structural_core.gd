extends SceneTree
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const C=P.Payload.Chemistry
const G=C.Properties.Graph
var checks:=0
var failed:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,msg:String)->void:
 checks+=1
 if not ok:failed+=1;print("STRUCT_FAIL ",msg)
func run()->void:
 var first:=G.join("liquid","grain")
 var next:=G.join(first,"charge")
 ck(first=="~grain=1+liquid=1" and next=="~charge=2+grain=1+liquid=1","exact canonical recursive ratios")
 ck(G.join("grain","liquid")==first,"order independent")
 ck(G.decode("~liquid=1+grain=1").is_empty() and G.decode("~grain=2+liquid=2").is_empty() and G.decode("~fake=1+liquid=1").is_empty(),"reject noncanonical and unknown")
 ck(C.valid({first:20,next:80}) and not C.valid({"~grain=1+liquid=1":100001}),"bounded persisted composition")
 var m:Dictionary={"WATER":40,"GROUND":40,"ELECTRIC":20}
 var staged:=C.stages_from(C.material(m,100),true)
 print("STRUCT_STAGES ",staged)
 for row in staged:ck(C.valid(row) and C.total(row)==100,"every stage conserved")
 ck(staged.size()>=3 and staged.back().has(first),"first generated structural stage")
 var stage2:=C.next_stage({first:40,"charge":40},true)
 ck(stage2.materials=={next:80} and stage2.reactions.size()==1,"new structure participates in subsequent reaction")
 ck(C.total(stage2.materials)==80 and C.valid(stage2.materials),"second reaction conserves all units")
 var mat:=C.compose(m,100,true)
 ck(mat.keys().any(func(k):return str(k).begins_with("~")),"unregistered product")
 ck(C.compose(m,100)=={"charged_water":40,"liquid":20,"grain":40},"old named reaction unchanged")
 var props:=C.Properties.properties(mat)
 ck(props.size()==15,"all physical channels")
 var v:=G.layers(mat,"ball")
 ck(v.size()>=3,"visual channels derived")
 ck(C.total(C.impact_mix(mat))==100,"damage shares conserved")
 var a:Dictionary={"key":"a","materials":{"liquid":40},"units":40,"reaction_enabled":true,"materialize":true,"structural":true}
 var b:Dictionary={"key":"b","materials":{"grain":40},"units":40,"reaction_enabled":true,"materialize":true}
 var event:=C.react([a,b])
 ck(not event.is_empty() and event.sources.a=={first:40} and event.sources.b=={first:40},"owner-conserved fusion")
 ck(event==C.react([b,a]),"deterministic source order")
 var follow:Dictionary={"key":"c","materials":{"charge":40},"units":40,"reaction_enabled":true,"materialize":true}
 var prior:Dictionary={"key":"a","materials":event.sources.a,"units":40,"reaction_enabled":true,"materialize":true,"resume":{"materials":event.sources.a}}
 var again:=C.react([prior,follow])
 ck(again.sources.a=={next:40} and again.sources.c=={next:40},"subsequent paid source fusion automatically retains generated structure")
 ck(C.impact_mix({next:100})=={"ELECTRIC":50,"GROUND":25,"WATER":25},"derived contact mix")
 ck(G.layers({next:100},"ball").size()==3,"derived second-generation visual")
 var roundtrip:Dictionary=JSON.parse_string(JSON.stringify(again))
 ck(C.valid(roundtrip.sources.a) and JSON.stringify(roundtrip,"",true)==JSON.stringify(JSON.parse_string(JSON.stringify(C.react(JSON.parse_string(JSON.stringify([prior,follow]))))),"",true),"self-contained JSON without runtime registry")
 var p:Dictionary={"base":"CAPABILITY_CAST","carrier":"ball","mix":m,"materialize":true,"structural":true,"reaction_interval":4,"payload":[{"kind":"damage","share":100}]}
 var compiled:=P.compile(p)
 ck(not compiled.is_empty() and compiled.get("structural",false),"typed recipe")
 ck(P.same_recipe(compiled,P.compile(P.graph_for(compiled))),"graph roundtrip")
 var old:=p.duplicate();old.erase("structural")
 ck(not P.same_recipe(p,old),"distinct versioned recipe")
 var invalid:=p.duplicate();invalid.erase("materialize")
 ck(P.compile(invalid).is_empty(),"structure cannot bypass material capability")
 print("STRUCTURAL_CORE checks=",checks," failed=",failed," stages=",staged.size()," final=",mat)
 quit(0 if failed==0 else 1)
