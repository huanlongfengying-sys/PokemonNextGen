"""Reuse exact Nine apriplum artwork and source yield table.
The old walking-step timer is converted to ecology hours explicitly.
"""
from pathlib import Path
import json,re,shutil,hashlib
ROOT=Path(__file__).resolve().parents[1]
DATA=ROOT/"runtime/ecology/data"
SOURCE=ROOT.parent/"宝可梦超世代"
src=(SOURCE/"dm_traits/lib/nine_story_extra.rb").read_text(encoding="utf8")
items=json.loads((DATA/"legacy_items.json").read_text(encoding="utf8"))["items"]
rules=json.loads((DATA/"legacy_apriplum.json").read_text(encoding="utf8"))["fruits"]
catalog=json.loads((DATA/"berry_catalog.json").read_text(encoding="utf8"))
yields={k:[int(a),int(b)] for k,a,b in re.findall(r'"(\w+)"=>\[(\d+),(\d+)\]',re.search(r'APRIPLUM_YIELD=\{(.*?)\}',src).group(1))}
assert len(yields)==7
rows={}
mix_table={}
for variant,raw in re.findall(r'"(\w+)"=>\[(\[.*?\])\](?:,|$)',re.search(r'APRIPLUM_MIX=\{(.*?)\}',src).group(1)):
    mix_table[variant]=[(k,int(n)) for k,n in re.findall(r'\["([^"]*)",(\d+)\]',raw)]
assert len(mix_table)==3 and all(sum(n for k,n in v)==100 for v in mix_table.values())
def fruit_id(variant):
    return "APRIPLUM"+("_"+variant.upper() if variant!="Normal" else "")

def copy(src,dest):
 assert src.read_bytes()[:8]==b'\x89PNG\r\n\x1a\n',src
 if not dest.exists() or dest.read_bytes()!=src.read_bytes():shutil.copy2(src,dest)
 return {"path":dest.relative_to(ROOT).as_posix(),"source":str(src),"sha256":hashlib.sha256(src.read_bytes()).hexdigest()}
for fruit,rule in rules.items():
 variant=fruit.removeprefix("APRIPLUM").strip("_").title() or "Normal"
 lo,hi=yields[variant]
 stage={"Royal":16,"Amida":30}.get(variant,12)
 art=copy(SOURCE/"Graphics/Characters"/f"NH_Apriplum_Tree_{variant}.png",DATA/"berries"/f"tree_{fruit}.png")
 icon=copy(ROOT/"runtime/pokemon_art/items"/f"{fruit}.png",DATA/"berries"/f"fruit_{fruit}.png")
 rows[fruit]={"item":items[fruit],"seed":rule["seed"],"medicinal_crop":True,"wild_food":False,"nutrition":0,"hydration":0,"edible_mass_g":0,"fruit_mass_g":100,"stage_hours":stage,"legacy_stage_hours":stage,"yield_min":lo,"yield_max":hi,"tree":art,"icon":icon,"shared_tree_art":False,"growth_source":"Nine original yield; ecology 48/64/120 hour adaptation"}
copy(SOURCE/"Graphics/Characters/NH_Apriplum_Tree.png",DATA/"berries/apriplum_unripe.png")
for variant,options in mix_table.items():
    parent=fruit_id(variant)
    rows[parent]["mix"]={fruit_id(v) if v else "":n for v,n in options}
    rows[parent]["mix_art"]={}
    for v,n in options:
        if v:rows[parent]["mix_art"][fruit_id(v)]=copy(SOURCE/"Graphics/Characters"/f"NH_Apriplum_Tree_{variant}_Plus_{v}.png",DATA/"berries"/f"tree_{parent}_plus_{fruit_id(v)}.png")
withered=copy(SOURCE/"Graphics/Characters/NH_Apriplum_Withered.png",DATA/"berries/apriplum_withered.png")
icon=copy(ROOT/"runtime/pokemon_art/items/WITHERED_APRIPLUM.png",DATA/"berries/fruit_WITHERED_APRIPLUM.png")
catalog["medicinal_residue"]={"WITHERED_APRIPLUM":{"item":items["WITHERED_APRIPLUM"],"wild_food":False,"nutrition":0,"hydration":0,"edible_mass_g":0,"icon":icon,"tree":withered}}
catalog["medicinal_crops"]=rows
(DATA/"berry_catalog.json").write_text(json.dumps(catalog,ensure_ascii=False,indent=2),encoding="utf8")
print("MEDICINAL_CROPS",len(rows), "EXACT_MATURE_ART",len(rows))

