"""Static source geometry/asset checks. Not a Godot execution or compiler."""
import re
import json
import hashlib
from pathlib import Path
from collections import deque
root=Path(__file__).resolve().parents[1]
e=root/"runtime/ecology"
source=(e/"ecology_caves.gd").read_text(encoding="utf-8")
make=source.split("static func make(",1)[1].split("static func portal_at",1)[0]
mountain,burrow=make.split("\n\telse:",1)
for name,code in (("mountain",mountain),("burrow",burrow)):
    tiles={}
    for line in code.splitlines():
        m=re.search(r'room\(c,Rect2i\((\d+),(\d+),(\d+),(\d+)\),"([^"]+)",(\d+)\)',line)
        if m:
            x,y,w,h=map(int,m.groups()[:4])
            for i in range(x,x+w):
                for j in range(y,y+h):
                    tiles[i,j]=(m[5],int(m[6]))
        m=re.search(r'corridor\(c,Vector2i\((\d+),(\d+)\),Vector2i\((\d+),(\d+)\),(\d+)\)',line)
        if m:
            x,y,tx,ty,width=map(int,m.groups())
            tiles[x,y]=("passage",width)
            while x!=tx:
                x+=1 if tx>x else -1; tiles[x,y]=("passage",width)
            while y!=ty:
                y+=1 if ty>y else -1; tiles[x,y]=("passage",width)
    portals=[tuple(map(int,m)) for m in re.findall(r'"inside":\[(\d+),(\d+)\]',code)]
    assert len(portals)==2 and all(p in tiles for p in portals)
    queue=deque([portals[0]]); seen={portals[0]}
    while queue:
        x,y=queue.popleft()
        for p in ((x+1,y),(x-1,y),(x,y+1),(x,y-1)):
            if p in tiles and p not in seen: queue.append(p); seen.add(p)
    assert seen==set(tiles) and portals[1] in seen
    if name=="burrow": assert {"nursery","rest","storage"}<={r for r,_ in tiles.values()}
    print(name,len(tiles),"connected floor cells, two portal endpoints")
manifest=json.loads((e/"data/cave033_manifest.json").read_text(encoding="utf-8"))
for name,entry in manifest.items():
    path=e/"data"/(name+(".json" if name=="rodent_catalog" else ".png"))
    assert hashlib.sha256(path.read_bytes()).hexdigest()==entry["sha256"],name
print("5 original PNG assets + exact native catalog hash verified")
for name in ["ecology_caves.gd","ecology_rodents.gd","ecology_cave_view.gd","ecology_cave_art.gd","caterpie_world.gd","caterpie_lab.gd"]:
    src=(e/name).read_text(encoding="utf-8")
    funcs=re.findall(r"^(?:static )?func (\w+)\(",src,re.M)
    assert len(funcs)==len(set(funcs)),name
    for path in re.findall(r'preload\("res://([^"]+)"\)',src):
        assert (root/path).exists(),path
print("6 scripts: duplicate declarations and preload paths checked")
