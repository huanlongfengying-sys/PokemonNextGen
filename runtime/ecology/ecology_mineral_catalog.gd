extends RefCounted
## Stable source identity shared by art, player inventory and mineral nutrition.
const ROWS={
 "limestone":{"name":"石灰岩","item":"ECO_LIMESTONE","art":"env3_rock","icon":"mineral_limestone_icon"},
 "basalt":{"name":"玄武岩","item":"ECO_BASALT","art":"env3_rock_alt","icon":"mineral_basalt_icon"},
 "quartz":{"name":"石英晶体","item":"ECO_QUARTZ","art":"env9_ore","icon":"mineral_quartz_icon"},
 "iron_ore":{"name":"铁矿原料","item":"ECO_RAW_METAL","art":"mineral_iron","icon":"mineral_iron"},
 "clay":{"name":"黏土","item":"ECO_CLAY","art":"mineral_clay","icon":"mineral_clay"},
}
static func type_of(source:String,cave:String="",kind:String="ore")->String:
 if ROWS.has(kind):return kind
 if source.begins_with("ore:habitat049_") and source.get_slice_count(":")==3 and ROWS.has(source.get_slice(":",2)):return source.get_slice(":",2)
 var choices:Array=["limestone","basalt","quartz","iron_ore","clay"] if kind=="ore" else ["limestone","basalt","clay"]
 return choices[posmod(hash(cave+":"+source),choices.size())]
static func deposit(r:Dictionary)->Dictionary:
 return ROWS[type_of(str(r.id),"","ore")]
static func item_rows()->Dictionary:
 var out:Dictionary={}
 for kind in ROWS:
  var row:Dictionary=ROWS[kind]
  if row.item=="ECO_RAW_METAL":continue
  out[row.item]={"id":row.item,"real_name":row.name,"real_description":"天然矿物采集材料","pocket":6,"flags":[],"consumable":false,"price":0,"field_use":0,"battle_use":0}
 return out
static func icon(id:String)->String:
 for row in ROWS.values():
  if row.item==id:return row.icon
 return ""
