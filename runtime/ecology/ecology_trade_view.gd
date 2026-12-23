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
var purchase_site:OptionButton
var purchase_button:Button
var sale_item:OptionButton
var sale_qty:SpinBox
var sale_button:Button
var facility_status:Label
var stamp:=[]
var order_panel:VBoxContainer
var order_item:OptionButton
var order_qty:SpinBox
var order_status:Label
var order_button:Button
var cancel_order:Button
var hire_panel:VBoxContainer
var hire_site:OptionButton
var hire_qty:SpinBox
var hire_wage:OptionButton
var hire_rate:SpinBox
var hire_status:Label
var hire_button:Button
var cancel_hire:Button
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
 var purchase_row:=HBoxContainer.new();panel.add_child(purchase_row)
 purchase_site=OptionButton.new();purchase_site.size_flags_horizontal=Control.SIZE_EXPAND_FILL;purchase_row.add_child(purchase_site)
 purchase_button=Button.new();purchase_button.text="采购入库";purchase_row.add_child(purchase_button)
 purchase_site.item_selected.connect(func(_i):refresh_sale_items();refresh_quote())
 purchase_button.pressed.connect(commit_purchase)
 var sale_row:=HBoxContainer.new();panel.add_child(sale_row)
 sale_item=OptionButton.new();sale_item.size_flags_horizontal=Control.SIZE_EXPAND_FILL;sale_row.add_child(sale_item)
 sale_qty=SpinBox.new();sale_qty.min_value=1;sale_qty.max_value=999;sale_qty.value=1;sale_row.add_child(sale_qty)
 sale_button=Button.new();sale_button.text="\u4ed3\u5e93\u76f4\u552e";sale_row.add_child(sale_button)
 facility_status=Label.new();facility_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;panel.add_child(facility_status)
 sale_item.item_selected.connect(func(_i):refresh_quote())
 sale_qty.value_changed.connect(func(_n):refresh_quote())
 sale_button.pressed.connect(commit_sale)
 order_panel=VBoxContainer.new();panel.add_child(order_panel)
 var heading:=Label.new();heading.text="\u5546\u4eba\u4f9b\u8d27\u59d4\u6258";order_panel.add_child(heading)
 var controls:=HBoxContainer.new();order_panel.add_child(controls)
 order_item=OptionButton.new();order_item.size_flags_horizontal=Control.SIZE_EXPAND_FILL;controls.add_child(order_item)
 order_qty=SpinBox.new();order_qty.min_value=1;order_qty.max_value=8;order_qty.value=1;controls.add_child(order_qty)
 order_button=Button.new();order_button.text="\u59d4\u6258";controls.add_child(order_button)
 cancel_order=Button.new();cancel_order.text="\u53d6\u6d88";controls.add_child(cancel_order)
 order_status=Label.new();order_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;order_panel.add_child(order_status)
 order_button.pressed.connect(request_order)
 cancel_order.pressed.connect(cancel_request)
 order_panel.hide()
 hire_panel=VBoxContainer.new();panel.add_child(hire_panel)
 var hire_heading:=Label.new();hire_heading.text="\u4ea7\u4e1a\u96c7\u4f63\u00b7\u8fdb\u6599";hire_panel.add_child(hire_heading)
 var hire_controls:=HBoxContainer.new();hire_panel.add_child(hire_controls)
 hire_site=OptionButton.new();hire_site.size_flags_horizontal=Control.SIZE_EXPAND_FILL;hire_controls.add_child(hire_site)
 hire_qty=SpinBox.new();hire_qty.min_value=1;hire_qty.max_value=8;hire_qty.value=1;hire_controls.add_child(hire_qty)
 hire_button=Button.new();hire_button.text="\u96c7\u4f63";hire_controls.add_child(hire_button)
 cancel_hire=Button.new();cancel_hire.text="\u89e3\u9664";hire_controls.add_child(cancel_hire)
 var wage_controls:=HBoxContainer.new();hire_panel.add_child(wage_controls)
 var wage_label:=Label.new();wage_label.text="\u6bcf\u6b21\u62a5\u916c";wage_controls.add_child(wage_label)
 hire_wage=OptionButton.new();hire_wage.size_flags_horizontal=Control.SIZE_EXPAND_FILL;wage_controls.add_child(hire_wage)
 hire_rate=SpinBox.new();hire_rate.min_value=1;hire_rate.max_value=3;hire_rate.value=1;wage_controls.add_child(hire_rate)
 hire_status=Label.new();hire_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;hire_panel.add_child(hire_status)
 hire_site.item_selected.connect(func(_i):refresh_wage_choice())
 hire_wage.item_selected.connect(func(_i):refresh_wage_status())
 hire_qty.value_changed.connect(func(_n):refresh_wage_status())
 hire_rate.value_changed.connect(func(_n):refresh_wage_status())
 hire_button.pressed.connect(hire_worker);cancel_hire.pressed.connect(cancel_worker);hire_panel.hide()
 set_process(false);visibility_changed.connect(func():set_process(visible))
func open_for(g,actor:String):
 game=g;world=g.ecology;uid=actor;stamp=[];last_inputs.clear();last_event=null;rebuild();reset_size();popup_centered(Vector2i(452,245+95*int(order_panel.visible)+135*int(hire_panel.visible)))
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
 fill(want,owner,true);fill(offer,T.PLAYER,false);refresh_purchase_sites();refresh_sale_items();refresh_quote();refresh_order(actor);refresh_hire(actor)
 stamp=state_stamp(owner)
func state_stamp(owner:String)->Array:
 var payroll:Array=[]
 var actor:Dictionary=world.animals.get(uid,{})
 if not actor.is_empty():
  var query:Dictionary={}
  for r in world.HumanNPC.employment_sites(world,actor):payroll.append([r.id,world.HumanNPC.payroll_stock(world,r,query)])
 var facilities:Array=[]
 for i in range(purchase_site.item_count):
  var r:Dictionary=world.resources.get(str(purchase_site.get_item_metadata(i)),{})
  facilities.append(r.get("building",{}).get("storage",{}).duplicate(true))
 var mind:Dictionary=actor.get("human_mind",{})
 return [game.cell,world.native_ground_static_epoch,payroll,facilities,T.money(world,T.PLAYER),T.money(world,owner),world.trainers.get(T.PLAYER,{}).get("bag",{}).duplicate(),world.trainers.get(owner,{}).get("bag",{}).duplicate(),mind.get("procurement",{}).duplicate(true),mind.get("employment",{}).duplicate()]
func refresh_purchase_sites():
 var prior:=choose_id(purchase_site);purchase_site.clear()
 var B=world.Entities.Buildings
 for id in world.indexed_resource_ids("structure",game.cell,1):
  var r:Dictionary=world.resources[id]
  if B.upper(r) or not B.live(world,r) or r.building.get("builder","")!=T.PLAYER or B.storage_capacity(B.type_of(r))<=0 or B.TYPES[B.type_of(r)].get("belt",false) or not B.near(world,r,game.cell):continue
  purchase_site.add_item(B.TYPES[B.type_of(r)].name+" "+str(r.cell));var i:=purchase_site.item_count-1;purchase_site.set_item_metadata(i,id)
  if id==prior:purchase_site.select(i)
 purchase_site.visible=purchase_site.item_count>0;purchase_button.visible=purchase_site.visible
func refresh_sale_items():
 var prior:=choose_id(sale_item);sale_item.clear()
 var r:Dictionary=world.resources.get(choose_id(purchase_site),{})
 var stock:Dictionary=r.get("building",{}).get("storage",{})
 var ids:Array=stock.keys();ids.sort()
 for id in ids:
  if T.trade_price(world,id,false)<=0:continue
  sale_item.add_item(world.individual.catalog.display_name("items",id)+" x"+str(stock[id]));var i:=sale_item.item_count-1;sale_item.set_item_metadata(i,id)
  if id==prior:sale_item.select(i)
 sale_item.get_parent().visible=purchase_site.visible
 facility_status.visible=purchase_site.visible
func current_quote()->Dictionary:
 if world==null or game==null or world!=game.ecology:return {"ok":false,"reason":"unavailable"}
 var a:=choose_id(want);var b:=choose_id(offer)
 return T.trade_quote(world,game.cell,uid,a,int(amount.value) if a!="" else 0,b,int(offered.value) if b!="" else 0)
func refresh_quote():
 if quote==null:return
 var q:=current_quote()
 amount.editable=choose_id(want)!="";offered.editable=choose_id(offer)!=""
 exchange_button.disabled=not q.ok
 if purchase_site!=null:
  var site:Dictionary=world.resources.get(choose_id(purchase_site),{})
  var Accounts=world.LegacyWorld.Accounts
  var buy:Dictionary=Accounts.facility_trade_quote(world,game.cell,uid,site,choose_id(want),int(amount.value),true)
  var sell:Dictionary=Accounts.facility_trade_quote(world,game.cell,uid,site,choose_id(sale_item),int(sale_qty.value),false)
  purchase_button.disabled=choose_id(offer)!="" or choose_id(want)=="" or not buy.ok
  sale_button.disabled=choose_id(sale_item)=="" or not sell.ok
  facility_status.text="\u91c7\u8d2d\u5165\u5e93: "+("\u652f\u51fa "+str(buy.net) if buy.ok else str(buy.reason))+"  |  \u76f4\u552e: "+("\u6536\u5165 "+str(-sell.net) if sell.ok else str(sell.reason))
 var balance:int=T.money(world,T.PLAYER) if world!=null else 0
 var net:int=q.get("net",0)
 var msg:="\u652f\u4ed8 "+str(net) if net>0 else "\u6536\u5165 "+str(-net) if net<0 else "\u7b49\u503c\u4ea4\u6362"
 var reason:String={"biology_busy":"\u7b49\u5f85\u7ed3\u7b97","unavailable":"\u5c45\u6c11\u4e0d\u5728\u9644\u8fd1\u6216\u6b63\u5728\u5de5\u4f5c","invalid_offer":"\u8bf7\u9009\u62e9\u7269\u54c1","not_tradeable":"\u8be5\u7269\u54c1\u4e0d\u53ef\u4ea4\u6613","insufficient_money":"\u4e00\u65b9\u8d44\u91d1\u4e0d\u8db3","insufficient_stock":"\u5e93\u5b58\u6216\u80cc\u5305\u7a7a\u95f4\u4e0d\u8db3"}.get(q.reason,q.reason)
 quote.text="\u73b0\u91d1 "+str(balance)+"   |   "+msg+("\n"+reason if not q.ok else "")
func refresh_order(actor:Dictionary):
 var items:Array=world.HumanNPC.procurement_items(world,actor)
 order_panel.visible=not items.is_empty()
 if items.is_empty():return
 var prior:=choose_id(order_item)
 order_item.clear()
 for id in items:
  order_item.add_item(world.individual.catalog.display_name("items",id))
  var i:=order_item.item_count-1
  order_item.set_item_metadata(i,id)
  if id==prior:order_item.select(i)
 var order:Dictionary=actor.human_mind.get("procurement",{})
 order_button.disabled=not order.is_empty()
 cancel_order.disabled=order.is_empty()
 if order.is_empty():order_status.text="\u6309\u5b9e\u9645\u8d44\u6e90\u91c7\u96c6\uff0c\u5230\u8d27\u540e\u518d\u4ea4\u6613\uff0c\u4e0d\u9884\u6263\u8d39\u7528"
 else:
  var n:int=T.bag(world,world.HumanNPC.owner(actor)).quantity(order.item)
  order_status.text=world.individual.catalog.display_name("items",order.item)+" "+str(mini(n,int(order.quantity)))+"/"+str(int(order.quantity))+(" \u5df2\u5230\u8d27" if n>=int(order.quantity) else " \u91c7\u96c6\u4e2d")
func refresh_hire(actor:Dictionary):
 var rows:Array=world.HumanNPC.employment_sites(world,actor)
 var contract:Dictionary=actor.human_mind.get("employment",{})
 hire_panel.visible=not rows.is_empty() or not contract.is_empty()
 if not hire_panel.visible:return
 var prior:=choose_id(hire_site);hire_site.clear()
 var B=world.Entities.Buildings
 for r in rows:
  hire_site.add_item(B.TYPES[B.type_of(r)].name+" "+str(r.cell))
  var i:=hire_site.item_count-1;hire_site.set_item_metadata(i,r.id)
  if r.id==prior:hire_site.select(i)
 cancel_hire.disabled=contract.is_empty() or contract.has("issuer")
 refresh_wage_choice()
func refresh_wage_choice():
 if world==null or hire_wage==null:return
 var prior:=choose_id(hire_wage);hire_wage.clear()
 var r:Dictionary=world.resources.get(choose_id(hire_site),{})
 var stock:Dictionary=world.HumanNPC.payroll_stock(world,r)
 for item in world.HumanNPC.Brain.WAGE_GOODS:
  var available:int=stock[item]
  hire_wage.add_item(world.individual.catalog.display_name("items",item)+" / "+str(available))
  var i:=hire_wage.item_count-1;hire_wage.set_item_metadata(i,item)
  if item==prior:hire_wage.select(i)
 refresh_wage_status()
func refresh_wage_status():
 if world==null or hire_status==null:return
 var actor:Dictionary=world.animals.get(uid,{})
 var contract:Dictionary=actor.get("human_mind",{}).get("employment",{})
 var r:Dictionary=world.resources.get(choose_id(hire_site),{})
 var item:=choose_id(hire_wage)
 var required:=int(hire_qty.value)*int(hire_rate.value)
 var stock:int=world.HumanNPC.employment_wages(world,r,item)
 hire_button.disabled=not contract.is_empty() or r.is_empty() or stock<required
 hire_rate.editable=contract.is_empty();hire_qty.editable=contract.is_empty();hire_wage.disabled=not contract.is_empty()
 if contract.is_empty():hire_status.text="\u5b9e\u7269\u9884\u7559 "+str(required)+" / "+str(stock)+"\uff0c\u5b9e\u9645\u4f9b\u6599\u540e\u652f\u4ed8"
 else:hire_status.text="\u5269\u4f59 "+str(int(contract.remaining))+"\uff0c\u6bcf\u6b21 "+world.individual.catalog.display_name("items",world.HumanNPC.contract_wage(contract))+" x"+str(world.HumanNPC.contract_rate(contract))
func hire_worker():
 if world.HumanNPC.hire_supplier(world,game.cell,uid,choose_id(hire_site),int(hire_qty.value),choose_id(hire_wage),int(hire_rate.value)):rebuild()
 else:hire_status.text="\u96c7\u4f63\u5931\u8d25\uff1a\u62a5\u916c\u4e0d\u8db3\u6216\u5c45\u6c11\u5fd9\u788c"
func cancel_worker():
 if world.HumanNPC.cancel_employment(world,game.cell,uid):rebuild()
func request_order():
 if world.HumanNPC.request_procurement(world,game.cell,uid,choose_id(order_item),int(order_qty.value)):rebuild()
 else:order_status.text="\u59d4\u6258\u672a\u63a5\u53d7\uff1a\u9644\u8fd1\u65e0\u53ef\u91c7\u96c6\u8d44\u6e90\u6216\u5c45\u6c11\u5fd9\u788c"
func cancel_request():
 if world.HumanNPC.cancel_procurement(world,game.cell,uid):rebuild()
func commit_purchase():
 if game==null or world!=game.ecology or not game.region_pending.is_empty() or choose_id(offer)!="":return
 var item:=choose_id(want);var n:=int(amount.value)
 var result:Dictionary=world.LegacyWorld.Accounts.facility_trade(world,game.cell,uid,world.resources.get(choose_id(purchase_site),{}),item,n,true)
 if result.ok:
  game.live_save_dirty=true
 rebuild()
 if result.ok:quote.text+="\n采购入库成功" if result.get("deposited",false) else "\n采购完成，货物保留在背包"
func commit_sale():
 if game==null or world!=game.ecology or not game.region_pending.is_empty():return
 var result:Dictionary=world.LegacyWorld.Accounts.facility_trade(world,game.cell,uid,world.resources.get(choose_id(purchase_site),{}),choose_id(sale_item),int(sale_qty.value),false)
 rebuild()
 if result.ok:
  game.live_save_dirty=true;facility_status.text="\u4ed3\u5e93\u76f4\u552e\u5df2\u7ed3\u7b97\uff0c\u6536\u5165 "+str(-result.net)
func commit():
 var a:=choose_id(want);var b:=choose_id(offer)
 var requested:int=int(amount.value) if a!="" else 0
 var r:=T.trade(world,game.cell,uid,a,requested,b,int(offered.value) if b!="" else 0)
 if r.ok:game.live_save_dirty=true
 rebuild()
 if r.ok:quote.text+="\n\u4ea4\u6613\u6210\u529f"
var last_event:Variant=null
var last_inputs:Array=[]
var elapsed:=0.0
func _process(delta:float):
 if game==null or world!=game.ecology or not game.region_pending.is_empty():hide();return
 elapsed+=delta
 if elapsed<0.25:return
 elapsed=0.0
 var actor:Dictionary=world.animals.get(uid,{})
 if actor.is_empty():hide();return
 var owner:String=world.HumanNPC.owner(actor)
 var event:Variant=null if world.events.is_empty() else world.events.back()
 var inputs:Array=[game.cell,world.pos(actor.cell),world.minute,T.money(world,T.PLAYER),T.money(world,owner),world.biology_pending(),T.trade_owner(world,game.cell,uid),world.native_ground_static_epoch]
 if is_same(event,last_event) and inputs==last_inputs:return
 last_event=event;last_inputs=inputs
 var next:=state_stamp(owner)
 if next!=stamp:rebuild()
 else:refresh_quote()

