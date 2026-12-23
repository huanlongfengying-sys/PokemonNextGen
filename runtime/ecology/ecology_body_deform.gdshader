shader_type canvas_item;
// Standard canvas lighting: world darkness and local lamps affect this sprite.
// Local atlas sampling preserves the original pixel art while bending different
// body segments rather than rotating only the whole sprite.
uniform vec4 frame_uv = vec4(0.0,0.0,0.25,0.25);
uniform vec2 opaque_min = vec2(0.25,0.25);
uniform vec2 opaque_size = vec2(0.5,0.5);
uniform float wave = 0.0;
uniform float amplitude = 0.0;
uniform float side_view = 1.0;
uniform float wing_flex = 0.0;
uniform float facing_sign = 1.0;
uniform float hit_flash = 0.0;
uniform float crawl_compress = 0.0;
uniform float crawl_arch = 0.0;
uniform float head_pitch = 0.0;
uniform float tera_strength = 0.0;
uniform vec4 tera_color : source_color = vec4(1.0);
uniform sampler2D tera_pattern : repeat_enable, filter_linear;
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
void fragment() {
	vec2 local_uv = (UV-frame_uv.xy)/frame_uv.zw;
	vec2 q = (local_uv-opaque_min)/max(opaque_size,vec2(0.001));
	if (side_view > 0.5) {
		q.x = 0.5+(q.x-0.5)/max(0.85,1.0-crawl_compress);
		float head_axis = facing_sign > 0.0 ? q.x : 1.0-q.x;
		float arch_weight = sin(clamp(head_axis,0.0,1.0)*3.14159265);
		float envelope = arch_weight*arch_weight;
		q.y += envelope*(crawl_arch*(0.8+0.2*head_axis)+amplitude*sin(wave));
		// Local upper-body reach, anchored at the opaque foot baseline.
		float head_weight = smoothstep(0.35,0.9,head_axis);
		q.y = 1.0+(q.y-1.0)/max(0.8,1.0+head_pitch*head_weight);
	} else {
		q.y = 1.0+(q.y-1.0)/max(0.8,1.0-crawl_compress*0.6+head_pitch);
	}
	local_uv = opaque_min+q*opaque_size;
	// Left/right wing tips flex independently of the central thorax.
	// The unchanged opaque atlas remains the source, not a painted overlay.
	local_uv.y -= wing_flex*pow(abs(q.x-0.5)*2.0,1.6)*opaque_size.y;
	if (local_uv.x < 0.0 || local_uv.x > 1.0 || local_uv.y < 0.0 || local_uv.y > 1.0) {
		COLOR=vec4(0.0);
	} else {
		COLOR=texture(TEXTURE,frame_uv.xy+local_uv*frame_uv.zw)*tint;
		if (tera_strength > 0.0) {
            vec2 crystal_uv = q * 1.8 + vec2(TIME * 0.09, -TIME * 0.035);
            vec4 facet = texture(tera_pattern, crystal_uv);
            float sheen = smoothstep(0.68, 0.98, facet.r);
            vec3 crystal = mix(COLOR.rgb * 0.55, tera_color.rgb, 0.55);
            crystal += vec3(sheen * 0.65);
            COLOR.rgb = mix(COLOR.rgb, crystal, tera_strength);
        }
        COLOR.rgb=mix(COLOR.rgb,vec3(1.0),hit_flash);
	}
}
