shader_type canvas_item;
// Standard canvas lighting: world darkness and local lamps affect this sprite.
// Original first 64px tree frame. Only the crown near a real interaction
// bends. Trunk, roots and the alpha of the original sprite remain intact.
uniform float bend = 0.0;
uniform float branch = 0.5;
uniform float atlas_factor = 4.0;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() {
	vec2 q = UV * atlas_factor;
	float crown = 1.0 - smoothstep(0.45, 0.68, q.y);
	float locality = 1.0 - smoothstep(0.08, 0.48, abs(q.x - branch));
	q.x -= bend * crown * locality;
	if (q.x < 0.0 || q.x >= 1.0 || q.y < 0.0 || q.y >= 1.0) {
		COLOR = vec4(0.0);
	} else {
		COLOR = texture(TEXTURE, q / atlas_factor) * tint;
	}
}
