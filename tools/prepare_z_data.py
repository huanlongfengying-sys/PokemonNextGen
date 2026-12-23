from pathlib import Path
import json,re,hashlib
root=Path(__file__).resolve().parents[1]
src=root.parent/'ecology_donors_20261203/nonranged_skill_20261204/smogon__pokemon-showdown'
def blocks(name):
 text=(src/name).read_text(encoding='utf8')
 return {m[1].strip(chr(34)).upper():m[2] for m in re.finditer(r'^\t([a-z0-9]+|"[a-z0-9]+"): \{\n(.*?)^\t\},?$',text,re.M|re.S)}
def ident(x):return re.sub('[^A-Za-z0-9]','',x).upper()
def prop(s,k):
 m=re.search(r'^\t\t'+k+r': (["\'])(.*?)\1,',s,re.M)
 return m[2] if m else ''
moves=blocks('data__moves.ts');items=blocks('data__items.ts')
names={k.upper():ident(v) for k,v in re.findall(r'^\t\t([A-Za-z]+): "([^"]+)",$',(src/'sim__battle-actions.ts').read_text(encoding='utf8').split('readonly Z_MOVES:')[1].split('};')[0],re.M)}
assert len(names)==18
out={};crystals={}
for k,v in moves.items():
 typ=prop(v,'type').upper();cat=prop(v,'category')
 if typ not in names or cat not in ('Physical','Special','Status') or re.search(r'^\t\t(isZ|isMax):',v,re.M):continue
 bp=re.search(r'^\t\tbasePower: (\d+),',v,re.M)
 if not bp:continue
 z=re.search(r'^\t\tzMove: \{(.*?)\},\s*$',v,re.M)
 zr={}
 if z:
  b=re.search(r'basePower: (\d+)',z[1])
  if b:zr['power']=int(b[1])
  eff=re.search(r"effect: ['\"]([^'\"]+)['\"]",z[1])
  if eff:zr['effect']=eff[1]
  boosts=re.search(r'boost: \{([^}]+)\}',z[1])
  if boosts:
   axes={'atk':'attack','def':'defense','spa':'special_attack','spd':'special_defense','spe':'speed','accuracy':'accuracy','evasion':'evasion'}
   zr['boost']={axes[a]:int(n) for a,n in re.findall(r'(\w+): (-?\d+)',boosts[1]) if a in axes}
 mx=re.search(r'^\t\tmaxMove: \{[^\n]*basePower: (\d+)[^\n]*\},',v,re.M)
 if mx:zr['max_power']=int(mx[1])
 out[k]={'type':typ,'category':cat,'base':int(bp[1]),**zr}
for k,v in items.items():
 if not re.search(r'^\t\tzMove:',v,re.M):continue
 t=prop(v,'zMoveType').upper()
 if t in names:crystals[k]={'type':t,'move':names[t]};continue
 zm=ident(prop(v,'zMove'));base=ident(prop(v,'zMoveFrom'));users=re.search(r'^\t\titemUser: \[([^\]]+)\],',v,re.M)
 if not zm or zm not in moves or not base or not users:continue
 row=moves[zm];bp=re.search(r'^\t\tbasePower: (\d+),',row,re.M)
 if not bp:continue
 crystals[k]={'type':prop(row,'type').upper(),'move':zm,'base':base,'power':int(bp[1]),'users':[ident(x) for x in re.findall(r'["\']([^"\']+)["\']',users[1])]}
assert len([v for v in crystals.values() if 'users' not in v])==18
assert len([v for v in crystals.values() if 'users' in v])==17
assert crystals['PIKANIUMZ']['power']==210 and out['SPLASH']['boost']=={'attack':3}
assert hashlib.sha256((src/'data__moves.ts').read_bytes()).hexdigest()=='2f65fb16bc8431e14c6032149ae8790b8926562b44eda6cc47a9feee7a922fa2'
def lit(x):return json.dumps(x,ensure_ascii=True,separators=(',',':'),sort_keys=True)
(root/'runtime/ecology/ecology_z_data.gd').write_text('extends RefCounted\n## Generated from pinned MIT Pokemon Showdown. See data/SHOWDOWN_LICENSE.txt.\nconst CRYSTALS='+lit(crystals)+'\nconst MOVES='+lit(out)+'\n',encoding='utf8')
print('Imported',len(crystals),'crystal rules,',len(out),'native move records.')

