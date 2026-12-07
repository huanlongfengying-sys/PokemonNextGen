extends RefCounted
## Pure presentation adapter. Derive rendering from the current carrier,
## validated physical contact proof and actual paid material composition.
## Native move names only resolve their already-declared anatomical part.
const Chemistry=preload("res://runtime/ecology/ecology_skill_chemistry.gd")
const Registry=preload("res://runtime/ecology/ecology_skill_registry.gd")
const FORMS=["line","ball","net","cloud","part_contact","body_contact","area","sound","self_boost","self_heal","self_morph","self_space","copy","transform","barrier","compound"]
const SELF=["self_boost","self_heal","self_morph","self_space","copy","transform","barrier"]
const Graph=preload("res://runtime/ecology/ecology_material_graph.gd")
static func form(p:Dictionary,shape:String="")->String:
	if p.has("formation"):return "ball"
	var actual:String=str(p.get("visual_form",""))
	if actual in FORMS:return actual
	var declared:String=str(p.get("carrier",""))
	# Dynamic detached carrier may change shape through its actual VM.
	if declared in ["line","ball","net","cloud","compound"] and shape in FORMS:return shape
	return declared if declared in FORMS else shape
static func contact(p:Dictionary,shape:String="")->bool:return form(p,shape) in ["part_contact","body_contact"]
static func neutral(p:Dictionary)->bool:
	var mix:Dictionary=p.get("mix",{})
	return mix.is_empty() or (mix.size()==1 and (mix.has("NORMAL") or mix.has("FIGHTING")))
static func suppress(p:Dictionary,shape:String,stage:String)->bool:
	return (contact(p,shape) and stage in ["charge","release"]) or (form(p,shape) in SELF and stage=="release")
static func material_form(material:Dictionary,fallback:String)->String:
	var selected:String="";var count:=0
	for k in material:
		if int(material[k])>count:
			selected=k;count=int(material[k])
	if count*2<Chemistry.total(material):return fallback
	return Chemistry.FORMS.get(selected,fallback)
static func material(p:Dictionary)->Dictionary:
	var paid:Dictionary=p.get("visual_materials",{})
	if Chemistry.valid(paid):return paid
	# Do not predict later chemistry stages from a recipe: without an
	# actual reaction receipt this is only the original constituent mix.
	return Chemistry.material(p.get("mix",{}),100)
static func describe(p:Dictionary,shape:String,stage:String)->Dictionary:
	var f:=form(p,shape)
	var materials:=material(p)
	var mix:Dictionary=Chemistry.impact_mix(materials) if not materials.is_empty() else p.get("mix",{}).duplicate()
	var primary:="NORMAL";var highest:=0
	var keys:Array=mix.keys();keys.sort()
	for k in keys:
		if int(mix[k])>highest:primary=k;highest=int(mix[k])
	var product:="";var weight:=0
	var mk:Array=materials.keys();mk.sort()
	for k in mk:
		if int(materials[k])>weight:product=k;weight=int(materials[k])
	var components:=Graph.layers(materials,f)
	var values:Dictionary=Graph.mixture(materials).get("values",{})
	var part:String=str(p.get("visual_part",""))
	if part=="":part=str(Registry.PARTS.get(str(p.get("base","")),"body" if f=="body_contact" else ""))
	var art:String=components[0].art if not components.is_empty() else primary
	var local:=contact(p,shape)
	if local and neutral({"mix":mix}) and materials.keys().all(func(k):return k in ["neutral","impulse"]):
		art="VFX_SLASH" if part in ["wing","claw","tail","talon","beak"] else "VFX_FLASH"
	elif primary=="NORMAL" and product=="":art="VFX_FLASH"
	elif art=="FIRE" and f!="line":art="VFX_FLAME"
	if stage=="space":art="VFX_RING"
	if f=="self_heal":art="HEAL"
	# No simulation operation currently proves an explosive pressure
	# release. A fusion/large damage/skill name alone is not that proof.
	# Preserve actual spatial area pulses via their own shape and size.
	var burst:=false
	var gas:bool=not components.is_empty() and components.all(func(row):return float(row.values.suspension)>=90.0) and float(values.get("opacity",0))>0.0
	var particle:String=art if gas else "VFX_SPARK" if neutral({"mix":mix}) else art
	var layers:=1 if local or stage=="space" else 2 if f in ["line","net","sound"] else 3
	return {"form":f,"part":part,"mix":mix,"art":art,"product":product,"particle":particle,"layers":layers,"burst":burst,"gas":gas,"components":components,"properties":values}
static func live_program(p:Dictionary,seed:Dictionary,age:int,shape:String,units:int=100)->Dictionary:
	var out:=p.duplicate(false)
	out.visual_form=shape
	if p.has("mix") and units>0:
		out.visual_materials=Chemistry.allocate(Chemistry.contact_material(p,seed,age),units)
	return out
static func receipt_program(p:Dictionary,proof:Dictionary)->Dictionary:
	var out:=p.duplicate(false)
	var native:Dictionary=proof
	# Compound proofs wrap the underlying actual branch contact.
	for k in ["compound","compound_contact"]:
		if native.get(k) is Dictionary:native=native[k]
	if native.get("native") is Dictionary:native=native.native
	for key in ["body","body_contact","part_contact","part","carrier","air_contact"]:
		var row:Variant=native.get(key)
		if row is Dictionary:
			if row.get("part") is String:
				out.visual_part=row.part;out.visual_form="part_contact"
			if row.get("shape") in FORMS:out.visual_form=row.shape
			var seed:Dictionary=row.get("resume",{})
			if Chemistry.valid(seed.get("materials")) or p.get("materialize",false):
				out.visual_materials=Chemistry.contact_material(p,seed,Chemistry.contact_tick(row))
	if native.get("part") is String:out.visual_part=native.part;out.visual_form="part_contact"
	return out
