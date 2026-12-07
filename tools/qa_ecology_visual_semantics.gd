extends SceneTree
const S=preload("res://runtime/ecology/ecology_visual_semantics.gd")
const P=preload("res://runtime/ecology/ecology_skill_program.gd")
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,label:String)->void:
 checks+=1
 if not ok:failures+=1;print("SEMANTIC_FAIL ",label)
func run()->void:
 var rng:=RandomNumberGenerator.new();rng.seed=6202612
 var compiled:=0
 for i in range(180):
  var shape:String=["ball","line","cloud","net"][i%4]
  var a:String=P.TYPES[i%P.TYPES.size()]
  var b:String=P.TYPES[(i+7)%P.TYPES.size()]
  var recipe:=P.compile({"base":"CAPABILITY_CAST","carrier":shape,"mix":{a:60,b:40},"payload":[{"kind":"damage","share":100}]})
  if recipe.is_empty():continue
  compiled+=1
  var renamed:=recipe.duplicate(true);renamed.base="FUTURE_UNKNOWN_SKILL"
  for stage in ["charge","flight","impact","release","field"]:
   ck(S.describe(recipe,shape,stage)==S.describe(renamed,shape,stage),"name-independent "+shape+" "+stage)
  for actual in ["ball","line","cloud","net"]:
   ck(S.describe(recipe,actual,"flight").form==actual,"actual carrier overrides original")
 var body={"base":"FUTURE_BODY_CAST","carrier":"part_contact","mix":{"NORMAL":100},"visual_part":"mouth"}
 var swipe:=body.duplicate();swipe.visual_part="claw"
 ck(S.describe(body,"","impact").art=="VFX_FLASH" and S.describe(swipe,"","impact").art=="VFX_SLASH","runtime limb changes same invented recipe")
 ck(S.suppress(swipe,"ball","charge") and S.suppress(swipe,"ball","release"),"no contact blast")
 var hot:=swipe.duplicate();hot.mix={"FIRE":100}
 ck(S.describe(hot,"","impact").art=="VFX_FLAME" and S.describe(hot,"","impact").particle=="VFX_FLAME","same limb with changed energy")
 var cases={"steam":"VFX_STEAM","charged_water":"ELECTRIC","ice":"ICE","smoke":"VFX_SMOKE","charged_fiber":"ELECTRIC","frozen_organic":"ICE","dust":"GROUND"}
 for k in cases:
  var r={"mix":{"NORMAL":100},"visual_materials":{k:100}}
  var profile:=S.describe(r,S.material_form(r.visual_materials,"ball"),"fusion")
  ck(profile.art==cases[k] and not profile.burst,"actual product "+k)
 ck(S.describe({"carrier":"self_space","mix":{"PSYCHIC":100}},"ball","space").art=="VFX_RING","space transition is not fusion")
 var proof={"part_contact":{"part":"wing","age":4}}
 var view:=S.receipt_program(body,proof)
 ck(view.visual_part=="wing" and body.visual_part=="mouth","read-only actual contact proof")
 print("VISUAL_SEMANTICS checks=",checks," failed=",failures," compiled_inventions=",compiled)
 quit(0 if failures==0 and compiled>=40 else 1)
