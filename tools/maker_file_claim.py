"""Cooperative exact-file claims for PokemonNextGen."""
from pathlib import Path
import os,sys,json,hashlib,datetime
ROOT=Path(__file__).resolve().parents[1]
DIR=ROOT/'.godotmaker/file_claims'
def target(value):
 f=(ROOT/value).resolve()
 rel=f.relative_to(ROOT).as_posix()
 if rel.startswith('.godotmaker/file_claims/') or rel=='.':raise ValueError('invalid claim path')
 key=hashlib.sha256(rel.casefold().encode()).hexdigest()
 return f,rel,DIR/(key+'.json')
def digest(f):return hashlib.sha256(f.read_bytes()).hexdigest() if f.is_file() else None
def read(f):
 try:return json.loads(f.read_text(encoding='utf8'))
 except (OSError,ValueError):return {}
def release(f,owner):
 if read(f).get('owner')==owner:
  f.unlink(missing_ok=True);return True
 return False
def main():
 DIR.mkdir(parents=True,exist_ok=True)
 if len(sys.argv)<2:return 2
 action=sys.argv[1]
 if action=='list':
  print(json.dumps([read(x) for x in DIR.glob('*.json')],ensure_ascii=True,indent=2));return 0
 if len(sys.argv)<3:return 2
 owner=sys.argv[2]
 if not owner or len(owner)>200:return 2
 if action=='release-owner':
  for f in DIR.glob('*.json'):release(f,owner)
  return 0
 if len(sys.argv)<4:return 2
 paths=[target(x) for x in sys.argv[3:]]
 if action=='release':
  for _,rel,f in paths:
   if not release(f,owner):print('NOT_OWNED',rel)
  return 0
 if action!='claim':return 2
 created=[]
 for f,rel,lease in paths:
  data={'owner':owner,'path':rel,'sha256':digest(f),'claimed_at':datetime.datetime.now(datetime.timezone.utc).isoformat()}
  try:fd=os.open(lease,os.O_CREAT|os.O_EXCL|os.O_WRONLY)
  except FileExistsError:
   existing=read(lease)
   if existing.get('owner')==owner:
    print('ALREADY_OWNED',rel);continue
   for x in created:release(x,owner)
   print('FILE_BUSY',rel,existing.get('owner','pending claim'));return 3
  with os.fdopen(fd,'w',encoding='utf8') as out:json.dump(data,out,ensure_ascii=True)
  created.append(lease);print('CLAIMED',rel,data['sha256'])
 return 0
if __name__=='__main__':sys.exit(main())
