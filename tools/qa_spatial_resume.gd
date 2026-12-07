extends SceneTree
const Model=preload("res://runtime/ecology/caterpie_world.gd")
func _initialize()->void: call_deferred("run")
func norm(v:Variant)->String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)),"",true)
func run()->void:
	var w:=Model.new(); w.spatial_motion_enabled=true; w.setup(20261204)
	for i in range(8640):
		w.tick()
		if i%144!=143: continue
		var r:=Model.new(); r.spatial_motion_enabled=true
		if not r.restore(JSON.parse_string(JSON.stringify(w.snapshot()))): print("RESTORE FAIL ",w.minute); quit(1); return
		w.tick(); r.tick()
		var a:=w.snapshot(); var b:=r.snapshot()
		if norm(a)!=norm(b):
			for k in a:
				if norm(a[k])==norm(b[k]): continue
				if a[k] is Dictionary:
					for id in a[k]:
						if not b[k].has(id) or norm(a[k][id])!=norm(b[k][id]):
							if a[k][id] is Dictionary and b[k].has(id):
								for field in a[k][id]:
									if norm(a[k][id][field])!=norm(b[k][id].get(field)):
										print("DIFF ",k," ",id," ",field," ",a[k][id][field]," -> ",b[k][id].get(field))
							else: print("DIFF ",k," ",id)
				elif a[k] is Array and b[k] is Array:
					print("DIFF ",k," lengths ",a[k].size()," ",b[k].size())
					for j in range(mini(a[k].size(),b[k].size())):
						if norm(a[k][j])!=norm(b[k][j]): print("ENTRY ",j," ",a[k][j]," -> ",b[k][j])
				else: print("DIFF ",k)
			print("RESUME FAIL minute ",w.minute); quit(1); return
		w=r
	print("RESUME PASS 60 JSON checkpoints"); quit()
