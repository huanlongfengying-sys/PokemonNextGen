"""Prepare explicit non-story runtime map contracts from imported native records."""
from pathlib import Path
import json, hashlib, shutil, re

ROOT=Path(__file__).resolve().parent.parent
OUT=ROOT/'runtime'/'data'
OUT.mkdir(exist_ok=True)
IDS=(2033,2076,2043,2042,2005,2373,27501)
def read(p): return json.loads(p.read_text(encoding='utf-8'))
def write(p,d): p.write_text(json.dumps(d,ensure_ascii=False,separators=(',',':')),encoding='utf-8')
def coord(e): return [e['x'],e['y']]
def active_page(e):
    for i in range(len(e['pages'])-1,-1,-1):
        p=e['pages'][i]; c=p['condition']
        if not any(c.get(k,False) for k in ('switch1_valid','switch2_valid','self_switch_valid','variable_valid')):
            return i,p
    return -1,None
def safe_transfer(p):
    # Only structurally unconditional physical door/exit routes; never execute Ruby or story state.
    allowed={0,106,201,208,209,210,223,250,509,108,408}
    if any(c['code'] not in allowed or c['indent']!=0 for c in p['list']): return None
    for c in p['list']:
        if c['code']==209:
            route=c['parameters'][1]
            if any(x['code'] not in {0,1,2,3,4,15,16,17,18,19,37,38,44} for x in route['list']): return None
    transfers=[c['parameters'] for c in p['list'] if c['code']==201]
    if len(transfers)!=1: return None
    v=transfers[0]
    if len(v)<6 or v[0]!=0 or v[1] not in IDS: return None
    return {'map':v[1],'cell':v[2:4],'direction':v[4]}

maps={}
for mid in IDS:
    source=read(ROOT/'imported'/'maps'/f'{mid}.json')
    native=read(ROOT/'native_input'/f'{mid}.json')
    rows=[]
    for entry in source['events']:
        e=entry['fields']; idx,p=active_page(e)
        if p is None: continue
        g=p['graphic']; name=e['name']; size=re.search(r'size\((\d+),(\d+)\)',name,re.I)
        w,h=map(int,size.groups()) if size else (1,1)
        transfer=safe_transfer(p) if p['trigger'] in (0,1,2) and re.search(r'door|exit|entrance',name,re.I) else None
        # Interior exit names are sometimes generic; permit only pure physical transfer command sets.
        if mid==2042 and p['trigger']==1 and e['id'] in (2,3,4): transfer=safe_transfer(p)
        messages=[]
        if p['trigger']==0 and all(c['code'] in (0,101,401,108,408) for c in p['list']):
            messages=[str(c['parameters'][0]) for c in p['list'] if c['code'] in (101,401) and c['parameters'] and isinstance(c['parameters'][0],str)]
        rows.append({'id':e['id'],'name':name,'cell':coord(e),'size':[w,h],'page':idx,'trigger':p['trigger'],'through':p['through'],'graphic':g,'transfer':transfer,'messages':messages,'always_on_top':p.get('always_on_top',False)})
    maps[mid]={'id':mid,'name':source['name'],'width':source['width'],'height':source['height'],'events':rows,'scene':f'res://generated/Map_{mid}.tscn','spec':f'res://native_input/{mid}.json'}
for m in maps.values():
    for e in m['events']:
        t=e['transfer']
        if t:
            dest=maps[t['map']]; x,y=t['cell']
            assert 0<=x<dest['width'] and 0<=y<dest['height'],(m['id'],e)
connections=read(ROOT/'imported_database_v2/database/map_connections.dat.json')['data']
links=[c for c in connections if len(c)==6 and c[0] in maps and c[3] in maps and c[1] in 'NSEW' and c[4] in 'NSEW']
player=ROOT.parent/'mkxp-z/Graphics/Characters/FA_trchar000_1.png'
assert player.read_bytes().startswith(b'\x89PNG\r\n\x1a\n')
target=OUT/'player_walk.png'; shutil.copy2(player,target)
assert hashlib.sha256(target.read_bytes()).digest()==hashlib.sha256(player.read_bytes()).digest()
write(OUT/'world.json',{'maps':maps,'connections':links,'player_asset':'res://runtime/data/player_walk.png','player_source':'Graphics/Characters/FA_trchar000_1.png','player_sha256':hashlib.sha256(player.read_bytes()).hexdigest()})
print('Maps:',[(m['id'],m['name'],len(m['events']),sum(bool(e['transfer']) for e in m['events']),sum(bool(e['messages']) for e in m['events'])) for m in maps.values()]); print('Connections:',links)
