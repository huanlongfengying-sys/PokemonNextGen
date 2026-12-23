extends SceneTree
const M=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
func _initialize():call_deferred("run")
func run():
 var src:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://qa_reports/partner_natural_life_branches_1313.json")).branches
 var bad:=0;var born:=0;var pairs:=0;var old_us:=0;var new_us:=0
 for id in src:
  var a:Dictionary=src[id].duplicate(true);var b:Dictionary=src[id].duplicate(true)
  var x:=M.Ledger.new(a,id);var y:=M.Ledger.new(b,id)
  x.set_meta("exact_full_candidate_sort",false);y.set_meta("exact_full_candidate_sort",true)
  var i:=M.index(a);var j:=M.index(b);var bx:Dictionary={};var by:Dictionary={}
  for uid in a.animals:bx[uid]=20;by[uid]=20
  var prior:=int(a.totals.births);var start:=Time.get_ticks_usec();var count:=M.breed(a,x,id,i,20,bx);old_us+=Time.get_ticks_usec()-start
  start=Time.get_ticks_usec();var other:=M.breed(b,y,id,j,20,by);new_us+=Time.get_ticks_usec()-start
  var equal:bool=JSON.stringify(a,"",true)==JSON.stringify(b,"",true) and x.rng.state==y.rng.state and bx==by and count==other
  var active:int=a.animals.values().filter(func(v):return v.has("cohort_pair")).size();pairs+=active;born+=int(a.totals.births)-prior;bad+=int(not equal)
  print("BREED_REACH ",id," equal=",equal," born=",count," active_pair_members=",active," rng=",x.rng.state)
 print("BREED_REACH_TOTAL ",JSON.stringify({"regions":src.size(),"mismatch":bad,"births":born,"pair_members":pairs,"old_us":old_us,"new_us":new_us}));quit(0 if bad==0 else 1)
