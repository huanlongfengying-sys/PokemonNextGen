extends RefCounted
## Human diplomacy uses the original actor relationship and tribe registry.
## No faction IDs, wallets, recruitment currencies or artificial members.
static func available(w,a:Dictionary,b:Dictionary)->bool:
 if w.biology_pending() or a.is_empty() or b.is_empty() or a.uid==b.uid:return false
 if a.get("species_id")!="HUMAN" or b.get("species_id")!="HUMAN" or not is_same(w.animals.get(a.uid,{}),a) or not is_same(w.animals.get(b.uid,{}),b):return false
 if not a.alive or a.hp<=0 or a.is_egg or a.get("custody")!="wild" or a.has("underground") or w.Defense.active(a) or w.duel_of(a.uid)!="" or not a.human_job.is_empty() or a.has("rt_walk") or a.has("rt_space") or not w.HumanNPC.available(w,b) or not b.human_job.is_empty():return false
 return w.Trainer.physical_contact(w,w.pos(a.cell),b,3) and w.Trainer.physical_contact(w,w.pos(b.cell),a,3)
static func parley(w,a:Dictionary,b:Dictionary,paid_minutes:int=0)->bool:
 if paid_minutes not in [0,5] or not available(w,a,b) or not w.Tribes.Traits.willing(a,b,"social") or not w.Tribes.Traits.willing(b,a,"social"):return false
 for pair in [[a,b],[b,a]]:
  var r:Dictionary=pair[0].relationships.get(pair[1].uid,{})
  if int(r.get("last_contact",-60))>=0 and w.minute-int(r.last_contact)<60:return false
 if a.energy<2 or b.energy<2:return false
 var S=w.HumanNPC.S
 if not S.spend(a,2) or not S.spend(b,2):return false
 w.Relations.contact(a,b.uid,paid_minutes,w.minute,true)
 w.Relations.contact(b,a.uid,paid_minutes,w.minute,true)
 w.event("human_parley",a.uid,{"other":b.uid,"cell":a.cell.duplicate()})
 return true
const AGREEMENTS={"membership":{"trust":12,"affinity":30,"freshness":4320},"truce":{"trust":24,"affinity":60,"freshness":4320}}
static func agreement(a:Dictionary,b:Dictionary,now:int,rule:Dictionary)->bool:
 if a.is_empty() or b.is_empty() or not a.alive or not b.alive or a.uid==b.uid:return false
 for pair in [[a,b],[b,a]]:
  var r:Dictionary=pair[0].relationships.get(pair[1].uid,{})
  if int(r.get("trust",0))<rule.trust or int(r.get("affinity",0))<rule.affinity or int(r.get("last_contact",-1))<maxi(0,now-int(rule.freshness)):return false
 return true
static func negotiated(a:Dictionary,b:Dictionary,now:int)->bool:
 return a.get("species_id")=="HUMAN" and b.get("species_id")=="HUMAN" and agreement(a,b,now,AGREEMENTS.membership)
static func organize(w,a:Dictionary,b:Dictionary)->String:
 if not available(w,a,b) or not negotiated(a,b,w.minute):return ""
 var ours:String=w.Tribes.group_of(w,a.uid);var theirs:String=w.Tribes.group_of(w,b.uid)
 if ours!="" and theirs!="":return ""
 if ours=="" and theirs=="":return w.Tribes.create(w,a,b,true)
 if ours=="":return theirs if w.Tribes.admit(w,theirs,a,false,true) else ""
 return ours if w.Tribes.admit(w,ours,b,false,true) else ""
static func depart(w,a:Dictionary)->bool:
 if w.biology_pending() or a.is_empty() or not is_same(w.animals.get(a.uid,{}),a) or not a.alive or w.duel_of(a.uid)!="" or w.Tribes.group_of(w,a.uid)=="":return false
 w.Tribes.leave(w,a.uid,"voluntary")
 return true

static func truce(w,a:Dictionary,b:Dictionary)->bool:
 if a.get("family")!="human" or b.get("family")!="human" or a.id==b.id:return false
 var x:Dictionary=w.animals.get(a.get("leader",""),{});var y:Dictionary=w.animals.get(b.get("leader",""),{})
 return agreement(x,y,w.minute,AGREEMENTS.truce)

static func prioritize(w,a:Dictionary,item:String)->bool:
 if w.biology_pending() or a.is_empty() or not is_same(w.animals.get(a.uid,{}),a) or not a.alive or a.hp<=0 or w.duel_of(a.uid)!="":return false
 var id:String=w.Tribes.group_of(w,a.uid)
 if id=="":return false
 var g:Dictionary=w.tribes[id]
 if g.family!="human" or g.leader!=a.uid or item!="" and item not in w.Tribes.Settlement.PUBLIC:return false
 if item==g.get("public_priority",""):return false
 if item=="":g.erase("public_priority")
 else:g.public_priority=item
 # Never erase unfinished paid work; the priority applies to the next project.
 w.event("settlement_priority",a.uid,{"tribe":id,"goal":item,"cell":a.cell.duplicate()})
 return true
static func merge_possible(w,g:Dictionary,h:Dictionary)->bool:
 if not truce(w,g,h) or g.members.size()+h.members.size()>w.Tribes.CAPACITY:return false
 for row in [g,h]:
  if not row.get("mission",{}).is_empty() or not row.get("challenge",{}).is_empty() or row.get("human_work",{}).has("progress"):return false
  for uid in row.members:
   var a:Dictionary=w.animals.get(uid,{})
   if a.is_empty() or not w.Tribes.mature(a) or a.hp<=0 or w.duel_of(uid)!="" or not a.human_job.is_empty() or a.has("region_journey") or a.has("underground"):return false
 var leader:Dictionary=w.animals[g.leader]
 for uid in h.members:
  var a:Dictionary=w.animals[uid]
  # Every joining individual needs a real personal bond, not just a treaty
  # between rulers. Keep manual players out of automatic absorption.
  if not w.Tribes.compatible(w,a,leader,true) or a.get("player_avatar",false):return false
 return true
static func merge(w,a:Dictionary,b:Dictionary)->bool:
 if not available(w,a,b):return false
 var first:String=w.Tribes.group_of(w,a.uid);var second:String=w.Tribes.group_of(w,b.uid)
 if first=="" or second=="" or first==second:return false
 var g:Dictionary=w.tribes[first];var h:Dictionary=w.tribes[second]
 if g.leader!=a.uid or h.leader!=b.uid or not merge_possible(w,g,h):return false
 var ids:Array=h.members.keys()
 var old_site:Array=h.get("territory",b.cell).duplicate()
 # Preflight matches admit's acceptance and capacity conditions. There
 # is no intermediate yield or external callback between membership edits.
 for uid in ids:
  w.Tribes.leave(w,uid,"unification")
  if not w.Tribes.admit(w,first,w.animals[uid],false,true):return false
 w.event("settlement_unified",a.uid,{"tribe":first,"other":second,"cell":old_site,"amount":ids.size()})
 return true

static func autonomous_union(w,a:Dictionary,b:Dictionary)->bool:
 if a.get("player_avatar",false) or b.get("player_avatar",false):return false
 var first:String=w.Tribes.group_of(w,a.uid);var second:String=w.Tribes.group_of(w,b.uid)
 if first=="" or second=="" or first==second:return false
 var g:Dictionary=w.tribes[first];var h:Dictionary=w.tribes[second]
 if g.family!="human" or h.family!="human":return false
 if g.members.size()<h.members.size() or g.members.size()==h.members.size() and first>second:return merge(w,b,a)
 return merge(w,a,b)
