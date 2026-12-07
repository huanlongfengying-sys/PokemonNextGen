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
	return 1 if key_item(id) else STACK_LIMIT

func can_add(id: String, amount: int) -> bool:
	return amount>0 and catalog.has_record("items",id) and quantity(id)+amount<=capacity(id)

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
