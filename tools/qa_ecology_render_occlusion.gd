extends RefCounted
## QA-only CPU reconstruction of the current sprite alpha silhouette using
## the actual atlas, current transform and the shared deformation shader.
## Sample world-pixel centers; exclude shadows/particles and atlas padding.
var images:Dictionary={}
func mask(s:Sprite2D,world_rect:Rect2)->Dictionary:
	var id:=s.texture.get_instance_id()
	if not images.has(id): images[id]=s.texture.get_image()
	var im:Image=images[id]; var size:=Vector2(im.get_size())
	var local:=s.get_rect(); var inverse:=s.global_transform.affine_inverse()
	var frame:=Vector4(float(s.frame_coords.x)/4.0,float(s.frame_coords.y)/4.0,0.25,0.25)
	var material:=s.material as ShaderMaterial
	var minimum:=Vector2.ZERO; var extent:=Vector2.ONE
	var wave:=0.0; var amplitude:=0.0; var side:=1.0; var flex:=0.0
	var facing:=1.0; var compress:=0.0; var arch:=0.0
	var pitch:=0.0
	if material!=null:
		frame=material.get_shader_parameter("frame_uv")
		minimum=material.get_shader_parameter("opaque_min"); extent=material.get_shader_parameter("opaque_size")
		wave=float(material.get_shader_parameter("wave")); amplitude=float(material.get_shader_parameter("amplitude"))
		side=float(material.get_shader_parameter("side_view")); flex=float(material.get_shader_parameter("wing_flex"))
		facing=float(material.get_shader_parameter("facing_sign")); compress=float(material.get_shader_parameter("crawl_compress")); arch=float(material.get_shader_parameter("crawl_arch"))
		pitch=float(material.get_shader_parameter("head_pitch"))
	var pixels:Dictionary={}
	for y in range(floori(world_rect.position.y),ceili(world_rect.end.y)):
		for x in range(floori(world_rect.position.x),ceili(world_rect.end.x)):
			var uv:Vector2=(inverse*Vector2(x+0.5,y+0.5)-local.position)/local.size
			if uv.x<0 or uv.y<0 or uv.x>=1 or uv.y>=1: continue
			if s.flip_h: uv.x=1.0-uv.x
			if s.flip_v: uv.y=1.0-uv.y
			var q:Vector2=(uv-minimum)/extent.max(Vector2(0.001,0.001))
			if side>0.5:
				q.x=0.5+(q.x-0.5)/maxf(0.85,1.0-compress)
				var h:=q.x if facing>0 else 1.0-q.x
				q.y+=pow(sin(clampf(h,0,1)*PI),2.0)*(arch*(0.8+0.2*h)+amplitude*sin(wave))
				q.y=1.0+(q.y-1.0)/maxf(0.8,1.0+pitch*smoothstep(0.35,0.9,h))
			else: q.y=1.0+(q.y-1.0)/maxf(0.8,1.0-compress*0.6+pitch)
			uv=minimum+q*extent
			uv.y-=flex*pow(absf(q.x-0.5)*2.0,1.6)*extent.y
			if uv.x<0 or uv.y<0 or uv.x>=1 or uv.y>=1: continue
			var atlas:Vector2=(Vector2(frame.x,frame.y)+uv*Vector2(frame.z,frame.w))*size
			var point:=Vector2i(floori(atlas.x),floori(atlas.y))
			if im.get_pixelv(point).a>=0.5: pixels[Vector2i(x,y)]=true
	return pixels
func audit(sprites:Array)->Dictionary:
	var entries:Array=[]
	for s in sprites:
		if not s.is_visible_in_tree() or s.texture==null: continue
		entries.append({"sprite":s,"rect":s.global_transform*s.get_rect(),"mask":null,"covered":{}})
	var pairs:=0; var worst:=0.0; var violations:=0; var details:Array=[]
	for i in range(entries.size()):
		var a:Dictionary=entries[i]
		for j in range(i):
			var b:Dictionary=entries[j]
			if not a.rect.intersects(b.rect): continue
			if a.mask==null: a.mask=mask(a.sprite,a.rect)
			if b.mask==null: b.mask=mask(b.sprite,b.rect)
			var smaller:Dictionary=a.mask if a.mask.size()<=b.mask.size() else b.mask
			var larger:Dictionary=b.mask if a.mask.size()<=b.mask.size() else a.mask
			var positive:=false
			for p in smaller:
				if not larger.has(p): continue
				a.covered[p]=true; b.covered[p]=true; positive=true
			if positive: pairs+=1
	for a in entries:
		if a.mask==null or a.mask.is_empty(): continue
		var ratio:float=float(a.covered.size())/float(a.mask.size())
		worst=maxf(worst,ratio)
		if ratio>0.5:
			violations+=1
			details.append({"node":str(a.sprite.get_parent().name),"ratio":ratio,"position":str(a.sprite.global_position)})
	return {"violations":violations,"worst":worst,"pairs":pairs,"details":details,"bodies":entries.size()}
