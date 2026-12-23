extends RefCounted
## Permanent business receipts, never a wallet, inventory or price authority.
## Facility ID is the plot identity: rebuilding on that plot retains history.
const KEY="enterprise_accounts_v1"
const COUNTS=["sales","sold","purchases","purchased","cash_in","cash_out","deliveries"]
const GOODS=["wages","barter"]
const BUSINESS_EVENTS=["human_payroll_inherited","human_payroll_default","human_payroll_restored","human_facility_sale","human_business_closed"]
const KINDS=BUSINESS_EVENTS+["retail_sale","human_employment_paid","enterprise_purchase","building_automatic_craft"]
# A single physical facility exchange uses the original trade quote and wallet
# settlement. The temporary quote bag is never published as owned inventory;
# the actual goods are credited/debited directly in the existing facility.
static func facility_trade_quote(w,at:Vector2i,uid:String,r:Dictionary,item:String,n:int,buy:bool)->Dictionary:
	var T=w.Trainer;var B=w.Entities.Buildings
	if w.biology_pending():return {"ok":false,"reason":"biology_busy"}
	if n<1 or not B.live(w,r) or B.upper(r) or r.building.get("builder","")!=T.PLAYER or not B.near(w,r,at) or not B.same_level(w,r,T.PLAYER) or B.TYPES[B.type_of(r)].get("belt",false) or T.trade_price(w,item,buy)<=0:return {"ok":false,"reason":"facility"}
	var other:String=T.trade_owner(w,at,uid)
	if other=="":return {"ok":false,"reason":"unavailable"}
	var box=B.storage_bag(w,r);var carry=T.bag(w,T.PLAYER)
	if box==null or carry==null:return {"ok":false,"reason":"facility"}
	if buy:
		if not B.storage_policy(r).get("deposit",true) or not B.accepts_storage(w,r,item) or not box.exchange({},{item:n},B.storage_capacity(B.type_of(r))):return {"ok":false,"reason":"facility_capacity"}
	else:
		if not w.HumanNPC.wage_withdrawal(w,r,item,n,T.PLAYER) or not box.remove(item,n):return {"ok":false,"reason":"insufficient_stock"}
	var original:Dictionary=w.trainers[T.PLAYER].bag
	# Same bounded staging convention as retail_sale, but no carry capacity gate.
	w.trainers[T.PLAYER].bag={} if buy else {item:n}
	var q:Dictionary=T.exchange_quote(w,T.PLAYER,other,item if buy else "",n if buy else 0,"" if buy else item,0 if buy else n)
	w.trainers[T.PLAYER].bag=original
	if not q.ok:return q
	q.player=original
	q.facility_stock=box.snapshot()
	return q
static func facility_trade(w,at:Vector2i,uid:String,r:Dictionary,item:String,n:int,buy:bool)->Dictionary:
	var q:=facility_trade_quote(w,at,uid,r,item,n,buy)
	if not q.ok:return q
	var T=w.Trainer
	var paid:Dictionary=T.commit_exchange(w,T.PLAYER,uid,q)
	if not paid.ok:return paid
	r.building.storage=q.facility_stock
	if buy:w.Entities.Buildings.production_changed(w,r)
	if buy:
		w.event("player_storage_transfer","",{"owner":T.PLAYER,"id":r.id,"item":item,"amount":n,"deposit":true})
		w.event("enterprise_purchase",uid,{"facility":r.id,"buyer":T.PLAYER,"item":item,"quantity":n,"cash":paid.net,"deposited":true,"accounted":1})
	else:
		w.event("retail_sale",uid,{"facility":r.id,"item":item,"quantity":n,"price":q.bid,"seller":T.PLAYER,"cash":-paid.net,"material":"","material_quantity":0,"accounted":1})
	return {"ok":true,"deposited":buy,"net":paid.net}
# Workplace sales remain a projection of the settled two-wallet trade.
static func shop_receipt(w,buyer:String,uid:String,q:Dictionary)->void:
	if buyer==w.Trainer.PLAYER or q.quantity<=0 or q.net<0:return
	var seller:Dictionary=w.animals.get(uid,{})
	var job:Dictionary=seller.get("human_mind",{}).get("occupation",{})
	if job.get("role","")!="merchant" or job.region!=str(w.get_meta("region_id","local")):return
	var B=w.Entities.Buildings
	for room in w.totals.get("kanto_urban_v1",[]):
		if room.door!=job.door:continue
		var interior:=Rect2i(int(room.rect[0]),int(room.rect[1]),int(room.rect[2]),int(room.rect[3])).grow(-1)
		if not interior.has_point(w.pos(seller.cell)) or not w.HumanNPC.open_room(w,room):return
		var gate:Dictionary=B.layer_at(w,w.pos(room.door),2)
		w.event("retail_sale",uid,{"facility":gate.id,"item":q.want,"quantity":q.quantity,"price":q.ask,"seller":q.other,"cash":q.net,"material":q.offer,"material_quantity":q.offered,"accounted":1,"buyer":buyer})
		return

static func empty_production()->Dictionary:
	return {"cycles":0,"inputs":{},"outputs":{}}
static func production_valid(e:Dictionary)->bool:
	var d:Dictionary=e.data
	if e.get("uid")=="":
		if d.get("owner")!="trainer:player":return false
	elif not e.get("uid") is String or d.get("owner")!="trainer:human:"+e.uid or not d.has("started") or not d.has("finished"):return false
	if d.get("id")!=d.facility or not d.get("recipe") is String or not integral(d.get("cycle")) or d.cycle>e.minute:return false
	var recipe:Dictionary=load("res://runtime/ecology/ecology_player_equipment.gd").RECIPES.get(d.recipe,{})
	if recipe.is_empty() or not d.get("inputs") is Dictionary or not equal_counts(d.inputs,recipe["in"]) or d.get("item")!=recipe.out or d.get("quantity")!=recipe.quantity:return false
	if d.has("started") or d.has("finished"):
		if not integral(d.get("started")) or not integral(d.get("finished")) or int(d.started)<int(d.cycle) or int(d.finished)!=int(e.minute) or int(d.finished)-int(d.started)!=int(recipe.minutes) or int(d.finished)>int(d.cycle)+60:return false
	if not d.get("before") is Dictionary or not d.get("after") is Dictionary:return false
	var relevant:Dictionary=recipe["in"].duplicate();relevant[recipe.out]=0
	if d.before.size()!=relevant.size() or d.after.size()!=relevant.size():return false
	for item in relevant:
		if not integral(d.before.get(item)) or not integral(d.after.get(item)):return false
		if int(d.before[item])-int(recipe["in"].get(item,0))+(int(recipe.quantity) if item==recipe.out else 0)!=int(d.after[item]):return false
		if d.before[item]<int(recipe["in"].get(item,0)):return false
	return true
static func empty_row()->Dictionary:
	return {"sales":0,"sold":0,"purchases":0,"purchased":0,"cash_in":0,"cash_out":0,"deliveries":0,"wages":{},"barter":{}}
static func integral(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v)) and v>=0 and v==floor(v) and v<=9007199254740991
static func equal_counts(a:Dictionary,b:Dictionary)->bool:
	if a.size()!=b.size():return false
	for item in a:
		if not b.has(item) or not integral(a[item]) or not integral(b[item]) or int(a[item])!=int(b[item]):return false
	return true
static func add_goods(row:Dictionary,key:String,item:String,n:int)->void:
	if item!="" and n>0:row[key][item]=int(row[key].get(item,0))+n
static func distress(w,r:Dictionary)->Dictionary:
	var row:Dictionary=w.totals.get(KEY,{}).get(r.id,{})
	var failure:Dictionary=row.get("failure",{})
	return failure if failure.get("issuer","")==r.building.get("builder","") else {}

static func funded(w,r:Dictionary,item:String,n:int)->void:
	if item not in preload("res://runtime/ecology/ecology_human_brain.gd").WAGE_GOODS:return
	var claim:=distress(w,r)
	if claim.get("item","")!=item or int(r.building.storage.get(item,0))<int(claim.required):return
	w.event("human_payroll_restored",claim.issuer.trim_prefix("trainer:human:"),{"issuer":claim.issuer,"facility":r.id,"item":item,"amount":n,"held":int(r.building.storage[item]),"required":claim.required,"accounted":1})

static func valid_failure(d:Dictionary)->bool:
	return integral(d.get("since")) and d.get("issuer") is String and d.issuer.begins_with("trainer:human:") and d.get("item") in preload("res://runtime/ecology/ecology_human_brain.gd").WAGE_GOODS and integral(d.get("required")) and d.required>0 and integral(d.get("held")) and d.held<d.required and integral(d.get("shortfall")) and d.shortfall==d.required-d.held

static func valid_event(e:Dictionary)->bool:
	var d:Dictionary=e.data
	if not d.get("facility") is String or d.facility=="" or d.facility.length()>120:return false
	match e.kind:
		"human_payroll_inherited":return valid_failure(d) and d.issuer!="trainer:human:"+str(e.uid) and d.since<=e.minute
		"human_payroll_default":return valid_failure(d) and d.since==e.get("minute")
		"human_business_closed":return d.get("issuer")=="trainer:human:"+str(e.uid)
		"human_payroll_restored":return d.get("issuer")=="trainer:human:"+str(e.uid) and d.get("item") in preload("res://runtime/ecology/ecology_human_brain.gd").WAGE_GOODS and integral(d.get("amount")) and d.amount>0 and integral(d.get("required")) and integral(d.get("held")) and d.held>=d.required and d.required>0
		"human_facility_sale":
			for key in ["buyer_before","buyer_after","seller_before","seller_after","amount"]:
				if not integral(d.get(key)):return false
			if d.buyer_before-d.buyer_after!=d.amount or d.seller_after-d.seller_before!=d.amount:return false
			return d.get("owner") is String and d.owner.begins_with("trainer:human:") and d.owner!="trainer:human:"+str(e.uid) and integral(d.get("amount")) and d.amount>0 and d.get("item") is String and d.item!=""
		"building_automatic_craft":return production_valid(e)
		"retail_sale":
			if d.has("buyer"):
				if not d.buyer is String or not d.buyer.begins_with("trainer:human:") or d.get("seller")!="trainer:human:"+str(e.get("uid","")) or d.seller==d.buyer:return false
			elif d.get("seller")!="trainer:player":return false
			return d.get("item") is String and integral(d.get("quantity")) and d.quantity>0 and integral(d.get("cash")) and integral(d.get("price")) and d.cash<=d.price*d.quantity and d.get("material") is String and integral(d.get("material_quantity"))
		"human_employment_paid":
			return d.get("wage") is String and integral(d.get("wage_rate")) and d.wage_rate>=1 and d.wage_rate<=3
		"enterprise_purchase":
			return d.get("buyer")=="trainer:player" and d.get("item") is String and integral(d.get("quantity")) and d.quantity>0 and integral(d.get("cash")) and d.cash>0
	return false
static func record(totals:Dictionary,e:Dictionary)->void:
	if e.kind not in KINDS or e.data.get("accounted",0)!=1 or not valid_event(e):return
	var d:Dictionary=e.data
	var rows:Dictionary=totals.get(KEY,{})
	var row:Dictionary=rows.get(d.facility,empty_row())
	match e.kind:
		"human_payroll_default","human_payroll_inherited":row.failure=d.duplicate()
		"human_payroll_restored","human_facility_sale","human_business_closed":row.erase("failure")
		"retail_sale":
			row.sales=int(row.sales)+1;row.sold=int(row.sold)+int(d.quantity);row.cash_in=int(row.cash_in)+int(d.cash)
			add_goods(row,"barter",d.material,int(d.material_quantity))
		"human_employment_paid":
			row.deliveries=int(row.deliveries)+1;add_goods(row,"wages",d.wage,int(d.wage_rate))
		"enterprise_purchase":
			row.purchases=int(row.purchases)+1;row.purchased=int(row.purchased)+int(d.quantity);row.cash_out=int(row.cash_out)+int(d.cash)
		"building_automatic_craft":
			var production:Dictionary=row.get("production",empty_production())
			production.cycles=int(production.cycles)+1
			for item in d.inputs:add_goods(production,"inputs",item,int(d.inputs[item]))
			add_goods(production,"outputs",d.item,int(d.quantity))
			row.production=production
	rows[d.facility]=row;totals[KEY]=rows
static func report(w,id:String)->Dictionary:
	var row:Dictionary=w.totals.get(KEY,{}).get(id,empty_row()).duplicate(true)
	# JSON stores integral numbers as floats; expose one canonical report.
	for k in COUNTS:row[k]=int(row[k])
	for k in GOODS:
		for item in row[k]:row[k][item]=int(row[k][item])
	if row.has("production"):
		row.production.cycles=int(row.production.cycles)
		for k in ["inputs","outputs"]:
			for item in row.production[k]:row.production[k][item]=int(row.production[k][item])
	return row
# Every retained accounting entry must follow the actual settlement.
# Only an evicted prefix may lack a predecessor, never a later duplicate.
static func receipt_proof(events:Array,i:int)->bool:
	var e:Dictionary=events[i];var d:Dictionary=e.data
	var j:=i-1;var bounded:=events.size()==500
	if e.kind=="building_automatic_craft":return production_valid(e)
	if e.kind=="human_payroll_restored":
		if j<0:return bounded
		var paid_in:Dictionary=events[j].get("data",{})
		if events[j].minute!=e.minute or paid_in.get("item")!=d.item or paid_in.get("amount")!=d.amount:return false
		if events[j].kind=="building_item_flow":return paid_in.get("to")==d.facility
		return events[j].kind in ["human_storage_transfer","player_storage_transfer"] and paid_in.get("deposit")==true and paid_in.get("id")==d.facility
	if e.kind=="human_business_closed":
		if j<0:return bounded
		var action:Dictionary=events[j].get("data",{})
		return events[j].kind=="human_building_action" and events[j].minute==e.minute and action.get("id")==d.facility and action.get("owner")==d.issuer and action.get("action")=="pack"
	if e.kind in BUSINESS_EVENTS:return valid_event(e)
	if e.kind=="human_employment_paid":
		if j<0:return bounded
		var paid:Dictionary=events[j];var p:Dictionary=paid.get("data",{})
		return paid.get("kind")=="human_storage_transfer" and paid.get("minute")==e.minute and p.get("owner")=="trainer:human:"+str(e.uid) and p.get("deposit")==false and p.get("item")==d.wage and p.get("amount")==d.wage_rate
	if e.kind=="enterprise_purchase" and d.get("deposited",true):
		if j<0:return bounded
		var deposit:Dictionary=events[j];var q:Dictionary=deposit.get("data",{})
		if deposit.get("kind")!="player_storage_transfer" or deposit.get("minute")!=e.minute or q.get("owner")!="trainer:player" or q.get("id")!=d.facility or q.get("item")!=d.item or q.get("amount")!=d.quantity or q.get("deposit")!=true:return false
		j-=1
	if j<0:return bounded
	var trade:Dictionary=events[j];var t:Dictionary=trade.get("data",{})
	if trade.get("kind")!="trainer_trade" or trade.get("minute")!=e.minute or t.get("actor")!=e.uid:return false
	if e.kind=="retail_sale" and d.has("buyer"):
		return trade.get("uid")==d.buyer and t.get("other")==d.seller and t.get("want")==d.item and t.get("quantity")==d.quantity and t.get("ask")==d.price and t.get("offer")==d.material and t.get("offered")==d.material_quantity and int(t.ask)*int(t.quantity)-int(t.get("bid",0))*int(t.offered)==d.cash
	if trade.get("uid")!="trainer:player":return false
	if e.kind=="enterprise_purchase":
		return t.get("want")==d.item and t.get("quantity")==d.quantity and t.get("offer")=="" and int(t.get("ask",0))*int(d.quantity)==d.cash
	return t.get("offer")==d.item and t.get("offered")==d.quantity and t.get("want")==d.material and t.get("quantity")==d.material_quantity and int(t.get("bid",0))*int(d.quantity)-int(t.get("ask",0))*int(d.material_quantity)==d.cash
static func valid(totals:Dictionary,events:Array)->bool:
	var rows:Variant=totals.get(KEY,{})
	if not rows is Dictionary:return false
	var retained:Dictionary={};var production_cycles:Dictionary={};var changes:Dictionary={}
	for i in range(events.size()):
		var e:Variant=events[i]
		if not e is Dictionary or e.get("kind","") not in KINDS or e.get("data",{}).get("accounted",0)!=1:continue
		if not valid_event(e) or not receipt_proof(events,i):return false
		if e.kind in BUSINESS_EVENTS:
			var site:String=e.data.facility
			if (changes.has(site) or events.size()<500) and e.kind in ["human_payroll_inherited","human_payroll_restored","human_business_closed"]:
				var prior:Dictionary=retained.get(KEY,{}).get(site,{}).get("failure",{})
				if prior.is_empty():return false
				if e.kind=="human_payroll_inherited":
					if prior.issuer!="trainer:human:"+str(e.uid):return false
					for key in ["item","required","held","shortfall","since"]:
						if prior[key]!=e.data[key]:return false
				elif prior.issuer!=e.data.issuer:return false
				elif e.kind=="human_payroll_restored" and (prior.item!=e.data.item or prior.required!=e.data.required):return false
			changes[site]=true
		if e.kind=="building_automatic_craft":
			var facility:String=e.data.facility
			var cycle:int=int(e.data.cycle)
			if cycle<=int(production_cycles.get(facility,-1)):return false
			production_cycles[facility]=cycle
		record(retained,e)
	for id in retained.get(KEY,{}):
		if not rows.has(id):return false
	for id in rows:
		var row:Variant=rows[id]
		if not id is String or id=="" or id.length()>120 or not row is Dictionary or row.size()!=COUNTS.size()+GOODS.size()+int(row.has("production"))+int(row.has("failure")):return false
		var lower:Dictionary=retained.get(KEY,{}).get(id,empty_row())
		if row.has("failure") and (not row.failure is Dictionary or row.failure.get("facility")!=id or not valid_failure(row.failure)):return false
		if changes.has(id) or events.size()<500:
			if row.has("failure")!=lower.has("failure"):return false
			if row.has("failure"):
				for key in ["issuer","item","required","held","shortfall","since"]:
					if row.failure[key]!=lower.failure[key]:return false
		for k in COUNTS:
			if not integral(row.get(k)) or row[k]<lower[k] or (events.size()<500 and row[k]!=lower[k]):return false
		var p:Variant=row.get("production",empty_production());var low:Dictionary=lower.get("production",empty_production())
		if not p is Dictionary or p.size()!=3 or not integral(p.get("cycles")) or p.cycles<low.cycles or (events.size()<500 and p.cycles!=low.cycles):return false
		for k in ["inputs","outputs"]:
			if not p.get(k) is Dictionary:return false
			for item in p[k]:
				if not item is String or item=="" or item.length()>64 or not integral(p[k][item]) or p[k][item]<=0:return false
			for item in low[k]:
				if int(p[k].get(item,0))<int(low[k][item]):return false
			if events.size()<500 and not equal_counts(p[k],low[k]):return false
		if p.cycles==0 and (not p.inputs.is_empty() or not p.outputs.is_empty()):return false
		for k in GOODS:
			if not row.get(k) is Dictionary:return false
			for item in row[k]:
				if not item is String or item=="" or item.length()>64 or not integral(row[k][item]) or row[k][item]<=0:return false
			for item in lower[k]:
				if int(row[k].get(item,0))<int(lower[k][item]):return false
			if events.size()<500 and not equal_counts(row[k],lower[k]):return false
	return true
