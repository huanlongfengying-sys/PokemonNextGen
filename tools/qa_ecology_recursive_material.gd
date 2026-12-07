extends SceneTree
const G=preload("res://runtime/ecology/ecology_material_graph.gd")
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
const S=preload("res://runtime/ecology/ecology_visual_semantics.gd")
const C=P.Payload.Chemistry
var checks:=0
var failed:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
 checks+=1
 if not ok:failed+=1;print("RECURSIVE_FAIL ",label)
func run()->void:
 var atlas=load("res://runtime/ecology/ecology_skill_atlas.gd").new()
 for k in C.Properties.TABLE:
  var d:=G.descriptor(k);ck(not d.is_empty(),"registered material "+k)
  var props:=C.Properties.properties({k:100})
  ck(props.size()==C.Properties.LIMITS.size(),"all physical metrics "+k)
  for row in G.layers({k:100},"ball"):ck(atlas.frame(row.art,0)!=null,"reused atlas "+row.art)
 var nodes:=G.NODES.duplicate(true)
 nodes["future_a"]={"inputs":{"charged_fiber":2,"steam":1},"set":{"fracture":73}}
 nodes["future_b"]={"inputs":{"future_a":3,"ice":1}}
 nodes["future_c"]={"inputs":{"future_b":7,"smoke":1}}
 var d:=G.resolve("future_c",G.BASIS,nodes,{})
 ck(not d.is_empty() and d.channels.size()>=5,"unknown nested descriptor without renderer edit")
 ck(d.channels.has("VFX_SMOKE") and d.channels.has("VFX_STEAM") and d.channels.has("ELECTRIC") and d.channels.has("BUG") and d.channels.has("ICE"),"all nested channels retained")
 var sum:=0.0
 for v in d.channels.values():sum+=v
 ck(is_equal_approx(sum,100.0),"recursive normalized visual shares")
 nodes["loop_a"]={"inputs":{"loop_b":1}}
 nodes["loop_b"]={"inputs":{"loop_a":1}}
 ck(G.resolve("loop_a",G.BASIS,nodes,{}).is_empty(),"recursive cycle rejected")
 ck(G.resolve("undefined",G.BASIS,nodes,{}).is_empty(),"unknown leaf rejected")
 var m:Dictionary={"smoke":7,"steam":13,"charged_water":36,"frozen_fiber":44}
 var visual:=S.describe({"visual_materials":m},"cloud","flight")
 var arts:Array=visual.components.map(func(row):return row.art)
 ck("VFX_SMOKE" in arts and "VFX_STEAM" in arts and "ELECTRIC" in arts and "WATER" in arts and "ICE" in arts and "BUG" in arts,"minority channels preserved")
 ck(not visual.gas and not visual.burst,"mixed phase not replaced by one gas or explosion")
 var reversed:Dictionary={}
 var keys:Array=m.keys();keys.reverse()
 for k in keys:reversed[k]=m[k]
 ck(S.describe({"visual_materials":m},"cloud","flight")==S.describe({"visual_materials":reversed},"cloud","flight"),"insertion-independent derived result")
 var stages:=C.stages_from({"liquid":40,"fiber":40,"charge":20})
 for s in stages:ck(C.total(s)==100,"paid material conservation every recursive stage")
 ck(stages.size()>=3 and stages.back().has("charged_fiber"),"reaction product re-enters next physical stage")
 var curves:=C.material_curves({"liquid":40,"fiber":40,"charge":20},4)
 ck(curves.has("material_fluidity") and curves.material_fluidity.curve.size()==stages.size() and curves.material_fluidity.curve[0]!=curves.material_fluidity.curve.back(),"new property changes along real staged reaction")
 var rule_sources:Dictionary={"a":{"charge":20},"b":{"wet_fiber":20}}
 var rules:Array=[{"a":{"min":{"emission":90},"max":{"density":10}},"b":{"family":"fiber","min":{"fluidity":20,"opacity":40}},"out":"charged_fiber"}]
 var events:=C.Properties.convert(rule_sources,C.count,C.transform,0,rules)
 ck(events.size()==1 and rule_sources.a=={"charged_fiber":20} and rule_sources.b=={"charged_fiber":20},"new derived-property selector uses authoritative per-owner transforms")
 ck(C.Properties.family("frozen_organic")=="biomass" and C.Properties.family("charged_fiber")=="fiber","recursive substrate lineage")
 ck(not C.Properties.matches("charge",{"max":{"undefined_property":100}}),"unknown property rejected")
 var p:=C.Properties.properties(m);p.material_density=-100
 ck(C.Properties.properties(m).material_density>=0,"property cache cannot be corrupted by caller")
 print("RECURSIVE_MATERIAL checks=",checks," failed=",failed," channels=",arts," stages=",stages.size())
 quit(0 if failed==0 else 1)
