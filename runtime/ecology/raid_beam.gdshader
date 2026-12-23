shader_type canvas_item;
render_mode unshaded, blend_add;

// Preserve the actual donor beam's luminance and transparent detail;
// only tint it according to the same canonical cave mode.
uniform vec4 beam_color : source_color = vec4(1.0, 0.18, 0.33, 0.72);

void fragment() {
	vec4 art = texture(TEXTURE, UV);
	float detail = dot(art.rgb, vec3(0.30, 0.60, 0.10));
	COLOR = vec4(beam_color.rgb * clamp(detail * 2.5, 0.0, 2.5), art.a * beam_color.a);
}
