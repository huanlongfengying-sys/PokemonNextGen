extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const P=preload("res://runtime/ecology/ecology_render_publication.gd")
func _initialize():call_deferred("run")
func run():
 var w:=S.create_at_epoch("7,5",0)
 if w==null:quit(2);return
 var a:=P.new();var b:=P.new();a.delta_rows_enabled=false
 a.capture(w);b.capture(w)
 var id:Variant=w.resources.keys()[0];var other:Variant=w.resources.keys()[1]
 var old:Dictionary=b.model.resources[other]
 var same:=true;var ref_us:=0;var delta_us:=0
 for i in range(8):
  w.resources[id].stock=int(w.resources[id].stock)+1
  var t:=Time.get_ticks_usec();a.capture(w);ref_us+=Time.get_ticks_usec()-t
  t=Time.get_ticks_usec();b.capture(w);delta_us+=Time.get_ticks_usec()-t
  for k in P.TABLES:same=same and a.model.get(k)==b.model.get(k)
  same=same and is_same(old,b.model.resources[other]) and not is_same(w.resources[id],b.model.resources[id])
 print("RENDER_ROW_DELTA ",JSON.stringify({"same":same,"changed_rows":b.copied_rows,"reused_rows":b.reused_rows,"reference_us":ref_us,"delta_us":delta_us}))
 quit(0 if same and b.copied_rows==8 else 1)

