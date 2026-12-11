class_name NextGenPokemonBag
extends RefCounted
## One inventory ledger, keyed by exact imported item ID. Pockets are views.
const STACK_LIMIT := 999
var catalog: NextGenPokemonCatalog
var counts: Dictionary = {}

func _init(source: NextGenPokemonCatalog) -> void:
	catalog=source

func quantity(id: String) -> int:
	return int(counts.get(id,0))

func key_item(id: String) -> bool:
	return "KeyItem" in catalog.get_record("items",id).get("flags",[])

func capacity(id: String) -> int:
	return 1 if key_item(id) else clampi(int(catalog.get_record("items",id).get("stack_limit",STACK_LIMIT)),1,STACK_LIMIT)

func can_add(id: String, amount: int) -> bool:
	return amount>0 and catalog.has_record("items",id) and amount<=capacity(id)-quantity(id)

func add(id: String, amount: int = 1) -> bool:
	if not can_add(id,amount): return false
	counts[id]=quantity(id)+amount
	return true

func remove(id: String, amount: int = 1) -> bool:
	if amount<=0 or quantity(id)<amount: return false
	var left:=quantity(id)-amount
	if left==0: counts.erase(id)
	else: counts[id]=left
	return true

## One atomic material conversion, usable by actors and storage facilities.
func exchange(inputs:Dictionary,outputs:Dictionary,max_types:int=-1)->bool:
	for part in [inputs,outputs]:
		for id in part:
			if not id is String or not NextGenPokemonIndividual.integral(part[id]) or part[id]<1 or part[id]>STACK_LIMIT:return false
	var before:=snapshot()
	for id in inputs:
		if not remove(id,int(inputs[id])):counts=before;return false
	for id in outputs:
		if not add(id,int(outputs[id])):counts=before;return false
	if max_types>=0 and counts.size()>max_types:counts=before;return false
	return true

func transfer_to(other:NextGenPokemonBag,id:String,amount:int,max_types:int=-1)->bool:
	if other==null or other==self or amount<=0 or quantity(id)<amount or not other.can_add(id,amount):return false
	if max_types>=0 and not other.counts.has(id) and other.counts.size()>=max_types:return false
	remove(id,amount);other.add(id,amount)
	return true

func pocket(pocket_id: int) -> Array:
	var rows: Array=[]
	var ids:=counts.keys(); ids.sort()
	for id in ids:
		var item:=catalog.get_record("items",str(id))
		if int(item.get("pocket",-1))!=pocket_id: continue
		rows.append({"id":id,"name":item.get("real_name",id),"quantity":quantity(id),"description":item.get("real_description",""),"consumable":item.get("consumable",false)})
	return rows

func snapshot() -> Dictionary:
	return counts.duplicate(true)

func restore(value: Variant) -> bool:
	if not value is Dictionary: return false
	var next: Dictionary={}
	for id in value:
		var amount: Variant=value[id]
		if not id is String or not catalog.has_record("items",id): return false
		if not NextGenPokemonIndividual.integral(amount) or amount<1 or amount>capacity(id): return false
		next[id]=int(amount)
	counts=next
	return true
