extends AcceptDialog
const B=preload("res://runtime/ecology/ecology_buildings.gd")
const UI=preload("res://runtime/ecology/ecology_player_ui.gd")
var game
var world
var uid:=""
var item_id:=""
var list:ItemList
var amount:SpinBox
var deposit:Button
var withdraw:Button
var status:Label
var accounts:Label
var operation:OptionButton
var stamp:=""
var elapsed:=0.0
func _ready()->void:
	title="储物箱";ok_button_text="关闭";theme=UI.compact_theme()
	var panel:=PanelContainer.new();panel.add_theme_stylebox_override("panel",UI.compact_skin());add_child(panel)
	var col:=VBoxContainer.new();panel.add_child(col)
	status=Label.new();status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;col.add_child(status)
	accounts=Label.new();accounts.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;col.add_child(accounts)
	operation=OptionButton.new();col.add_child(operation)
	operation.item_selected.connect(func(i):
		if game==null or world!=game.ecology or not world.resources.has(uid):return
		game.building_action(world.resources[uid],"configure:"+str(i));refresh(true))
	list=ItemList.new();list.custom_minimum_size=Vector2(280,160);list.size_flags_vertical=Control.SIZE_EXPAND_FILL;list.fixed_icon_size=Vector2i(24,24);list.add_theme_color_override("font_color",Color("26374b"));list.add_theme_color_override("font_selected_color",Color("26374b"));list.add_theme_stylebox_override("panel",UI.compact_skin(Color("dde8f0"),3));col.add_child(list)
	list.item_selected.connect(func(i):item_id=str(list.get_item_metadata(i));refresh(true))
	var row:=HBoxContainer.new();col.add_child(row)
	var n:=Label.new();n.text="数量";row.add_child(n)
	amount=SpinBox.new();amount.min_value=1;amount.max_value=999;amount.value=1;row.add_child(amount)
	deposit=Button.new();deposit.text="存入";row.add_child(deposit);deposit.pressed.connect(func():game.queue_storage(uid,item_id,int(amount.value),true))
	withdraw=Button.new();withdraw.text="取出";row.add_child(withdraw);withdraw.pressed.connect(func():game.queue_storage(uid,item_id,int(amount.value),false))
	amount.value_changed.connect(func(_n):refresh(true))
	hide()
func open_for(g,id:String)->void:
	game=g;world=g.ecology;uid=id;item_id="";stamp="";refresh(true);UI.dock_dialog(self,Vector2i(350,340))
func refresh(force:bool=false)->void:
	if game==null or world==null or world!=game.ecology or not world.resources.has(uid) or not B.near(world,world.resources[uid],game.cell):hide();return
	var box:Dictionary=world.resources[uid].building.storage
	var bag:Dictionary=world.trainers.get(world.Trainer.PLAYER,{}).get("bag",{})
	var wear:Dictionary=world.resources[uid].building.get("wear",{})
	var reserved:Dictionary={}
	for id in world.HumanNPC.Brain.WAGE_GOODS:
		var n:int=world.HumanNPC.reserved_wages(world,world.resources[uid],"",id)
		if n>0:reserved[id]=n
	var r:Dictionary=world.resources[uid]
	var retail:bool=B.TYPES[B.type_of(r)].get("setting_group","")=="retail" and r.building.get("builder","")==world.Trainer.PLAYER
	var balance:int=world.Trainer.money(world,world.Trainer.PLAYER)
	var account:Dictionary=world.LegacyWorld.Accounts.report(world,uid)
	var tail:String=str(account)
	var key:=str(box)+str(bag)+str(wear)+str(game.player_equipment.wear)+str(game.build_pending)+str(reserved)+str(r.building.get("setting",0))+str(balance)+tail
	if not force and stamp==key:return
	stamp=key
	var ids:=bag.keys().filter(func(id):return B.accepts_storage(world,world.resources[uid],id))
	for id in box:
		if id not in ids:ids.append(id)
	ids.sort()
	list.clear()
	var idx:=-1
	for id in ids:
		var durability:=""
		if wear.has(id):durability=" · 箱内耐久 %d"%int(wear[id])
		elif game.player_equipment.wear.has(id):durability=" · 背包耐久 %d"%int(game.player_equipment.wear[id])
		list.add_item("%s   背包 %d  |  箱内 %d%s"%[world.individual.catalog.display_name("items",id),bag.get(id,0),box.get(id,0),durability],UI.item_icon(id));list.set_item_metadata(list.item_count-1,id)
		if item_id==id:idx=list.item_count-1
	if idx<0 and not ids.is_empty():idx=0
	if idx>=0:list.select(idx);item_id=str(list.get_item_metadata(idx))
	else:item_id=""
	title=B.TYPES[B.type_of(world.resources[uid])].name
	status.text="%s  %d / %d 类 · 保留装备原耐久"%[title,box.size(),B.storage_capacity(B.type_of(world.resources[uid]))]
	deposit.disabled=item_id=="" or not B.accepts_storage(world,world.resources[uid],item_id) or int(bag.get(item_id,0))<int(amount.value) or not game.build_pending.is_empty()
	accounts.visible=retail or account.deliveries>0 or account.purchases>0 or account.has("production");operation.visible=retail
	if retail:
		operation.clear()
		for opt in B.settings(r):operation.add_item(str(opt.label))
		operation.select(int(r.building.get("setting",0)))
		if item_id!="" and B.setting(r).get("retail",false):
			status.text+=" | 单价 "+str(world.Trainer.trade_price(world,item_id,false))
	if accounts.visible:
		accounts.text="实收 %d | 实付 %d | 净现金流 %d\n售出 %d 件 / %d 单 · 供货结算 %d 次"%[account.cash_in,account.cash_out,int(account.cash_in)-int(account.cash_out),account.sold,account.sales,account.deliveries]
		if not account.wages.is_empty():
			var paid:Array=[]
			for id in account.wages:paid.append(world.individual.catalog.display_name("items",id)+" x"+str(account.wages[id]))
			accounts.text+="\n实物工资 "+", ".join(paid)
		if account.has("production"):
			var production:Dictionary=account.production
			accounts.text+="\n生产批次 "+str(production.cycles)
			for k in ["inputs","outputs"]:
				var goods:Array=[]
				for id in production[k]:goods.append(world.individual.catalog.display_name("items",id)+" x"+str(production[k][id]))
				accounts.text+="\n"+("实耗 " if k=="inputs" else "产出 ")+", ".join(goods)
		accounts.text+="\n钱包 "+str(world.Trainer.money(world,world.Trainer.PLAYER))+" · 仅统计启用后实收实付，不等于完整利润"
	if not reserved.is_empty():
		var parts:Array=[]
		for id in reserved:parts.append(world.individual.catalog.display_name("items",id)+" x"+str(reserved[id]))
		status.text+=" | \u9884\u7559 "+", ".join(parts)
	withdraw.disabled=item_id=="" or int(box.get(item_id,0))<int(amount.value) or not world.HumanNPC.wage_withdrawal(world,world.resources[uid],item_id,int(amount.value),world.Trainer.PLAYER) or not game.build_pending.is_empty()
func _process(delta:float)->void:
	if not visible:return
	elapsed+=delta
	if elapsed>=0.2:elapsed=0;refresh()
