extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const O=preload("res://runtime/ecology/ecology_habitat_owner.gd")
const C=O.Macro
func _initialize():call_deferred("run")
func reference_spawn(s:Dictionary,w:C.Ledger,id:String,species:String,site:Vector2i,parents:Array,catalog:Dictionary,underground:Dictionary={},branch:Dictionary={})->bool:
 if not C.Atlas.birth_available(id,int(s.next_uid)) or not w.load_identity():return false
 var uid:="wild:caterpie:%06d"%int(s.next_uid)
 if s.animals.has(uid) or s.get("population_retired",{}).has(uid):return false
 var gender:=C.Rules.egg_gender(catalog,species,w.rng.randi())
 var legacy:Dictionary={"uid":uid,"species":species,"level":1,"gender":gender,"personal_id":w.rng.randi(),"cell":w.xy(site),"direction":2,"hunger":30,"thirst":20,"energy":90,"health":100,"age":0,"stage_age":0,"leaf_eaten":0,"nectar_eaten":0,"reserve":0,"activity":"egg","target":"","attached":"","alive":true,"egg":true,"parents":[parents[0].uid,parents[1].uid],"last_breed":-2880,"last_flower":"","pollination_pollen":false}
 var egg:Dictionary=w.individual.migrate(legacy,true,true)
 if egg.is_empty():return false
 egg.incubation_minutes=roundi(float(C.Reproduction.policy(egg)[3])*1440.0);egg.egg_steps=w.individual.remaining_egg_steps(egg)
 if not w.individual.inherit(egg,parents):return false
 C.Program.inherit_recipes(w,egg,parents);egg.size_value=C.Size.inherit(egg,parents)
 egg.birth_cell=w.xy(site);egg.origin="ecology_lab";C.Social.defaults(egg);C.Needs.defaults(egg);C.Leisure.defaults(egg);C.Courtship.defaults(egg);egg.spin_minutes=0
 var grown:=egg.duplicate(true);grown.is_egg=false
 if not underground.is_empty():
  var c:Dictionary=w.caves[underground.cave];var q:=C.cell(underground.cell)
  if C.Caves.occupied(w,c.id,q) or not C.Caves.floor_clear(c,grown,Vector2(q)*32.0) or C.Caves.path(c,q,C.cell(c.portals[underground.entry].inside),C.Caves.required_width(grown)).is_empty():return false
  if C.Profiles.aquatic_resident(grown) and not C.Caves.RiverLife.egg_site(w,c,grown,q):return false
  egg.underground=underground.duplicate(true)
  if C.Profiles.rodent(grown):egg.burrow_home=c.id
 elif not branch.is_empty():
  var r:Dictionary=w.resources[branch.tree];var slot:int=branch.slot
  if not C.Nests.slot_free(w,r,slot) or not C.Space.branch_load_clear(w,egg,r,slot) or not C.Space.branch_load_clear(w,grown,r,slot):return false
  var dest:=C.Space.branch_position(w,r,slot)
  if not C.Space.permits(w,egg,dest,dest) or not C.Space.permits(w,grown,dest,dest):return false
  egg.attached=r.id;egg.branch_slot=slot;r.occupants.append(uid)
 else:
  var sites_context:Dictionary={}
  if not C.stage_site(w,egg,site,false,sites_context) or not C.stage_site(w,grown,site,false,sites_context):return false
 s.next_uid=int(s.next_uid)+1;w.next_uid=int(s.next_uid);w.animals[uid]=egg;w.spawned_ids.append(uid);C.Tribes.inherit(w,egg)
 w.totals.births+=1;w.event("egg_laid",uid,{"parents":egg.parents,"cell":egg.cell,"species":species,"remote_cohort":true})
 return true

func run():
 var id:="8,5";var w:=S.create_at_epoch(id,1260*96)
 if w==null:quit(2);return
 var parents:Array=[]
 for a in w.animals.values():
  if a.alive and not a.is_egg and a.species_id=="CLEFAIRY":parents.append(a.uid)
 if parents.size()<2:
  for y in range(4,w.map_height-4):
   for x in range(4,w.map_width-4):
    var p:=Vector2i(x,y)
    if not w.walkable(p) or not w.SpatialMotion.player_clear(w,p,p):continue
    var uid:=w.spawn("CLEFAIRY",p,"FEMALE" if parents.is_empty() else "MALE",false,[],true)
    if uid!="":parents.append(uid)
    if parents.size()>=2:break
   if parents.size()>=2:break
 if parents.size()<2:quit(2);return
 var state:Dictionary=w.snapshot();var sa:=state.duplicate(true);var sb:=state.duplicate(true)
 var la:=C.Ledger.new(sa,id);var lb:=C.Ledger.new(sb,id)
 if not la.load_identity() or not lb.load_identity():quit(2);return
 var catalog:Dictionary=C.Identity.source_data("res://runtime/ecology/data/kanto_catalog.json")
 var pa:Array=[sa.animals[parents[0]],sa.animals[parents[1]]];var pb:Array=[sb.animals[parents[0]],sb.animals[parents[1]]]
 var targets:Array=[]
 for cave in w.caves.values():
  for portal in cave.portals:
   if portal.get("aquatic",false):continue
   var p:=w.pos(portal.surface)
   for d in [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:targets.append(p+d)
   if targets.size()>=25:break
  if targets.size()>=25:break
 var portal_count:=targets.size()
 var rng:=RandomNumberGenerator.new();rng.seed=1211
 for i in range(80):
  var p:=Vector2i(rng.randi_range(2,w.map_width-3),rng.randi_range(2,w.map_height-3))
  if w.walkable(p):targets.append(p)
 var context:Dictionary={};var samples:=0;var bad:=0;var births:=0;var rejected:=0;var old_us:=0;var new_us:=0
 for p in targets:
  var t:=Time.get_ticks_usec();var a:=reference_spawn(sa,la,id,"CLEFAIRY",p,pa,catalog);old_us+=Time.get_ticks_usec()-t
  t=Time.get_ticks_usec();var b:=C.spawn_egg(sb,lb,id,"CLEFAIRY",p,pb,catalog,{},{},context);new_us+=Time.get_ticks_usec()-t
  if a!=b or la.rng.state!=lb.rng.state or sa.next_uid!=sb.next_uid or sa.animals!=sb.animals or sa.events!=sb.events or sa.totals!=sb.totals:bad+=1
  births+=int(b);rejected+=int(not b);samples+=1
 print("BREED_PROOF_RESULT ",JSON.stringify({"samples":samples,"portal_candidates":portal_count,"births":births,"rejected":rejected,"bad":bad,"rng_same":la.rng.state==lb.rng.state,"old_us":old_us,"new_us":new_us}))
 quit(0 if samples>25 and births>0 and rejected>0 and bad==0 else 1)
