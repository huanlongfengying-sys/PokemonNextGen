extends SceneTree
const T=preload("res://runtime/ecology/ecology_trainer.gd")
var count:=0
var fails:Array=[]
func ck(ok:bool,label:String):
 count+=1;print("PASS " if ok else "FAIL ",label)
 if not ok:fails.append(label)
func _initialize():call_deferred("run")
func give(w,owner:String,id:String,n:int):
 var b=T.bag(w,owner)
 if b==null or not b.add(id,n):return false
 w.trainers[owner].bag=b.snapshot();return true
func pick(select:OptionButton,id:String)->bool:
 for i in range(select.item_count):
  if select.get_item_metadata(i)==id:
   select.select(i);select.item_selected.emit(i);return true
 return false
func run():
 var g=load("res://runtime/formal_ecology.tscn").instantiate()
 g.autosave_enabled=false;g.ecology_clock_enabled=false
 root.add_child(g);await process_frame
 var w=g.ecology
 if not w.trainers.has(T.PLAYER):T.register(w,T.PLAYER,10)
 var uid:="";var at:Vector2i=g.cell
 for d in w.DIRS:
  var p:Vector2i=at+d*2
  if not w.walkable(p) or not w.SpatialMotion.player_clear(w,p,p):continue
  uid=w.spawn("HUMAN",p,"MALE",false,[],true)
  if uid!="" and T.trade_owner(w,at,uid)!="":break
  uid=""
 ck(uid!="","native NPC within player physical contact")
 if uid=="":g.queue_free();await process_frame;quit(1);return
 var a:Dictionary=w.animals[uid];var who:String=w.HumanNPC.owner(a)
 give(w,who,"POTION",3);give(w,T.PLAYER,"ECO_QUARTZ",10)
 w.trainers[T.PLAYER].money=1000;w.trainers[who].money=500
 g.ecology_view.sync_actors()
 await process_frame
 g.open_trade(uid)
 await process_frame
 var view=g.trade_view
 ck(is_instance_valid(view) and view.visible and g.primary_panel_open(),"formal trade dialog opens and integrates panel owner")
 if not is_instance_valid(view):g.queue_free();await process_frame;quit(1);return
 ck(pick(view.want,"POTION") and pick(view.offer,"ECO_QUARTZ"),"native goods displayed as real inventory with prices")
 view.amount.value=1;view.offered.value=1
 view.refresh_quote()
 ck(not view.exchange_button.disabled,"real affordable offer enables commit")
 var balance:int=T.money(w,T.PLAYER)
 var debit:int=T.trade_price(w,"POTION",true)-T.trade_price(w,"ECO_QUARTZ",false)
 if DisplayServer.get_name()!="headless":
  await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png("res://qa_reports/legacy_trade_gpu_dec11.png")
 view.exchange_button.pressed.emit()
 ck(T.bag(w,T.PLAYER).quantity("POTION")==1 and T.bag(w,who).quantity("POTION")==2 and T.bag(w,T.PLAYER).quantity("ECO_QUARTZ")==9 and T.bag(w,who).quantity("ECO_QUARTZ")==1 and T.money(w,T.PLAYER)==balance-debit,"actual UI commit pays and transfers once")
 view.amount.value=999
 view.refresh_quote()
 ck(view.exchange_button.disabled,"unaffordable stock disabled")
 g.close_player_panels()
 ck(not view.visible and not g.primary_panel_open(),"unified panel closing")
 g.queue_free();await process_frame
 print("TRADE_GPU_RESULT ",JSON.stringify({"checks":count,"failures":fails,"display":DisplayServer.get_name()}))
 quit(0 if fails.is_empty() else 1)

