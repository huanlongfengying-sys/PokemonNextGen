extends AcceptDialog
## Two-sided inventory view; no merchant stock or currency is owned here.
const T=preload("res://runtime/ecology/ecology_trainer.gd")
const UI=preload("res://runtime/ecology/ecology_player_ui.gd")
var game
var world
var uid:=""
var want:OptionButton
var offer:OptionButton
var amount:SpinBox
var offered:SpinBox
var quote:Label
var exchange_button:Button
var stamp:=[]
func _ready():
 title="\u5c45\u6c11\u4ea4\u6613";ok_button_text="\u5173\u95ed";theme=UI.compact_theme()
 var panel:=VBoxContainer.new();panel.custom_minimum_size=Vector2(420,0);add_child(panel)
 var columns:=HBoxContainer.new();panel.add_child(columns)
 for i in range(2):
  var col:=VBoxContainer.new();col.size_flags_horizontal=Control.SIZE_EXPAND_FILL;columns.add_child(col)
  var label:=Label.new();label.text="\u5c45\u6c11\u63d0\u4f9b" if i==0 else "\u73a9\u5bb6\u63d0\u4f9b";col.add_child(label)
  var select:=OptionButton.new();select.size_flags_horizontal=Control.SIZE_EXPAND_FILL;col.add_child(select)
  var qty:=SpinBox.new();qty.min_value=1;qty.max_value=999;qty.value=1;col.add_child(qty)
  select.item_selected.connect(func(_index):refresh_quote())
  qty.value_changed.connect(func(_value):refresh_quote())
  if i==0:want=select;amount=qty
  else:offer=select;offered=qty
 quote=Label.new();quote.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;panel.add_child(quote)
 exchange_button=Button.new();exchange_button.text="\u786e\u8ba4\u4ea4\u6613";panel.add_child(exchange_button)
 exchange_button.pressed.connect(commit)
 set_process(false);visibility_changed.connect(func():set_process(visible))
func open_for(g,actor:String):
 game=g;world=g.ecology;uid=actor;stamp=[];rebuild();popup_centered()
func choose_id(select:OptionButton)->String:
 return str(select.get_item_metadata(select.selected)) if select.selected>=0 else ""
func fill(select:OptionButton,owner:String,buy:bool):
 var previous:=choose_id(select);select.clear()
 select.add_item("\u65e0");select.set_item_metadata(0,"")
 var b=T.bag(world,owner)
 if b==null:return
 var ids:Array=b.counts.keys();ids.sort()
 for id in ids:
  var price:=T.trade_price(world,id,buy)
  if price<=0:continue
  var art:=UI.item_icon(id)
  var name:String=world.individual.catalog.display_name("items",id)+" x"+str(b.quantity(id))+" ("+str(price)+")"
  if art!=null:select.add_icon_item(art,name)
  else:select.add_item(name)
  var i:=select.item_count-1;select.set_item_metadata(i,id)
  if id==previous:select.select(i)
func rebuild():
 if world==null:return
 var actor:Dictionary=world.animals.get(uid,{})
 if actor.is_empty():hide();return
 var owner:String=world.HumanNPC.owner(actor)
 fill(want,owner,true);fill(offer,T.PLAYER,false);refresh_quote()
 stamp=state_stamp(owner)
func state_stamp(owner:String)->Array:
 return [world.trainers.get(T.PLAYER,{}).duplicate(true),world.trainers.get(owner,{}).duplicate(true)]
func current_quote()->Dictionary:
 if world==null or game==null or world!=game.ecology:return {"ok":false,"reason":"unavailable"}
 var a:=choose_id(want);var b:=choose_id(offer)
 return T.trade_quote(world,game.cell,uid,a,int(amount.value) if a!="" else 0,b,int(offered.value) if b!="" else 0)
func refresh_quote():
 if quote==null:return
 var q:=current_quote()
 amount.editable=choose_id(want)!="";offered.editable=choose_id(offer)!=""
 exchange_button.disabled=not q.ok
 var balance:int=T.money(world,T.PLAYER) if world!=null else 0
 var net:int=q.get("net",0)
 var msg:="\u652f\u4ed8 "+str(net) if net>0 else "\u6536\u5165 "+str(-net) if net<0 else "\u7b49\u503c\u4ea4\u6362"
 var reason:String={"biology_busy":"\u7b49\u5f85\u7ed3\u7b97","unavailable":"\u5c45\u6c11\u4e0d\u5728\u9644\u8fd1\u6216\u6b63\u5728\u5de5\u4f5c","invalid_offer":"\u8bf7\u9009\u62e9\u7269\u54c1","not_tradeable":"\u8be5\u7269\u54c1\u4e0d\u53ef\u4ea4\u6613","insufficient_money":"\u4e00\u65b9\u8d44\u91d1\u4e0d\u8db3","insufficient_stock":"\u5e93\u5b58\u6216\u80cc\u5305\u7a7a\u95f4\u4e0d\u8db3"}.get(q.reason,q.reason)
 quote.text="\u73b0\u91d1 "+str(balance)+"   |   "+msg+("\n"+reason if not q.ok else "")
func commit():
 var a:=choose_id(want);var b:=choose_id(offer)
 var r:=T.trade(world,game.cell,uid,a,int(amount.value) if a!="" else 0,b,int(offered.value) if b!="" else 0)
 rebuild()
 if r.ok:quote.text+="\n\u4ea4\u6613\u6210\u529f"
var elapsed:=0.0
func _process(delta:float):
 if game==null or world!=game.ecology or not game.region_pending.is_empty():hide();return
 elapsed+=delta
 if elapsed<0.25:return
 elapsed=0.0
 var actor:Dictionary=world.animals.get(uid,{})
 if actor.is_empty():hide();return
 var owner:String=world.HumanNPC.owner(actor)
 var next:=state_stamp(owner)
 if next!=stamp:rebuild()
 else:refresh_quote()

