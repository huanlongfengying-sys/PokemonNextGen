extends SceneTree
const S=preload("res://runtime/ecology/ecology_kanto_region_session.gd")
const C=preload("res://runtime/ecology/ecology_snapshot_cohorts.gd")
const Transfer=preload("res://runtime/ecology/ecology_kanto_region_transfer.gd")
const Migration=preload("res://runtime/ecology/ecology_kanto_migration.gd")
func _initialize():call_deferred("run")
func run():
	var ids:Array=["7,5","8,5","7,4"];var states:Dictionary={};var init:=0;var started:=Time.get_ticks_usec();var failures:Array=[];var transfers:=0;var unmet:=0;var severe:=0;var observed:=0;var minute:=0;var severe_species:Dictionary={}
	for id in ids:
		var w:=S.create_at_epoch(id,0)
		if w==null:quit(2);return
		states[id]=w.snapshot();init+=w.animals.size()
	for step in range(108):
		var next:Dictionary={};var failed:=false
		for id in ids:
			var s:Dictionary=states[id];var r:=C.advance(s,C.clock(s)+3840,id)
			if not r.get("ok",false):failures.append({"id":id,"minute":s.minute,"reason":r.get("reason","unknown")});failed=true;break
			next[id]=r.snapshot
		if failed:break
		states=next;minute+=40
		for id in ids:
			for a in states[id].animals.values():
				if not a.alive or a.is_egg:continue
				observed+=1
				if a.hunger>=95 or a.thirst>=95:
					severe+=1;var k:String=id+":"+a.species_id
					severe_species[k]=int(severe_species.get(k,0))+1
				if a.hunger>=60 or a.thirst>=65:unmet+=1
				var j:Dictionary=a.get("region_journey",{})
				if j.is_empty() or not states.has(j.to) or a.cell!=j.goal:continue
				var directory:=S.identity_directory(states)
				if not directory.get("ok",false):failures.append("identity");failed=true;break
				var to:String=j.to;var sw:=S.restore_native(id,states[id],directory.known);var dw:=S.restore_native(to,states[to],directory.known)
				if sw==null or dw==null:failures.append("transfer_restore");failed=true;break
				if not Migration.ready(sw,sw.animals[a.uid]):continue
				var tx:=Transfer.prepare(sw,dw,id,to,"wild",a.uid,Vector2i.ZERO,Vector2i(-1,-1),directory.known,true)
				if tx.get("ok",false):states[id]=tx.source.snapshot();states[to]=tx.destination.snapshot();transfers+=tx.uids.size();break
			if failed:break
		if failed:break
		if minute%1440==0:
			var directory:=S.identity_directory(states);var alive:=0;var births:=0;var dead:=0
			if not directory.get("ok",false):failures.append("daily_identity");break
			for id in ids:
				if S.restore_native(id,JSON.parse_string(JSON.stringify(states[id])),directory.known)==null:failures.append("daily_restore:"+id);failed=true;break
				births+=int(states[id].totals.births);dead+=int(states[id].totals.deaths)
				for a in states[id].animals.values():
					if a.alive:alive+=1
			print("NETWORK_DAY ",JSON.stringify({"minute":minute,"alive":alive,"births":births,"deaths":dead,"transfers":transfers,"severe":severe,"observed":observed,"unmet":unmet,"failures":failures,"severe_species":severe_species}))
			if failed:break
	var rate:=float(severe)/maxi(1,observed)
	# Explicit stability target, not a mere completed clock. Zero population
	# losses or a single successful transfer do not prove food-chain balance.
	var stable:=minute>=4320 and failures.is_empty() and rate<=0.01 and float(unmet)/maxi(1,observed)<=0.10
	print("NETWORK_RESULT ",JSON.stringify({"minute":minute,"initial":init,"transfers":transfers,"severe":severe,"observed":observed,"unmet":unmet,"severe_species":severe_species,"severe_fraction":rate,"stable":stable,"failures":failures,"wall_seconds":float(Time.get_ticks_usec()-started)/1000000.0}))
	quit(0 if stable else 1)
