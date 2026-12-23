from pathlib import Path
import json,hashlib,urllib.request,xml.etree.ElementTree as ET,concurrent.futures
ROOT=Path(__file__).resolve().parents[1]
DATA=ROOT/'runtime/ecology/data'
REV='73e1dd755750de01b342f163af8657232a422d54'
URL='https://raw.githubusercontent.com/PMDCollab/SpriteCollab/'+REV+'/'
CANDIDATES={'CHARIZARD_1':'0006/0001','ALAKAZAM_1':'0065/0001','SLOWBRO_2':'0080/0002','GENGAR_1':'0094/0001','KANGASKHAN_1':'0115/0001','AERODACTYL_1':'0142/0001','MEWTWO_2':'0150/0002'}
def get(p):
 return urllib.request.urlopen(URL+p,timeout=12).read()
def decode(v):
 if isinstance(v,list):return [decode(x) for x in v]
 if isinstance(v,dict):
  if '$symbol' in v:return v['$symbol']
  if '$hash' in v:return {str(decode(k)):decode(val) for k,val in v['$hash']}
  return {k:decode(x) for k,x in v.items()}
 return v
source=ROOT/'imported_database_v2/database/species.dat.json'
spec=decode(json.loads(source.read_text(encoding='utf8'))['data'])
spec={v['id']:v for v in spec.values() if isinstance(v,dict) and 'id' in v}
base=json.loads((DATA/'kanto_catalog.json').read_text(encoding='utf8'))['tables']['species']
def fetch(pair):
 form,path=pair
 raw=spec[form]
 assert raw['species'] in base and raw['mega_stone']
 variants=[]
 for shiny,suffix in [(False,''),(True,'/0001')]:
  folder='sprite/'+path+suffix+'/'
  png=get(folder+'Walk-Anim.png')
  xml=get(folder+'AnimData.xml')
  credits=get(folder+'credits.txt').decode('utf8')
  walk=next(x for x in ET.fromstring(xml).findall('Anims/Anim') if x.findtext('Name')=='Walk')
  w,h=int(walk.findtext('FrameWidth')),int(walk.findtext('FrameHeight'))
  frames=len(walk.findall('Durations/Duration'))
  assert 1<=frames<=24 and 1<=w<=128 and 1<=h<=128 and png.startswith(b'\x89PNG\r\n\x1a\n')
  variants.append((shiny,folder,png,w,h,frames,credits))
 return form,raw,variants
intake=ROOT/'qa_reports'/'special_form_intake_0534'
intake.mkdir(exist_ok=True)
manifest={'schema':1,'source':'PMDCollab/SpriteCollab','revision':REV,'license':'CC BY-NC 4.0 for contributed art; underlying Pokemon IP retained by its owners','license_url':'https://creativecommons.org/licenses/by-nc/4.0/','policy':'https://github.com/PMDCollab/SpriteCollab/blob/'+REV+'/README.md','conversion':'4 cardinal rows 0/2/6/4, 4 frames, centered 64px cells','forms':{}}
rows={}
with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
 for future in concurrent.futures.as_completed([pool.submit(fetch,p) for p in CANDIDATES.items()]):
  try:
   form,raw,variants=future.result()
   info={}
   for shiny,folder,png,w,h,frames,credits in variants:
    key=form+('_shiny' if shiny else '')
    (intake/(key+'.png')).write_bytes(png)
    info['shiny' if shiny else 'normal']={'source':URL+folder+'Walk-Anim.png','credit_log':credits,'source_sha256':hashlib.sha256(png).hexdigest(),'file':key+'.png','width':w,'height':h,'frames':frames}
   rows[form]={'species':raw['species'],'stone':raw['mega_stone'],'types':raw['types'],'ability':raw['abilities'][0],'base_stats':raw['base_stats'],'height':raw['height'],'weight':raw['weight'],'height_ratio':round(float(raw['height'])/float(base[raw['species']]['height']),5),'weight_ratio':round(float(raw['weight'])/float(base[raw['species']]['weight']),5)}
   manifest['forms'][form]=info
   print('SOURCE_READY',form,flush=True)
  except Exception as e:print('SKIPPED',str(e)[:250],flush=True)
assert 'CHARIZARD_1' in rows
(intake/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False),encoding='utf8')
(intake/'rows.json').write_text(json.dumps(rows),encoding='utf8')
print('SOURCE_FORMS',len(rows),flush=True)

