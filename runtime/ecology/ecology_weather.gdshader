shader_type canvas_item;
render_mode unshaded;
uniform float intensity : hint_range(0.0,1.0) = 0.0;
uniform float wind = 0.15;
float hash21(vec2 p) {
 return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}
void fragment() {
 vec2 p = UV / SCREEN_PIXEL_SIZE;
 p.x -= p.y * wind;
 vec2 q = p / vec2(15.0,68.0);
 q.y -= TIME * 12.0;
 vec2 cell = floor(q);
 vec2 local = fract(q);
 float h = hash21(cell);
 float x = abs(local.x - h);
 float drop = (1.0-smoothstep(0.04,0.11,x)) * smoothstep(0.05,0.17,local.y) * (1.0-smoothstep(0.48,0.68,local.y));
 float visible = step(0.44,h)*drop;
 COLOR = vec4(0.72,0.84,1.0, visible*intensity*0.42);
}
