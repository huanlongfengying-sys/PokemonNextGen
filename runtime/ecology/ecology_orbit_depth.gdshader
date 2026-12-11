shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled, fog_disabled, skip_vertex_transform;
// One projection for terrain triangles, structural faces and depth-bearing
// sprite planes. Native GPU depth, not CanvasItem height buckets.
uniform sampler2D source_tex : source_color, filter_nearest, repeat_disable;
uniform vec2 basis = vec2(1.0,0.0);
uniform float pitch = 0.8;
uniform float depth_y = 0.6;
uniform vec2 canvas_x = vec2(1.0,0.0);
uniform vec2 canvas_y = vec2(0.0,1.0);
uniform vec2 canvas_origin;
uniform vec2 screen_half;
uniform float focus_depth;
uniform bool projected = false;
uniform float depth_bias = 0.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 animation_step;
uniform float animation_frames = 1.0;
uniform float animation_duration = 0.18;
uniform int effect_kind = 0;
// Same original atlas deformation parameters as the CanvasItem shaders.
uniform vec4 frame_uv = vec4(0.0,0.0,0.25,0.25);
uniform vec2 opaque_min = vec2(0.25,0.25);
uniform vec2 opaque_size = vec2(0.5);
uniform float wave = 0.0;
uniform float amplitude = 0.0;
uniform float side_view = 1.0;
uniform float wing_flex = 0.0;
uniform float facing_sign = 1.0;
uniform float hit_flash = 0.0;
uniform float crawl_compress = 0.0;
uniform float crawl_arch = 0.0;
uniform float head_pitch = 0.0;
uniform float bend = 0.0;
uniform float branch = 0.5;
uniform float atlas_factor = 4.0;
void vertex() {
    vec2 p = VERTEX.xy;
    float d = VERTEX.z;
    if (!projected) {
        vec2 v = p - vec2(16.0);
        vec2 r = vec2(v.x*basis.x-v.y*basis.y,v.x*basis.y+v.y*basis.x);
        p = vec2(r.x,r.y*pitch)+vec2(16.0)-vec2(0.0,VERTEX.z);
        d = r.y*depth_y+VERTEX.z*pitch;
    }
    vec2 screen = canvas_x*p.x+canvas_y*p.y+canvas_origin-screen_half;
    VERTEX = vec3(screen.x,-screen.y,d-focus_depth+depth_bias-2048.0);
    UV += animation_step*floor(mod(TIME/max(animation_duration,0.001),animation_frames));
}
void fragment() {
    vec2 at = UV;
    if (effect_kind == 1) {
        vec2 local_uv = (at-frame_uv.xy)/frame_uv.zw;
        vec2 q = (local_uv-opaque_min)/max(opaque_size,vec2(0.001));
        if (side_view>0.5) {
            q.x=0.5+(q.x-0.5)/max(0.85,1.0-crawl_compress);
            float axis=facing_sign>0.0?q.x:1.0-q.x;
            float arch=sin(clamp(axis,0.0,1.0)*3.14159265);
            q.y+=arch*arch*(crawl_arch*(0.8+0.2*axis)+amplitude*sin(wave));
            q.y=1.0+(q.y-1.0)/max(0.8,1.0+head_pitch*smoothstep(0.35,0.9,axis));
        } else {
            q.y=1.0+(q.y-1.0)/max(0.8,1.0-crawl_compress*0.6+head_pitch);
        }
        local_uv=opaque_min+q*opaque_size;
        local_uv.y-=wing_flex*pow(abs(q.x-0.5)*2.0,1.6)*opaque_size.y;
        if (any(lessThan(local_uv,vec2(0.0)))||any(greaterThan(local_uv,vec2(1.0)))) discard;
        at=frame_uv.xy+local_uv*frame_uv.zw;
    } else if (effect_kind==2) {
        vec2 q=at*atlas_factor;
        q.x-=bend*(1.0-smoothstep(0.45,0.68,q.y))*(1.0-smoothstep(0.08,0.48,abs(q.x-branch)));
        if (any(lessThan(q,vec2(0.0)))||any(greaterThanEqual(q,vec2(1.0)))) discard;
        at=q/atlas_factor;
    }
    vec4 c=texture(source_tex,at)*COLOR*tint;
    if (effect_kind==1) c.rgb=mix(c.rgb,vec3(1.0),hit_flash);
    if (c.a<0.35) discard;
    ALBEDO=c.rgb;
}
