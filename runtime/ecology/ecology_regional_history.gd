extends RefCounted
const Atlas=preload("res://runtime/ecology/ecology_kanto_region_atlas.gd")
## Historical witnesses belong only to the bounded receipt verifier.
## They are never actors, spatial bodies, food, party members or tick targets.
static func marker(events:Array,uid:String,kind:String,minute:int,data:Dictionary)->bool:
 for e in events:
  if e.kind==kind and e.uid==uid and e.minute==minute and data.keys().all(func(k):return e.data.get(k)==data[k]):return true
 # A bounded ring may have evicted the original marker, not a newer one.
 return events.size()==500 and int(events[0].minute)>=minute
static func arrival_valid(w,a:Dictionary,s:Dictionary)->bool:
 if not a.has("regional_arrival"):return true
 var r:Variant=a.regional_arrival
 if not w.has_meta("region_id") or not r is Dictionary or r.size()!=3+int(r.has("route")) or not Atlas.valid_id(r.get("from")) or not w.Combat.integral(r.get("minute")) or not w.Combat.integral(r.get("serial")):return false
 if r.minute<0 or r.minute>s.minute or r.serial<0 or r.serial>int(s.totals.get("battle_serial",0)):return false
 var id:String=w.get_meta("region_id")
 var data:Dictionary={"from":r.from,"to":id,"arrival_serial":r.serial}
 if r.has("route"):
  if r.route!="portal" or r.from==id:return false
  data.route="portal"
 elif Atlas.neighbor(r.from,Atlas.point(id)-Atlas.point(r.from))!=id:return false
 return marker(s.events,a.uid,"regional_transfer_in",int(r.minute),data)
static func projection(w,s:Dictionary,local:Dictionary)->Dictionary:
 var archives:Variant=s.get("regional_history",{})
 if not archives is Dictionary:return {}
 var retired:Variant=s.get("population_retired",{})
 if not retired is Dictionary:return {}
 if archives.is_empty() and retired.is_empty():return {"ok":true,"actors":local}
 if not w.has_meta("region_id"):return {}
 var known:Dictionary=w.get_meta("regional_known_ids",{})
 var history:Dictionary=local.duplicate()
 for uid in retired:
  var row:Variant=retired[uid]
  if local.has(uid) or archives.has(uid) or not row is Dictionary or row.get("uid")!=uid or not w.PopulationLimit.wild(row):return {}
  if Atlas.uid_origin(uid)=="" or not w.Profiles.Size.valid(row):return {}
  var witness:Dictionary=w.individual.migrate(row,false)
  if witness.is_empty() or not w.Realtime.Program.valid_actor(witness,int(s.totals.get("battle_serial",0))):return {}
  history[uid]=witness
 var id:String=w.get_meta("region_id")
 for uid in archives:
  var row:Variant=archives[uid]
  if local.has(uid) or not known.has(uid) or not row is Dictionary or row.size()!=4+int(row.has("route")) or not row.get("actor") is Dictionary or row.actor.get("uid")!=uid or not Atlas.valid_id(row.get("to")):return {}
  if row.has("route"):
   if row.route!="portal" or row.to==id:return {}
  elif Atlas.neighbor(id,Atlas.point(row.to)-Atlas.point(id))!=row.to:return {}
  if not w.Combat.integral(row.get("minute")) or row.minute<0 or row.minute>s.minute or not w.Combat.integral(row.get("serial")) or row.serial<0 or row.serial>int(s.totals.get("battle_serial",0)):return {}
  var receipt:Dictionary={"from":id,"to":row.to,"departure_serial":row.serial}
  if row.has("route"):receipt.route=row.route
  if not marker(s.events,uid,"regional_transfer_out",int(row.minute),receipt):return {}
  var a:Dictionary=w.individual.migrate(row.actor,false)
  if a.is_empty() or not w.Realtime.Program.valid_actor(a,int(row.serial)) or a.has("battle_transform") or a.has("body_shape"):return {}
  if not arrival_valid(w,a,s):return {}
  history[uid]=a
 return {"ok":true,"actors":history}
static func active_fields_local(s:Dictionary,local:Dictionary)->bool:
 var fields:Variant=s.get("world_fields",{})
 if not fields is Dictionary:return false
 for row in fields.values():
  if not row is Dictionary or not row.get("field") is Dictionary:return false
  var f:Dictionary=row.field
  if not local.has(f.get("owner")) or not f.get("targets") is Array or not f.targets.all(func(uid):return local.has(uid)):return false
 return true
