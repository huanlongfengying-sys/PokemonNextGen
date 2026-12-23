extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const P=preload("res://runtime/ecology/ecology_render_publication.gd")
func _initialize():call_deferred("run")
func run():
 var w:=S.create_at_epoch("7,5",0)
 if w==null:quit(2);return
 var p:=P.new();p.capture(w)
 for k in P.TABLES:
  var v:Variant=w.get(k);var c:Variant=p.model.get(k)
  var stamp:=Time.get_ticks_usec()
  for i in range(10):
   if v!=c:print("DIFF ",k)
  var eq:=float(Time.get_ticks_usec()-stamp)/10.0
  stamp=Time.get_ticks_usec()
  for i in range(10):
   var clone:Variant=v.duplicate(true)
  var dup:=float(Time.get_ticks_usec()-stamp)/10.0
  print("COPY_COST ",k," count ",v.size()," eq_us ",eq," duplicate_us ",dup)
 quit()

