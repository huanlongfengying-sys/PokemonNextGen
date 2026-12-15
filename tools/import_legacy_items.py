"""Port the live original item database, and only decodable local artwork.

No old game code executes; wrapped resources are never copied into Godot.
Exact-ID local donor alternatives are labelled separately from native art.
"""
from pathlib import Path
import json, hashlib, shutil, collections, re, os

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT.parent / "宝可梦超世代"
OUT = ROOT / "runtime/ecology/data"
ART = ROOT / "runtime/pokemon_art/items"
PNG = b"\x89PNG\r\n\x1a\n"
def sha(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()
def valid_png(p):
    if p is None or not p.is_file(): return False
    with p.open("rb") as f: head=f.read(24)
    return head[:8]==PNG and head[12:16]==b"IHDR" and len(head)==24 and all(0<int.from_bytes(head[i:i+4],"big")<=4096 for i in [16,20])
def decode(v):
    if isinstance(v, list): return [decode(x) for x in v]
    if isinstance(v, dict):
        if "$symbol" in v: return v["$symbol"]
        if "$hash" in v: return {str(decode(k)): decode(x) for k,x in v["$hash"]}
        return {k:decode(x) for k,x in v.items()}
    return v
def load(name):
    p=ROOT/"imported_database_v2/database"/(name+".dat.json")
    raw=json.loads(p.read_text(encoding="utf8"))
    assert sha(SOURCE/"Data"/(name+".dat"))==raw["source"]["sha256"], "Source database changed: "+name
    rows={}
    for k,v in raw["data"]["$hash"]:
        row=decode(v); ident=row["id"]
        assert ident not in rows or rows[ident]==row
        rows[ident]=row
    return rows,raw["source"]
def write(path,data):
    tmp=path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data,ensure_ascii=False,separators=(",",":")),encoding="utf8")
    tmp.replace(path)
def retain_verified_icons(previous, data):
    """Keep accepted source provenance and source-backed aliases across reimport."""
    modes={"exact_public","exact_local","shared_source_art","shared_equivalent"}
    restored=[]
    for ident,row in previous.get("rows",{}).items():
        if ident not in data["rows"] or row.get("mode") not in modes:continue
        file=row.get("file","")
        if not file or Path(file).name.lower()=="000.png":continue
        path=(ART/file).resolve()
        source=previous.get("sources",{}).get(file,{})
        if not path.is_relative_to(ART.resolve()) or not valid_png(path) or sha(path)!=source.get("sha256"):continue
        current=data["rows"][ident]
        if row["mode"] in ("exact_public","exact_local"):
            if current.get("file")!=file:continue
        else:
            if current.get("mode")!="missing":continue
            donor=data["rows"].get(row.get("alias"),{})
            if donor.get("file")!=file:continue
        data["rows"][ident]=dict(row)
        data["sources"][file]=dict(source)
        restored.append(ident)
    data["coverage"]=dict(collections.Counter(r["mode"] for r in data["rows"].values()))
    return restored

def reuse_equivalent_icons(items, data):
    """Share existing artwork only for identical normalized item semantics.

    Prices and redundant registration fields do not change appearance.
    Keep IDs, behavior, original donor and file hash separate. No new PNG.
    """
    import unicodedata
    def norm(v):
        return "".join(unicodedata.normalize("NFKC",v or "").casefold().split())
    def signature(row):
        return (norm(row.get("real_name")),norm(row.get("real_description")),row.get("pocket"),row.get("field_use"),row.get("battle_use"),row.get("consumable"),row.get("move"),tuple(sorted(row.get("flags",[]))))
    groups=collections.defaultdict(list)
    for ident,row in items.items():
        icon=data["rows"].get(ident,{})
        if icon.get("mode") not in ("exact_native","exact_local","exact_public"):continue
        source=data["sources"].get(icon.get("file",""),{})
        path=ART/icon["file"]
        if source.get("sha256") and valid_png(path):groups[signature(row)].append(ident)
    aliases=[]
    for ident,row in items.items():
        icon=data["rows"].get(ident,{})
        if icon.get("mode") not in ("generic_fallback","missing"):continue
        sig=signature(row)
        if not sig[0] or not sig[1]:continue
        candidates=groups.get(sig,[])
        if len(candidates)!=1:continue
        alias=candidates[0];file=data["rows"][alias]["file"]
        if sha(ART/file)!=data["sources"][file]["sha256"]:continue
        data["rows"][ident]={"file":file,"mode":"shared_equivalent","alias":alias}
        aliases.append([ident,alias])
    data["coverage"]=dict(collections.Counter(r["mode"] for r in data["rows"].values()))
    return aliases

# Art is not a substitute for item semantics. Only the same object with
# explicit old-project art declaration or identical same-source description
# may share its original sprite. Unresolved rows remain missing.
SOURCE_ART_ALIASES={
    "DM_LIFE_APPLE":("SWEETAPPLE","life_industries.rb"),
    "DM_LIFE_FRESHMILK":("MOOMOOMILK","life_industries.rb"),
    "DM_LIFE_TABLEHONEY":("HONEY","life_industries.rb"),
    "DM_LIFE_TAIL":("SLOWPOKETAIL","resident_husbandry.rb"),
    "XZ_ITEM596":("XZ_HYPNOITE","same_source_description"),
    "XZ_NULLX":("XZ_ITEM556","same_source_description"),
}
def reject_placeholder_icons(items,data):
    added=[]
    for ident,(alias,proof) in SOURCE_ART_ALIASES.items():
        row=data["rows"].get(ident,{})
        if row.get("mode") not in ("generic_fallback","missing"):continue
        donor=data["rows"].get(alias,{})
        file=donor.get("file","")
        if donor.get("mode") not in ("exact_native","exact_local","exact_public") or not file or Path(file).name.lower()=="000.png":continue
        source=data["sources"].get(file,{})
        path=ART/file
        if not valid_png(path) or sha(path)!=source.get("sha256"):continue
        if proof=="same_source_description":
            left,right=items[ident],items[alias]
            if left["real_name"]!=right["real_name"] or left["real_description"]!=right["real_description"] or "XenoOriginal" not in left["flags"] or "XenoOriginal" not in right["flags"]:continue
        else:
            original=(SOURCE/"dm_traits/lib"/proof).read_text(encoding="utf8")
            if not re.search(r"\b"+ident+r":\[[^\]\n]*['\"]"+alias+r"['\"]\]",original):continue
        data["rows"][ident]={"file":file,"mode":"shared_source_art","alias":alias,"proof":proof}
        added.append(ident)
    for ident,row in data["rows"].items():
        if row.get("mode")=="generic_fallback" or Path(row.get("file","")).name.lower()=="000.png":
            data["rows"][ident]={"file":"","mode":"missing"}
    used={r.get("file","") for r in data["rows"].values()}
    if "000.png" not in used:data["sources"].pop("000.png",None)
    data["coverage"]=dict(collections.Counter(r["mode"] for r in data["rows"].values()))
    return added

if __name__=="__main__" and "--reject-placeholder-icons" in __import__("sys").argv:
    manifest=OUT/"legacy_item_icons.json"
    data=json.loads(manifest.read_text(encoding="utf8"))
    items=json.loads((OUT/"legacy_items.json").read_text(encoding="utf8"))["items"]
    aliases=reject_placeholder_icons(items,data)
    write(manifest,data)
    print(json.dumps({"source_art_aliases":aliases,"coverage":data["coverage"]},ensure_ascii=True))
    raise SystemExit(0)

if __name__=="__main__" and "--reuse-equivalent-icons" in __import__("sys").argv:
    manifest=OUT/"legacy_item_icons.json"
    data=json.loads(manifest.read_text(encoding="utf8"))
    items=json.loads((OUT/"legacy_items.json").read_text(encoding="utf8"))["items"]
    aliases=reuse_equivalent_icons(items,data)
    if aliases:write(manifest,data)
    print(json.dumps({"aliases":aliases,"coverage":data["coverage"]},ensure_ascii=True))
    raise SystemExit(0)

def fill_archive_icons():
    """Only supplement exact-ID fallback rows; no full database rebuild or archive extraction."""
    import io, zipfile, subprocess
    from PIL import Image
    manifest=OUT/"legacy_item_icons.json"
    data=json.loads(manifest.read_text(encoding="utf8"))
    pending={k.upper():k for k,v in data["rows"].items() if v["mode"] in ("generic_fallback","missing")}
    archive_patterns=((SOURCE,"*Overstock*.zip"),(ROOT.parent,"*/Pokemon_Consonancia*.zip"),(ROOT.parent,"*/*3.3*.zip"),(ROOT.parent,"*/Reborn-*.zip"))
    # Prefer the old project donor, then other local games. Never extract a game tree.
    added=[]
    for folder,pattern in archive_patterns:
        for archive in sorted(folder.glob(pattern)):
            with zipfile.ZipFile(archive) as z:
                for info in z.infolist():
                    name=info.filename.replace(chr(92),"/")
                    path=Path(name)
                    key=path.stem.upper()
                    if key not in pending or path.suffix.lower()!=".png" or path.parent.name.lower() not in ("items","icons") or path.parent.parent.name.lower()!="graphics" or not 0<info.file_size<=8*1024*1024:continue
                    try:blob=z.read(info)
                    except (RuntimeError,NotImplementedError):
                        # A locally supplied archive may declare its password in the filename.
                        match=re.search(r"[0-9]{6,8}",archive.stem)
                        seven=Path("D:/7-Zip/7z.exe")
                        if not match or not seven.is_file():continue
                        result=subprocess.run([str(seven),"x","-so","-p"+match.group(),"-y",str(archive),info.filename],capture_output=True,creationflags=0x08000000)
                        if result.returncode!=0:continue
                        blob=result.stdout
                    if not blob.startswith(PNG):continue
                    try:
                        with Image.open(io.BytesIO(blob)) as im:
                            if im.format!="PNG" or not 0<im.width<=512 or not 0<im.height<=512:continue
                            im.verify()
                        with Image.open(io.BytesIO(blob)) as im:im.load()
                    except (OSError,ValueError):continue
                    ident=pending[key]
                    assert re.fullmatch(r"[A-Za-z0-9_]+",ident)
                    filename=ident+".png"
                    dest=ART/filename
                    if dest.exists() and dest.read_bytes()!=blob:continue
                    if not dest.exists():dest.write_bytes(blob)
                    data["rows"][ident]={"file":filename,"mode":"exact_local"}
                    data["sources"][filename]={"origin":"local_archive","source":str(archive.relative_to(ROOT.parent))+"::"+name,"sha256":hashlib.sha256(blob).hexdigest(),"rights":"local fan-game art; public redistribution rights not verified"}
                    added.append(ident);del pending[key]
    data["coverage"]=dict(collections.Counter(r["mode"] for r in data["rows"].values()))
    write(manifest,data)
    print(json.dumps({"added":added,"coverage":data["coverage"]},ensure_ascii=True))

if __name__=="__main__" and "--fill-archive-icons" in __import__("sys").argv:
    fill_archive_icons()
    raise SystemExit(0)

items, provenance=load("items")
moves,_=load("moves")
# Import the data-only portions of active deferred registration modules.
# Parse only literal source tables; never execute the old RPG runtime.
compiled_count=len(items)
runtime_sources={}
lib=SOURCE/"dm_traits/lib"
active=(lib/"deferred_install.rb").read_text(encoding="utf-8")
for module in ("infinite_fusion_native","life_industries","resident_husbandry","resident_agriculture"):
    assert "require_relative '"+module+"'" in active

def source(name):
    return (lib/name).read_text(encoding="utf-8")
def literal_table(name,constant,width):
    body=re.search(r"\b"+constant+r"\s*=\s*\{(.*?)\}\.freeze",source(name),re.S).group(1)
    # All entries here are flat symbol-keyed arrays of quoted strings and integers.
    pat=r"([A-Z][A-Z0-9_]*)\s*:\s*\[([^\]]*)\]"
    rows=[]
    for ident,raw in re.findall(pat,body):
        import ast
        vals=ast.literal_eval("["+re.sub(r"\b(true|false)\b",lambda m: {"true":"True","false":"False"}[m.group(0)],raw)+"]")
        assert len(vals)==width,(name,ident,vals)
        rows.append((ident,vals))
    assert len(rows)==len(re.findall(r"\b[A-Z][A-Z0-9_]*\s*:",body)),name
    return rows

def register(ident,name,desc,price,sell,pocket,field,battle,consumable,flags,origin):
    if ident in items:return
    items[ident]={"$class":"GameData::Item","id":ident,"real_name":name,"real_name_plural":name,"pocket":pocket,"price":price,"sell_price":sell,"real_description":desc,"field_use":field,"battle_use":battle,"flags":flags,"consumable":consumable,"move":None,"real_held_description":None}
    runtime_sources[ident]={"source":"dm_traits/lib/"+origin,"sha256":sha(lib/origin)}

fusion="infinite_fusion_native.rb"
reg=source(fusion)
desc=re.search(r"description:'([^']*)'\) unless GameData::Item.exists\?\(id\)",reg).group(1)
rare={k for k,_ in literal_table(fusion,"ITEMS",2) if k.startswith("DMIF_INF")}
assert "instance_variable_set(:@sell_price,0)" in source("infinite_fusion_commerce.rb")
for ident,(name,price) in literal_table(fusion,"ITEMS",2):
    register(ident,name,desc,price,0 if ident in rare else price//2,1,2,0,False,[],fusion)
completion="infinite_fusion_completion.rb"
body=source(completion)
for const,template in (("BALL","POKEBALL"),("INCENSE","REPEL")):
    ident=re.search(r"\b"+const+r"=:(\w+)",body).group(1)
    raw=re.search(r"GameData::Item.register\(id:"+const+r",name:'([^']+)',name_plural:'[^']+',pocket:[^,]+,price:(\d+),sell_price:(\d+),field_use:(\d+),battle_use:([^,]+),consumable:true,flags:\[([^\]]*)\],description:'([^']+)'",body)
    name,price,sell,field,battle,flags,desc=raw.groups()
    register(ident,name,desc,int(price),int(sell),items[template]["pocket"],int(field),items[template]["battle_use"] if battle=="normal.battle_use" else int(battle),True,[flags.strip("'")] if flags else [],completion)
for ident,(name,desc,price,icon) in literal_table("life_industries.rb","MATERIALS",4):
    register(ident,name,desc,price,price//2,1,0,0,False,["LifeMaterial"],"life_industries.rb")
for ident,(name,price,icon) in literal_table("resident_husbandry.rb","PRODUCTS",3):
    register(ident,name,"由健康宝可梦可持续收取或协助生产的"+name+"。仅供日常生活与料理使用。",price*2,price,1,0,0,False,["LifeMaterial"],"resident_husbandry.rb")
for block in ("CROPS","PROCESS"):
    body=re.search(r"\b"+block+r"=<<'"+block+r"'\n(.*?)\n"+block,source("resident_agriculture_catalog.rb"),re.S).group(1)
    for line in body.splitlines():
        cols=line.split("|");key,name=cols[:2]
        ident=("DM_PROCESS_"+key) if block=="PROCESS" else ("DM_LIFE_"+key if key in ("APPLE","LEEK") else "DM_CROP_"+key)
        price=int(cols[2] if block=="PROCESS" else cols[4])
        register(ident,name,"用于农业、食品加工与生活料理的"+name+"。",price*2,price,1,0,0,False,["LifeMaterial"],"resident_agriculture_catalog.rb")

# Additional non-fusion, active runtime item data. All values come from
# literal tables or literal registration arguments in the formal donor.
for ident,(_numeric,name,desc,pocket,price,field,consume) in literal_table("hope_economy20.rb","ITEMS",7):
    register(ident,name,desc,price,price//2,pocket,field,0,consume,["HopeOriginal"]+(["KeyItem"] if pocket==8 else []),"hope_economy20.rb")
for ident,(name,desc,price) in literal_table("hope_psycode19.rb","ITEMS",3):
    register(ident,name,desc,price,price//2,1,1,0,True,["HopeOriginal"],"hope_psycode19.rb")
for ident,(name,desc,pocket,price,consume) in literal_table("nine_story_final_dependencies.rb","TASK_ITEMS",5):
    register(ident,name,desc,price,price//2,pocket,1 if ident=="SERVINETEA" else 0,0,consume,["NineOriginal"]+(["KeyItem"] if pocket==8 else []),"nine_story_final_dependencies.rb")
def literal_item(file,ident,arg=None,template=None):
    # Explicitly known IDs. No execution/eval of donor code.
    import ast
    body=source(file)
    arg=arg or ":"+ident
    match=re.search(r"GameData::Item.register\(\s*\{?\s*id:\s*"+re.escape(arg)+r"\s*,(.*?)\}?\)",body,re.S)
    assert match,(file,ident)
    row=match.group(1)
    def field(key,default):
        m=re.search(r"(?:^|,)\s*"+key+r"\s*:\s*('(?:[^'\\]|\\.)*'|\"(?:[^\"\\]|\\.)*\"|\[[^\]]*\]|true|false|\d+|t\.\w+)",row,re.S)
        if not m:return default
        v=m.group(1)
        if v.startswith("t."):return items[template][v[2:]]
        if v=="true":return True
        if v=="false":return False
        return ast.literal_eval(v)
    name=field("name",None);desc=field("description",None);price=field("price",0);pocket=field("pocket",1);use=field("field_use",0);battle=field("battle_use",0);flags=field("flags",[])
    assert name and desc,(file,ident,row)
    register(ident,name,desc,price,field("sell_price",price//2),pocket,use,battle,field("consumable","KeyItem" not in flags and use not in [3,4]),flags,file)
for file,ids in [("hope_field21.rb",["ROSEAMULET","TERAENERGY"]),("hope_combat_prints19.rb",["COMBATPRINTS"]),("nine_story_final_dependencies.rb",["ROSERING","DREAM_CANDY","PLATINASHARD"]),("style_focus.rb",["SEEDOFMASTERY"])]:
    for ident in ids:literal_item(file,ident)
for file in ["laevateinn.rb","revenge_ledger.rb"]:
    ident=re.search(r"\bITEM\s*=:(\w+)",source(file)).group(1)
    literal_item(file,ident,"ITEM")
literal_item("nine_story_extra.rb","GIGABALL",template="ULTRABALL")
# The original wardrobe register uses an actual CSV and the runtime
# Chinese color/category mapping. Keep clothing item IDs and key-item rules.
wardrobe="nine_wardrobe.rb"
body=source(wardrobe)
color_raw=re.search(r"\bCOLORS\s*=\s*\{(.*?)\}\.freeze",body,re.S).group(1)
colors=dict(re.findall(r"'([^']+)'=>'([^']+)'",color_raw))
kinds=dict(re.findall(r"'([^']+)'=>'([^']+)'",re.search(r"kind=\{(.*?)\}\[category\(n\)\]",body,re.S).group(1)))
suffixes=re.search(r"suffix=stem.last=='F' \? '([^']+)' : stem.last=='M' \? '([^']+)'",body).groups()
default_kind=re.search(r"\[category\(n\)\]\|\|'([^']+)'",body).group(1)
rope_name=re.search(r"return '([^']+)' if id.to_s.include\?\('ROPES'\)",body).group(1)
desc=re.search(r"consumable:false,description:'([^']+)'",body).group(1)
csv=SOURCE/"dm_traits/nine_world_data/clothing_source.csv"
for line in csv.read_text(encoding="utf8").splitlines():
    n,ident,original,plural,pocket,price,_=line.split(",",6)
    n=int(n);stem=ident.split("_")
    category={11:"hair",12:"hat",13:"shirt",14:"pants",15:"glasses"}.get(n//100,"")
    name=rope_name if "ROPES" in ident else colors.get(stem[0],original)+kinds.get(category,default_kind)+(suffixes[0] if stem[-1]=="F" else suffixes[1] if stem[-1]=="M" else "")
    register(ident,name,desc,int(price),int(price)//2,8,2,0,False,["NineOriginal","KeyItem"],wardrobe)
    if ident in runtime_sources:runtime_sources[ident]["catalog_sha256"]=sha(csv)


# Nine fruit and seed tables, plus literal original relics.
nine="nine_story_extra.rb"
body=source(nine)
fruit_body=re.search(r"\bFRUIT\s*=\s*\{(.*?)\}\.freeze",body,re.S).group(1)
seeds_body=re.search(r"\bSEEDS\s*=\s*\{(.*?)\}\.freeze",body,re.S).group(1)
seeds={k:int(v) for k,v in re.findall(r"(\w+):(\d+)",seeds_body)}
fruits={}
for ident,name,price,hp,seed in re.findall(r'(\w+):\["([^"]+)",(\d+),(\d+),:(\w+)\]',fruit_body):
    hp=int(hp);price=int(price)
    desc=re.search(r'desc="([^"]+)"\n\s*desc\+=',body).group(1).replace("#{hp}",str(hp))
    if ident=="APRIPLUM_DREAM":desc+=re.search(r'desc\+="([^"]+)" if id==:APRIPLUM_DREAM',body).group(1)
    register(ident,name,desc,price,price//2,2,1,1,True,["NineOriginal"],nine)
    suffix,seed_desc=re.search(r'register\(seed,name\+"([^"]+)",SEEDS.fetch\(seed\),2,0,0,"([^"]+)"',body).groups()
    register(seed,name+suffix,seed_desc,seeds[seed],seeds[seed]//2,2,0,0,True,["NineOriginal"],nine)
    fruits[ident]={"hp":hp,"seed":seed,"cure":ident=="APRIPLUM_DREAM"}
assert len(fruits)==7 and len(seeds)==7
for ident,name,price,pocket,field,battle,desc in re.findall(r'register\(:(\w+),"([^"]+)",(\d+),(\d+),(\d+),(\d+),"([^"]+)"\)',body):
    price=int(price)
    register(ident,name,desc,price,price//2,int(pocket),int(field),int(battle),True,["NineOriginal"],nine)
write(OUT/"legacy_apriplum.json",{"schema":1,"source_sha256":sha(lib/nine),"fruits":fruits})
body=source("nine_boss_mechanics.rb")
for ident,name,pocket,price,use,desc,flags in re.findall(r"(\w+):\['([^']+)',(\d+),(\d+),(\d+),'([^']+)',\[([^\]]*)\]\]",body):
    if ident not in ["PRISMPENDANT","GOLD_MEDAL","SILVER_MEDAL","ARROW_OF_EMPYREAN"]:continue
    price=int(price)
    register(ident,name,desc,price,price//2,int(pocket),int(use),0,False,re.findall(r"'([^']+)'",flags),"nine_boss_mechanics.rb")
for file in ["alastor.rb","cao_cao.rb","cthulhu.rb","star_colour.rb","tindalos.rb"]:
    ident=re.search(r"\bITEM\s*=:(\w+)",source(file)).group(1)
    literal_item(file,ident,"ITEM")
for file,keys in [("aizen_items.rb",["MIRROR","ORB"]),("spectral_soul.rb",["GATE","FETUS"])]:
    body=source(file)
    for key in keys:
        ident=re.search(r"\b"+key+r"\s*=:(\w+)",body).group(1)
        name,desc=re.search(r"\["+key+r",'([^']+)','([^']+)'\]",body).groups()
        if file=="aizen_items.rb":desc=re.search(r'description:"([^"]+)#\{desc\}"',body).group(1)+desc
        register(ident,name,desc,0,0,1,0,0,True,[],file)


# Deferred crossover machines: parse the literal move declarations and the
# exact ordinary/extra split. These are item records, not executable
# moves; requirements are kept so the new engine cannot silently grant
# a move merely because the item exists.
import ast
ribbons,_=load("ribbons")
def tokens(raw):
    # Split only at top-level commas, preserving arrays and quoted strings.
    parts=[];start=0;stack=0;quote=None;escaped=False
    for i,c in enumerate(raw):
        if quote:
            if escaped:escaped=False
            elif c=="\\":escaped=True
            elif c==quote:quote=None
        elif c in "'\"":quote=c
        elif c in "[({":stack+=1
        elif c in "])}":stack-=1
        elif c=="," and stack==0:parts.append(raw[start:i].strip());start=i+1
    parts.append(raw[start:].strip())
    assert not quote and stack==0,raw
    return parts
titles={}
for k,raw in re.findall(r"^\s*(\w+):\s*\[([^\n]+)\]",source("battle_titles.rb"),re.M):
    try:
        cols=tokens(raw)
        if len(cols)==5:titles[k]=(cols[0].lstrip(":"),ast.literal_eval(cols[2]))
    except (ValueError,SyntaxError,AssertionError):pass
def title_of(ref):
    ref=ref.lstrip(":")
    if ref in titles:return titles[ref][1]
    return ribbons.get(ref,{}).get("title") or ref
def requirements(raw,constants,arrays):
    if raw.startswith("["):
        return [requirements(x,constants,arrays) for x in tokens(raw[1:-1])] if raw!="[]" else []
    if raw in arrays:return requirements(arrays[raw],constants,arrays)
    if raw=="nil":return None
    if raw.isdecimal():return int(raw)
    return constants.get(raw,raw.lstrip(":"))
def display_req(v,separator="\u3001"):
    if isinstance(v,list):return separator.join(display_req(x,"\u6216") for x in v)
    return title_of(v) if isinstance(v,str) else str(v)
modules=["alastor","cao_cao","cthulhu","fourth_raikage","fire_punch","li_bai","matthias","spectral_soul","star_colour","tindalos","young_naruto","aizen_kido"]
crossovers={}
for mod in modules:
    file=mod+".rb";body=source(file)
    constants=dict(re.findall(r"\b([A-Z][A-Z0-9_]*)\s*=\s*:(\w+)",body))
    arrays=dict(re.findall(r"^\s*([A-Z][A-Z0-9_]*)\s*=\s*(\[[^\n]*?\])\.freeze",body,re.M))
    rows_body=re.search(r"\bROWS\s*=\s*\{(.*?)\}\.freeze",body,re.S).group(1)
    ordinary=re.search(r"ORDINARY=\(ROWS.keys-(.*?)\)\.freeze",body)
    excluded=set()
    if ordinary:
        for part in ordinary.group(1).split("-"):
            excluded.update(re.findall(r"\b[A-Z][A-Z0-9_]*\b",arrays.get(part,part)))
    count=0
    for key,raw in re.findall(r"^\s*([A-Z][A-Z0-9_]*)=>\[(.*)\],?\s*$",rows_body,re.M):
        if key in excluded:continue
        cols=tokens(raw);assert len(cols) in [10,11],(file,key,len(cols))
        move=constants[key];name=ast.literal_eval(cols[0]);typ=cols[1].lstrip(":")
        desc=ast.literal_eval(cols[-1]);req=[requirements(v,constants,arrays) for v in cols[8:-1]]
        if mod=="fourth_raikage":
            condition="\u7b49\u7ea7"+str(req[0])+"\uff1b"+display_req(req[1])
            # Preserve every original extra clause; the actual executor is
            # intentionally unavailable pending native condition mapping.
            clause_map={}
            req_body=re.search(r"req=case i(.*?)\n\s*end",body,re.S).group(1)
            for ks,clause in re.findall(r"when ([A-Z_,]+);'([^']+)'",req_body):
                for k in ks.split(","):clause_map[k]=clause
            condition+=clause_map.get(key,"")
        elif mod=="aizen_kido":
            condition=("\u6027\u683c\uff1a"+"\u6216".join(req[0])+"\uff1b" if req[0] else "")+"\uff1b".join(display_req(g,"\u6216") for g in req[1])
        elif mod=="matthias":
            condition="\u62e5\u6709"+display_req(req[0])
            if key=="IMPALE":desc="\u987b\u6ee1\u8db3\u83b1\u74e6\u6c40\u88c5\u5907\u6761\u4ef6\u4e14\u643a\u5e26\u83b1\u74e6\u6c40\u3002"+desc
        else:condition=display_req(req[0])
        ident="TM_"+move
        flags=[] if mod in ("aizen_kido","matthias") else ["CrossoverMachine"]
        register(ident,"\u5b66\u4e60\u673a\u00b7"+name,"\u5b66\u4e60\u6761\u4ef6\uff1a"+condition+"\u3002"+desc,0,0,items["NORMAL01"]["pocket"],5,0,True,flags,file)
        items[ident]["move"]=move
        items[ident]["legacy_requirements"]={"source":file,"requirements":req,"display":condition}
        moves.setdefault(move,{"type":typ})
        crossovers[ident]={"source":file,"type":typ,"move":move,"requirements":req}
        count+=1
    assert count>0,(mod,rows_body[:100])
file="declaration.rb";body=source(file)
ident=re.search(r"\bTM=:(\w+)",body).group(1);move=re.search(r"\bID=:(\w+)",body).group(1)
name,desc=re.search(r"GameData::Item.register\(id:TM,name:'([^']+)',.*?description:'([^']+)'",body).groups()
register(ident,name,desc,0,0,items["NORMAL01"]["pocket"],5,0,True,[],file)
items[ident]["move"]=move;items[ident]["legacy_requirements"]={"source":file,"requirements":["SASSY",["CUSTOM728","CUSTOM164","CUSTOM444"]],"display":desc}
moves.setdefault(move,{"type":"PSYCHIC"})
crossovers[ident]={"source":file,"type":"PSYCHIC","move":move,"requirements":items[ident]["legacy_requirements"]["requirements"]}
write(OUT/"legacy_crossover_machines.json",{"schema":1,"items":crossovers})
# Hongyuan's generated branch artifacts use the source branch key, actual
# title and exact original descriptions. No derived special combat code.
file="hongyuan.rb";body=source(file)
descs=dict(re.findall(r"^\s*(\w+):'([^']+)'",re.search(r"\bDESCRIPTIONS=\{(.*?)\}\.freeze",body,re.S).group(1),re.M))
for k,raw in re.findall(r"^\s*(\w+):\[(.*)\],?\s*$",re.search(r"\bBRANCHES=\{(.*?)\}\.freeze",body,re.S).group(1),re.M):
    cols=tokens(raw);role=ast.literal_eval(cols[0]);effect=ast.literal_eval(cols[1]);title=title_of(cols[2])
    name="\u9ed1\u517d\u4e38\u00b7"+role[0]
    desc="60\u7ea7\u4e14\u62e5\u6709\u300c"+title+"\u300d\u79f0\u53f7\u65b9\u53ef\u643a\u5e26\u3002"+effect+"\uff1a"+descs[k]+" \u6218\u6597\u4e2d\u6309R\u4f7f\u7528\u4e13\u5c5e\u62db\u5f0f\u3002"
    register("DM_HY_BOLUS_"+k.upper(),name,desc,150000,75000,1,0,0,True,[],file)
lord=re.search(r"\bLORD_DESC\s*=\s*'([^']+)'",body)
if lord:
    register("DM_HY_LORD","\u9e3f\u56ed\u5bb6\u4e3b\u4fe1\u7269","70\u7ea7\u4e14\u62e5\u6709\u8bb2\u4e49\u6c14\u7684\u3001\u6709\u9886\u5bfc\u529b\u7684\u79f0\u53f7\u65b9\u53ef\u643a\u5e26\u3002"+lord.group(1)+" \u6218\u6597\u4e2d\u6309R\u4f7f\u7528\u4e09\u4e2a\u4e13\u5c5e\u62db\u5f0f\u3002",150000,75000,1,0,0,True,[],file)

src=SOURCE/"Graphics/Items"
assets={p.stem.upper():p for p in src.glob("*.png")}
# Repair only files this import's earlier pass copied verbatim from the
# wrapped source, proven by the previous manifest and exact byte hash.
removed=0
old_manifest=OUT/"legacy_item_icons.json"
old={}
if old_manifest.exists():
    old=json.loads(old_manifest.read_text(encoding="utf8"))
    for rel in {v["file"] for v in old["rows"].values() if v.get("file")}:
        target=(ART/rel).resolve()
        assert target.is_relative_to(ART.resolve())
        donor=assets.get(target.stem.upper())
        if target.is_file() and not valid_png(target) and donor and sha(target)==sha(donor):
            with target.open("rb") as f: wrapped=f.read(17)==b"CRACKERS-ASS-HOLE"
            if wrapped:
                target.unlink();removed+=1
local={p.stem.upper():p for p in ART.glob("*.png") if valid_png(p)}
# Reuse existing project-specific decoded UI art first, then look at the
# same game's local copies, and only then exact-ID donor Item folders.
ui=ROOT/"runtime/ecology/data/player_ui/items"
folders=[ui]
skip={"PokemonNextGen","mkxp-z","NextGenSaveArchives","_acl-recovery","tools","RimWorld_architecture_study_20261203","retired_old_ecology_20261206","connector-repair-20261210"}
native_folders=[];donor_folders=[]
for p in ROOT.parent.iterdir():
    if not p.is_dir() or p.name in skip:continue
    for d,dirs,fs in os.walk(p):
        folder=Path(d)
        dirs[:]=[x for x in dirs if x.lower() not in {"data","audio","movies","hires","fonts","save","saves",".git",".godot","plugins","characters","battlers","pokemon","\u5b58\u6863","\u622a\u56fe"}]
        if folder.name.lower()=="items" and folder.parent.name.lower()=="graphics":
            (native_folders if p.name.startswith("Chaoshidai") or p.name=="\u5b9d\u53ef\u68a6\u8d85\u4e16\u4ee3" else donor_folders).append(folder);dirs[:]=[];continue
        if len(folder.relative_to(p).parts)>=5:dirs[:]=[]
folders+=native_folders+donor_folders
alternates={}
for folder in folders:
    for p in folder.glob("*.png"):
        if valid_png(p):alternates.setdefault(p.stem.upper(),p)
result={}; modes=collections.Counter(); copied=0; same=0; conflicts=0
def install(p):
    global copied,same,conflicts
    assert valid_png(p),p
    key=p.stem.upper()
    dest=local.get(key,ART/p.name)
    if dest.exists() and sha(dest)!=sha(p):
        dest=ART/"legacy_native"/p.name
        conflicts+=1
    if not dest.exists():
        dest.parent.mkdir(parents=True,exist_ok=True)
        shutil.copy2(p,dest);copied+=1
    else:same+=1
    assert sha(dest)==sha(p) and valid_png(dest)
    return dest.relative_to(ART).as_posix()
used={};sources={}
def find(key):
    key=key.upper()
    p=assets.get(key)
    if valid_png(p):return p,"native"
    p=local.get(key)
    if valid_png(p):return p,"existing"
    p=alternates.get(key)
    if valid_png(p):return p,"local_donor"
    return None,""
for ident,row in items.items():
    assert re.fullmatch(r"[A-Za-z0-9_]+",ident)
    assert row["pocket"] in range(1,10)
    p,origin=find(ident); mode="exact_native" if origin=="native" else "exact_local"
    if p is None and "machinepack" in row["flags"]:
        p,origin=find("machinepack");mode="shared_pack"
        if p is None:
            type_by_prefix={"NORMAL":"NORMAL","FIGHT":"FIGHTING","FLY":"FLYING","POISON":"POISON","GROUND":"GROUND","ROCK":"ROCK","BUG":"BUG","GHOST":"GHOST","STEEL":"STEEL","FIRE":"FIRE","WATER":"WATER","GRASS":"GRASS","ELECTRIC":"ELECTRIC","PSYCHIC":"PSYCHIC","ICE":"ICE","DRAGON":"DRAGON","DARK":"DARK","FAIRY":"FAIRY"}
            typ=type_by_prefix.get(ident.split("PACK")[0],"")
            p,origin=find("machine_tr_"+typ)
            if p is None:p,origin=find("machine_"+typ)
    if p is None and row.get("move") and row["field_use"] in (3,4,5):
        move=moves.get(row["move"],{})
        typ=move.get("type","")
        prefix={3:"machine_",4:"machine_hm_",5:"machine_tr_"}[row["field_use"]]
        p,origin=find(prefix+typ)
        if p is None and prefix!="machine_":p,origin=find("machine_"+typ)
        mode="shared_machine"
    if p is None:
        result[ident]={"file":"","mode":"missing"};modes["missing"]+=1;continue
    key=str(p)
    if key not in used:
        used[key]=install(p)
        sources[used[key]]={"origin":origin,"source":str(p.relative_to(ROOT.parent) if p.is_relative_to(ROOT.parent) else p),"sha256":sha(p)}
    result[ident]={"file":used[key],"mode":mode};modes[mode]+=1
write(OUT/"legacy_items.json",{"schema":1,"source":provenance,"compiled_count":compiled_count,"runtime_sources":runtime_sources,"items":items})
icon_manifest={"schema":1,"rows":result,"coverage":dict(modes),"sources":sources}
retain_verified_icons(old,icon_manifest)
reuse_equivalent_icons(items,icon_manifest)
reject_placeholder_icons(items,icon_manifest)
write(OUT/"legacy_item_icons.json",icon_manifest)
modes=icon_manifest["coverage"]
print(json.dumps({"native_items":compiled_count,"runtime_items":len(runtime_sources),"total_imported":len(items),"pockets":dict(collections.Counter(r["pocket"] for r in items.values())),"icons":dict(modes),"copied_files":copied,"reused_files":same,"wrapped_imports_removed":removed,"conflicts_preserved":conflicts,"source_sha256":provenance["sha256"]}))

