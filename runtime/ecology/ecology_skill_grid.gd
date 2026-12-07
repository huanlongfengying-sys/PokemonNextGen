extends RefCounted
## Scalar GDScript port of pyribs GridArchive.index_of / add_single
## https://github.com/icaros-usc/pyribs/blob/29fa9b0b85b6623f8e0384c910c6f5bfffcdaac0/ribs/archives/_grid_archive.py
## Copyright (c) 2020, ICAROS Lab, MIT; see third_party/PYRIBS_LICENSE.txt.
## No NumPy dependency. Fixed learning_rate=1 (standard MAP-Elites).
## Grid is a derived view; it never pays XP, HP, or SP.
const EPSILON:=0.000001
const MAX_CELLS:=256
static func number(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v))
static func index_of(measures:Array,dims:Array,lower:Array,upper:Array)->int:
	if dims.is_empty() or dims.size()>8 or measures.size()!=dims.size() or lower.size()!=dims.size() or upper.size()!=dims.size(): return -1
	var index:=0; var cells:=1
	for i in range(dims.size()):
		if not number(dims[i]) or float(dims[i])!=floorf(float(dims[i])) or dims[i]<1 or dims[i]>MAX_CELLS: return -1
		var n:=int(dims[i]); cells*=n
		if cells>MAX_CELLS or not number(measures[i]) or not number(lower[i]) or not number(upper[i]) or upper[i]<=lower[i]: return -1
		# Adapted from upstream: scale, add epsilon, cast, clip, ravel.
		var clipped:=clampf(float(measures[i]),float(lower[i]),float(upper[i]))
		var bin:=clampi(int((n*(clipped-float(lower[i]))+EPSILON)/(float(upper[i])-float(lower[i]))),0,n-1)
		index=index*n+bin
	return index
static func add_single(cells:Dictionary,solution:Dictionary,objective:float,measures:Array,dims:Array,lower:Array,upper:Array)->int:
	if not is_finite(objective): return 0
	var index:=index_of(measures,dims,lower,upper)
	if index<0: return 0
	var key:=str(index)
	var occupied:=cells.has(key)
	# Upstream MAP-Elites insertion: empty cell or strictly higher objective.
	if occupied and objective<=float(cells[key].objective): return 0
	cells[key]={"solution":solution.duplicate(true),"objective":objective,"measures":measures.duplicate(true)}
	return 1 if occupied else 2
## Scalar port of pyribs IsoLineEmitter.ask, MIT, retained source
## ribs/emitters/_iso_line_emitter.py: elites + isotropic noise + line noise * directions.
static func iso_line(rng:RandomNumberGenerator,x:Array,y:Array,iso:float=0.05,line:float=0.2)->Array:
	if x.is_empty() or x.size()!=y.size(): return []
	var result:Array=[]; var direction:=rng.randfn(0.0,line)
	for i in range(x.size()):
		result.append(clampf(float(x[i])+rng.randfn(0.0,iso)+direction*(float(y[i])-float(x[i])),0.0,1.0))
	return result
