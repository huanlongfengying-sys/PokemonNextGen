extends RefCounted
## Material x structure. IDs are inventory variants, never separate executors.
const MATERIALS={
 "wood":{"label":"木","input":"ECO_PLANK","hp":1.0,"floor":0.90,"insulation":0.65,"gnawable":true},
 "stone":{"label":"石","input":"ECO_STONE","hp":1.8,"floor":0.85,"insulation":0.72,"gnawable":false},
 "brick":{"label":"砖","input":"ECO_BRICK","hp":1.6,"floor":0.82,"insulation":0.78,"gnawable":false},
 "steel":{"label":"钢铁","input":"ECO_STEEL","hp":3.0,"floor":0.80,"insulation":0.32,"gnawable":false},
 "glass":{"label":"玻璃","input":"ECO_GLASS","hp":0.65,"floor":0.88,"insulation":0.40,"gnawable":false,"daylight":0.90}
}
# Base IDs keep their old recipes and durability. Extra forms inherit
# original material from the recipe, then replace only the structural input.
const FORMS={
 "floor":{"base":"ECO_BUILD_FLOOR","label":"地板","default":"wood","options":["wood","stone","brick","steel","glass"]},
 "wall":{"base":"ECO_BUILD_WALL","label":"墙","default":"wood","options":["wood","stone","brick","steel","glass"]},
 "roof":{"base":"ECO_BUILD_ROOF","label":"屋顶","default":"wood","options":["wood","stone","brick","steel","glass"]},
 "door":{"base":"ECO_BUILD_DOOR","label":"门","default":"wood","options":["wood","steel","glass"]},
 "bench":{"base":"ECO_BUILD_BENCH","label":"工作台","default":"wood","options":["wood","stone","steel"]},
 "chest":{"base":"ECO_BUILD_CHEST","label":"储物箱","default":"wood","options":["wood","steel"]},
 "table":{"base":"ECO_BUILD_TABLE","label":"桌子","default":"wood","options":["wood","stone","steel","glass"]},
 "cabinet":{"base":"ECO_BUILD_CABINET","label":"柜子","default":"wood","options":["wood","steel","glass"]},
 "shelf":{"base":"ECO_BUILD_SHELF","label":"货架","default":"wood","options":["wood","steel"]},
 "bed":{"base":"ECO_BUILD_BED","label":"床","default":"wood","options":["wood","steel"]},
 "chair":{"base":"ECO_BUILD_CHAIR","label":"椅子","default":"wood","options":["wood","stone","steel"]},
 "barrel":{"base":"ECO_BUILD_BARREL","label":"储水桶","default":"wood","options":["wood","steel"]},
 "window":{"base":"ECO_BUILD_WINDOW","label":"框玻璃窗","default":"wood","options":["wood","steel"]},
 "column":{"base":"ECO_BUILD_COLUMN","label":"柱子","default":"stone","options":["stone","wood","brick","steel"]},
 "foundation":{"base":"ECO_BUILD_FOUNDATION","label":"地基","default":"stone","options":["stone","brick","steel"]},
 "road":{"base":"ECO_BUILD_ROAD","label":"路面","default":"stone","options":["stone","brick","steel"]},
 "stairs":{"base":"ECO_BUILD_STAIRS","label":"楼梯","default":"wood","options":["wood","stone","brick","steel"]},
 "ladder":{"base":"ECO_BUILD_LADDER","label":"梯子","default":"wood","options":["wood","steel"]},
 "ramp":{"base":"ECO_BUILD_RAMP","label":"坡道","default":"stone","options":["stone","wood","steel"]},
 "platform":{"base":"ECO_BUILD_PLATFORM","label":"高架平台","default":"wood","options":["wood","steel"]},
 "fence":{"base":"ECO_BUILD_FENCE","label":"围栏","default":"iron","options":["iron","wood","steel"]},
 "fence_gate":{"base":"ECO_BUILD_FENCE_GATE","label":"栅栏门","default":"iron","options":["iron","wood","steel"]}
}
const ASSET="res://runtime/ecology/data/build_assets/"
const IRON={"label":"铁","input":"ECO_RAW_METAL","hp":2.0,"floor":0.85,"insulation":0.35,"gnawable":false}
static func properties(material:String)->Dictionary:
 return IRON if material=="iron" else MATERIALS[material]
static func variant_id(form:String,material:String)->String:
 return FORMS[form].base if material==FORMS[form].default else FORMS[form].base+"_"+material.to_upper()
static func visual(form:String,material:String,art:String)->String:
 if material==FORMS[form].default:return art
 if form in ["floor","wall"]:return material+"_"+form
 return art+"__"+material
static func variants(base:Dictionary)->Dictionary:
 var out:=base.duplicate()
 for form in FORMS:
  var f:Dictionary=FORMS[form]
  for material in f.options:
   var m:=properties(material);var original:=properties(f.default)
   var id:=variant_id(form,material)
   var row:Dictionary=base[f.base].duplicate()
   row.name=m.label+f.label;row.material=material;row.form=form;row.base_type=f.base
   row.hp=roundi(float(row.hp)*float(m.hp)/float(original.hp))
   if material!=f.default:row.salvage=m.input
   row.insulation=m.insulation
   if form=="floor":row.move_cost=m.floor
   if row.get("gnawable",false) or form in ["wall","door"]:row.gnawable=m.gnawable
   if form in ["wall","door"] and m.has("daylight"):row.daylight=m.daylight
   if form=="roof" and m.has("daylight"):row.roof_daylight=m.daylight
   if material=="glass" and form in ["wall","door","floor","table","cabinet"]:row.visual_alpha=0.65
   if material!=f.default:
    row.base_art=row.art
    for key in ["art","open_art","closed_art","lit_art"]:
     if row.has(key):row[key]=visual(form,material,row[key])
    if row.has("station_action") and not row.has("station"):row.station=f.base
   out[id]=row
 return out
static func goods(base:Dictionary)->Dictionary:
 var out:=base.duplicate()
 for form in FORMS:
  var f:Dictionary=FORMS[form]
  for material in f.options:
   var m:=properties(material);var original:=properties(f.default)
   var id:=variant_id(form,material)
   var row:Dictionary=base[f.base].duplicate()
   row.name=m.label+f.label
   if material!=f.default:
    var art:String=str(row.asset).get_file().get_basename()
    row.icon=visual(form,material,art);row.asset=ASSET+row.icon+".png"
   row.description=str(row.get("description",""))+"\n"+"%s · 相对耐久 %.2f · 材质隔热 %.0f%%"%[row.name,float(m.hp)/float(original.hp),float(m.insulation)*100.0]
   if form=="floor":row.description+=" · 移动消耗 %.2f"%float(m.floor)
   if form in ["wall","door","roof"] and m.has("daylight"):row.description+=" · 透光"
   out[id]=row
 return out
static func recipes(base:Dictionary)->Dictionary:
 var out:=base.duplicate()
 for form in FORMS:
  var f:Dictionary=FORMS[form];var original:=properties(f.default)
  var key:String="build_"+form
  var source:Dictionary=base[key]
  for material in f.options:
   if material==f.default:continue
   var m:=properties(material)
   var recipe:Dictionary=source.duplicate(true)
   recipe.out=variant_id(form,material)
   var ingredients:Dictionary=recipe["in"]
   if form in ["floor","wall","roof"]:ingredients.erase("ECO_CORD")
   var units:int=int(ingredients.get(original.input,1))
   ingredients.erase(original.input)
   ingredients[m.input]=int(ingredients.get(m.input,0))+units
   if material in ["steel","glass"]:recipe.station="ECO_BUILD_BENCH"
   out[key+"_"+material]=recipe
 return out
