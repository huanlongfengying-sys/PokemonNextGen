extends "res://tools/qa_building_components_dec10.gd"
const Region=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const Transfer=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
func run()->void:
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 var w=g.ecology;var p:=site(g)
 check(p.x>=0,"clear formal egg site")
 if p.x<0:result();return
 var h:Dictionary=g.native_avatar.body(g)
 var mom:String=w.spawn("RATTATA",p+Vector2i.RIGHT*2,"FEMALE",false,[],true)
 var dad:String=w.spawn("RATTATA",p+Vector2i.DOWN*2,"MALE",false,[],true)
 var egg:String=w.spawn("RATTATA",p,"FEMALE",true,[mom,dad],true)
 check(not [mom,dad,egg].has(""),"native egg and parents")
 if [mom,dad,egg].has(""):result();return
 w.die(w.animals[mom],"fixture");w.die(w.animals[dad],"fixture")
 check(stand(g,p+Vector2i.LEFT),"actual stance at egg")
 h.energy=100.0
 var bag=T.bag(w,T.PLAYER);bag.add("POKEBALL",2);w.trainers[T.PLAYER].bag=bag.snapshot()
 var prior:int=bag.quantity("POKEBALL")
 var input:=InputEventKey.new();input.pressed=true;input.keycode=KEY_F
 g.get_viewport().push_input(input,true);await process_frame
 var selected:=-1
 for i in range(g.trainer_menu_rows.size()):
  var r:Dictionary=g.trainer_menu_rows[i]
  if r.get("kind")=="field_adopt":selected=i;break
 check(selected>=0 and g.trainer_menu.visible,"real F menu shows adoption")
 if selected<0:root.remove_child(g);g.free();result();return
 g.trainer_menu.hide();g.trainer_context_selected(selected)
 var a:Dictionary=w.animals[egg]
 check(w.Trainer.incubating(a) and a.trainer_id==T.PLAYER,"real menu adopts egg")
 if not w.Trainer.incubating(a):root.remove_child(g);g.free();result();return
 g.player_party_refresh()
 var hidden:=false
 for slot in g.player_party_row.get_children():
  if slot is VBoxContainer and slot.get_child_count()>0:
   var pick:Button=slot.get_child(0)
   if pick.get_meta("party_uid","")==egg:
    hidden=pick.text=="蛋" and pick.disabled and slot.get_child(1).disabled and pick.tooltip_text.begins_with("孵化剩余")
 check(hidden,"party UI hides genes and disables combat orders")
 check(g.trainer_battle_member()!=egg,"egg excluded from battle member")
 check(T.bag(w,T.PLAYER).quantity("POKEBALL")==prior-1,"one ball reserved by actual menu")
 var first:String=g.region_active
 var second:String=Region.Atlas.neighbor(first,Vector2i.RIGHT)
 var d:=Region.create_at_epoch(second,Region.clock(w))
 check(d!=null,"native adjacent region")
 if d==null:root.remove_child(g);g.free();result();return
 var entry:=Vector2i(-1,-1)
 for y in range(d.map_height):
  var q:Vector2i=Vector2i(d.RegionalMigration.edge_margin(d,h,Vector2i.LEFT),y)
  if d.SpatialMotion.landing_clear(d,h,q):entry=q;break
 var exit:=Vector2i(-1,-1)
 for y in range(w.map_height):
  var q:=Vector2i(w.map_width-1-w.RegionalMigration.edge_margin(w,h,Vector2i.RIGHT),y)
  if stand(g,q):exit=q;break
 check(exit.x>=0 and entry.x>=0,"legal real avatar boundary")
 if exit.x<0 or entry.x<0:root.remove_child(g);g.free();result();return
 # No UI transport shortcuts: detached canonical region transaction.
 var tx:=Transfer.prepare(w,d,first,second,"trainer",h.uid,entry,exit,g.region_known_ids())
 check(tx.ok,"real region transaction "+str(tx.get("reason","")))
 if tx.ok:
  var b:Dictionary=tx.destination.animals.get(egg,{})
  check(not tx.source.animals.has(egg) and tx.destination.Trainer.incubating(b) and b.iv==a.iv and b.parents==a.parents and b.stage_age==a.stage_age,"only one live UID crosses region")
  check(tx.destination.Trainer.bag(tx.destination,T.PLAYER).quantity("POKEBALL")==prior-1,"reserved ball follows player once")
  check(Region.restore_native(second,tx.destination.snapshot(),g.region_known_ids())!=null,"native destination restores egg")
 root.remove_child(g);g.free();result()

