"""Import exact local form records and authentic Overstock sprites in place.

No full archive extraction, redraw, new source cache or historical copy.
Normal art is the original 4x4 walking atlas; shiny art uses the original
front/back battlers when a genuine shiny walking sheet is absent.
"""
import io,json,hashlib,zipfile
from pathlib import Path
from collections import deque
from PIL import Image,ImageOps
ROOT=Path(__file__).resolve().parents[1]
DATA=ROOT/'runtime/ecology/data'
OUT=DATA/'special_forms'
FORMS=('RAICHU_2','RAICHU_3','STARMIE_1','DRAGONITE_1')
def digest(b):return hashlib.sha256(b).hexdigest()
def decode(v):
 if isinstance(v,list):return [decode(x) for x in v]
 if isinstance(v,dict):
  if '$symbol' in v:return v['$symbol']
  if '$hash' in v:return {str(decode(x)):decode(y) for x,y in v['$hash']}
  return {k:decode(x) for k,x in v.items()}
 return v
def sprite(raw):
 im=Image.open(io.BytesIO(raw)).convert('RGBA')
 w,h=im.size
 # Same edge-connected near-white matte rule as the existing Godot intake.
 pix=im.load();seen=set();q=deque([(x,0) for x in range(w)]+[(x,h-1) for x in range(w)]+[(0,y) for y in range(h)]+[(w-1,y) for y in range(h)])
 while q:
  x,y=q.popleft()
  if not (0<=x<w and 0<=y<h) or (x,y) in seen:continue
  seen.add((x,y));r,g,b,a=pix[x,y]
  if a>2 and min(r,g,b)<247:continue
  pix[x,y]=(0,0,0,0)
  q.extend(((x+1,y),(x-1,y),(x,y+1),(x,y-1)))
 box=im.getchannel('A').getbbox()
 assert box is not None
 im=im.crop(box)
 im.thumbnail((62,62),Image.Resampling.NEAREST)
 return im
def atlas_shiny(front,back):
 atlas=Image.new('RGBA',(256,256))
 front,back=sprite(front),sprite(back)
 for y,im in enumerate([front,ImageOps.mirror(front),front,back]):
  for x in range(4):atlas.alpha_composite(im,(64*x+(64-im.width)//2,64*y+63-im.height))
 return atlas
def main():
 archive=next((ROOT.parent/'\u5b9d\u53ef\u68a6\u8d85\u4e16\u4ee3').glob('*Overstock*.zip'))
 db=decode(json.loads((ROOT/'imported_database_v2/database/species.dat.json').read_text('utf8'))['data'])
 raw={v['id']:v for v in db.values() if isinstance(v,dict) and 'id' in v}
 base=json.loads((DATA/'kanto_catalog.json').read_text('utf8'))['tables']['species']
 form_path=ROOT/'runtime/ecology/ecology_battle_form_data.gd'
 rows=json.loads(form_path.read_text('utf8').split('const ROWS=',1)[1])
 manifest_path=DATA/'special_form_assets.json'
 manifest=json.loads(manifest_path.read_text('utf8'))
 archive_hash=digest(archive.read_bytes())
 with zipfile.ZipFile(archive) as z:
  def get(suffix):
   names=[n for n in z.namelist() if n.endswith(suffix)]
   assert len(names)==1,(suffix,names)
   return names[0],z.read(names[0])
  for id in FORMS:
   f=raw[id];b=base[f['species']]
   assert f['mega_stone'] and f['abilities'][0] in ('STATIC','HUGEPOWER','MULTISCALE')
   path,normal=get('/Followers/'+id+'.png')
   fp,front=get('/Pokemon/Front shiny/'+id+'.png')
   bp,back=get('/Pokemon/Back shiny/'+id+'.png')
   im=Image.open(io.BytesIO(normal)).convert('RGBA');assert im.size==(256,256)
   shiny=atlas_shiny(front,back)
   for atlas in [im,shiny]:
    assert all(atlas.crop((x*64,y*64,x*64+64,y*64+64)).getchannel('A').getbbox() for x in range(4) for y in range(4))
   outputs={}
   for kind,atlas,src in [('normal',im,{path:digest(normal)}),('shiny',shiny,{fp:digest(front),bp:digest(back)})]:
    filename=id+('_shiny' if kind=='shiny' else '')+'.png'
    target=OUT/filename
    assert not target.exists() or id in rows
    if kind=='normal':target.write_bytes(normal)
    else:atlas.save(target)
    outputs[kind]={'output':'res://runtime/ecology/data/special_forms/'+filename,'source_entries':src,'sha256':digest(target.read_bytes())}
   rows[id]={'species':f['species'],'stone':f['mega_stone'],'types':f['types'],'ability':f['abilities'][0],'base_stats':f['base_stats'],'height':f['height'],'weight':f['weight'],'height_ratio':round(float(f['height'])/float(b['height']),5),'weight_ratio':round(float(f['weight'])/float(b['weight']),5)}
   manifest['forms'][id]={'source_archive':str(archive.relative_to(ROOT.parent)),'source_archive_sha256':archive_hash,'conversion':'Original 4x4 normal follower; shiny original front/back battlers, nearest resize, mirrored side, static frames; private local donor, redistribution rights not verified','assets':outputs}
   print('LOCAL_MEGA',id,rows[id]['stone'],rows[id]['ability'])
 form_path.write_text('extends RefCounted\n## Native XP battle forms and retained source atlases.\nconst ROWS='+json.dumps(rows,ensure_ascii=False,separators=(',',':'))+'\n','utf8')
 manifest_path.write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n','utf8')
if __name__=='__main__':main()
