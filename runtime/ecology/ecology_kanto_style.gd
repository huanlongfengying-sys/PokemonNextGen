extends RefCounted
## Original atlas finishes only. Physical material, structure and durability
## remain in Buildings. An optional native building finish is strictly typed.
const ROOFS=["city_roof_green","city_roof_slate","city_roof_violet","city_roof_aqua","city_roof_gold","city_roof_red","city_roof_blue","city_roof_jade"]
const WINDOWS=["city_window_blue","city_window_gold","city_window_white"]
const TOWN={"pallet":"city_roof_red","viridian":"city_roof_green","pewter":"city_roof_slate","cerulean":"city_roof_aqua","saffron":"city_roof_gold","celadon":"city_roof_jade","lavender":"city_roof_violet","vermilion":"city_roof_gold","fuchsia":"city_roof_violet","cinnabar":"city_roof_red","league":"city_roof_blue","power":"city_roof_slate","cape":"city_roof_aqua"}
const USE={"医疗":"city_roof_red","研究所":"city_roof_blue","道馆":"city_roof_gold","工业":"city_roof_slate","矿业":"city_roof_slate","纪念塔":"city_roof_violet","西尔佛":"city_roof_blue","商场":"city_roof_jade","联盟":"city_roof_gold","发电":"city_roof_slate","港口":"city_roof_aqua","河港":"city_roof_aqua"}
const MARK={"oak_lab":"city_roof_blue","bill_lab":"city_roof_aqua","power_plant":"city_roof_slate","pokemon_tower":"city_roof_violet","silph":"city_roof_blue","department_store":"city_roof_jade","ss_anne":"city_roof_aqua","cinnabar_lab":"city_roof_red","indigo":"city_roof_gold"}
static func palette(site:String,use:String,mark:String)->Dictionary:
 var roof:String=MARK.get(mark,USE.get(use,TOWN.get(site,"city_roof_green")))
 var window:String="city_window_gold" if roof in ["city_roof_gold","city_roof_green","city_roof_jade"] else "city_window_white" if roof=="city_roof_violet" else "city_window_blue"
 return {"roof":roof,"window":window}
static func permitted(base:String,finish:String)->bool:
 return (base=="ECO_BUILD_ROOF" and finish in ROOFS) or (base in ["ECO_BUILD_WINDOW","ECO_BUILD_LIT_WINDOW"] and finish in WINDOWS) or (base=="ECO_BUILD_SIGN" and finish=="city_medical_sign")
static func footprint(lot:Rect2i,d:Vector2i,use:String,mark:String)->Rect2i:
 # Capacity-first, not landmark prestige. Extra land stays unbuilt.
 var frontage:=lot.size.y if d.x!=0 else lot.size.x
 var backset:=lot.size.x if d.x!=0 else lot.size.y
 var target:=Vector2i(7,7)
 if use in ["医疗","研究所","西尔佛","联盟"]:target=Vector2i(9,7)
 elif use=="道馆":target=Vector2i(9,9)
 elif use in ["河道","河港","北桥","海角","交通","港口","补给","矿业","训练","纪念塔"]:target=Vector2i(7,5)
 var width:=mini(frontage-2,target.x)
 var depth:=mini(backset-2,target.y)
 # Odd lengths preserve the central clear aisle and symmetric entrance.
 if width%2==0:width-=1
 if depth%2==0:depth-=1
 var size:=Vector2i(depth,width) if d.x!=0 else Vector2i(width,depth)
 return Rect2i(lot.get_center()-size/2,size)

# Roof pitch describes exterior ornament only; all collision and shelter
# still use the existing roof owner. Neighboring tiles share edge heights.
static func roof_rise(p:Vector2i,center:Vector2i,d:Vector2i,depth:int,use:String,mark:String)->Array:
 var peak:=24.0 if use in ["住宅","研究所","补给","港口","河港"] else 16.0 if use in ["医疗","联盟","道馆","纪念塔"] else 0.0
 if mark in ["silph","department_store","power_plant"]:peak=0.0
 var radius:=float(depth/2)+0.5
 var out:Array=[]
 for offset in [Vector2(-0.5,-0.5),Vector2(0.5,-0.5),Vector2(0.5,0.5),Vector2(-0.5,0.5)]:
  var cross:float=Vector2(p-center).dot(Vector2(d))+offset.dot(Vector2(d))
  out.append(roundi(peak*maxf(0.0,1.0-absf(cross)/radius)))
 return out
