"""Offline copy of original item and exact-form Pokémon icons; never launches Godot."""
from pathlib import Path
import hashlib, json, shutil

ROOT=Path(__file__).resolve().parent.parent
SRC=ROOT.parent/'mkxp-z'
DEST=ROOT/'runtime'/'pokemon_art'
DEST.mkdir(exist_ok=True)
manifest=json.loads((ROOT/'imported'/'assets_manifest.json').read_text(encoding='utf-8'))
paths={r['path'].casefold():r['path'] for r in manifest}

def records(table):
    data=json.loads((ROOT/'imported_database_v2'/'database'/f'{table}.dat.json').read_text(encoding='utf-8'))['data']['$hash']
    return {row['id']['$symbol']:row for _,row in data if isinstance(row.get('id'),dict) and '$symbol' in row['id']}

def copy(rel,folder,ident):
    src=SRC/rel
    if not src.is_file(): return None,'missing source'
    raw=src.read_bytes()
    if not raw.startswith(b'\x89PNG\r\n\x1a\n'): return None,'wrapped or non-PNG'
    if len(raw)<24 or raw[12:16]!=b'IHDR': return None,'invalid PNG header'
    dest=DEST/folder/(ident+'.png')
    dest.parent.mkdir(exist_ok=True)
    if not dest.exists() or dest.read_bytes()!=raw: shutil.copyfile(src,dest)
    assert dest.read_bytes()==raw
    return {'path':dest.relative_to(ROOT).as_posix(),'source':rel,'sha256':hashlib.sha256(raw).hexdigest(),'width':int.from_bytes(raw[16:20],'big'),'height':int.from_bytes(raw[20:24],'big')},None

moves=records('moves')
def shared_item_icon(row):
    # Exact original fallback from native_131_000_Item.icon_filename.
    if 'machinepack' in row.get('flags',[]): return paths.get('graphics/items/machinepack.png')
    move=row.get('move')
    if row.get('field_use') not in (3,4,5) or not isinstance(move,dict): return None
    move_row=moves.get(move.get('$symbol'),{})
    type_id=move_row.get('type',{}).get('$symbol')
    if not type_id: return None
    prefix={3:'machine',4:'machine_hm',5:'machine_tr'}[row['field_use']]
    return paths.get(f'graphics/items/{prefix}_{type_id}.png'.casefold()) or paths.get(f'graphics/items/machine_{type_id}.png'.casefold())

report={'items':{},'species':{},'missing_items':{},'missing_species':{},'shared_item_resolution':{}}
for table,prefix in [('items','Graphics/Items/'),('species','Graphics/Pokemon/Icons/')]:
    for ident,row in records(table).items():
        if not ident.replace('_','').replace('-','').isalnum():
            report['missing_'+table][ident]='unsafe filename'; continue
        rel=paths.get((prefix+ident+'.png').casefold())
        if rel is None and table=='items':
            rel=shared_item_icon(row)
            if rel is not None: report['shared_item_resolution'][ident]={'source':rel,'rule':'native shared machine/type icon'}
        # Do not silently replace a missing form with a base sprite.
        if rel is None:
            report['missing_'+table][ident]='no exact icon'; continue
        result,error=copy(rel,table,ident)
        if result: report[table][ident]=result
        else: report['missing_'+table][ident]=error
        if table=='items' and ident in report['shared_item_resolution']:
            report['shared_item_resolution'][ident]['copied']=result is not None
(DEST/'manifest.json').write_text(json.dumps(report,ensure_ascii=False,separators=(',',':')),encoding='utf-8')
print({k:len(v) for k,v in report.items()})
