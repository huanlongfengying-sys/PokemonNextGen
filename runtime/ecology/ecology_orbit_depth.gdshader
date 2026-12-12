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
uniform bool use_pose_packet = false;
uniform sampler2D pose_packet : filter_nearest, repeat_disable;
uniform bool projected = false;
uniform bool billboard_local = false;
uniform bool world_billboard = false;
uniform bool instance_billboard = false;
uniform bool instance_world = false;
uniform bool instance_atlas_frame = false;
uniform vec3 billboard_anchor;
uniform bool encoded_terrain_height = false;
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
uniform vec4 energy_color : source_color = vec4(0.5,0.8,1.0,1.0);
uniform bool particle_geometry = false;
uniform vec4 particle_uv = vec4(0.0,0.0,1.0,1.0);
// World-space light shared by terrain, building and alpha-cut sprite meshes.
uniform bool solar_enabled = false;
uniform bool shadow_capture = false;
uniform sampler2D solar_map : filter_nearest, repeat_disable;
uniform vec3 solar_direction = vec3(0.0,0.0,1.0);
uniform vec3 solar_right = vec3(1.0,0.0,0.0);
uniform vec3 solar_up = vec3(0.0,1.0,0.0);
uniform vec3 solar_center;
uniform float solar_span = 1800.0;
uniform float solar_strength = 0.0;
uniform vec4 solar_color : source_color = vec4(1.0);
uniform float solar_texel = 0.0006510417;
uniform int surface_kind = 0;
uniform vec3 face_normal = vec3(0.0);
uniform vec3 billboard_origin;
uniform vec2 billboard_foot;
varying vec3 solar_world;
float light_depth(vec3 p){return dot(p-solar_center,solar_direction);}
vec2 light_xy(vec3 p){vec3 q=p-solar_center;return vec2(dot(q,solar_right),dot(q,solar_up));}
// Receiver-plane correction: a neighboring texel on the same slope
// must be compared at that texel's light-space position, not at the
// original fragment depth. Retain real occluders and slope lighting.
float shadow_tap(vec2 uv,float depth,vec2 origin,vec2 gradient,float bias){
    vec4 sample_data=texture(solar_map,uv);
    float recorded=(sample_data.r+sample_data.g/255.0)*4096.0-2048.0;
    vec2 center=(floor(uv/solar_texel)+vec2(0.5))*solar_texel;
    float expected=depth+dot(center-origin,gradient);
    return sample_data.a>0.5 && recorded>expected+bias ? 1.0 : 0.0;
}
float shadow_amount(vec3 p,vec3 normal){
    vec2 uv=vec2(0.5)+light_xy(p)*vec2(1.0,-1.0)/solar_span;
    if(any(lessThan(uv,vec2(0.003)))||any(greaterThan(uv,vec2(0.997))))return 0.0;
    float d=light_depth(p);vec2 step=vec2(solar_texel*1.15,0.0);
    float incidence=dot(normal,solar_direction);
    vec2 gradient=vec2(0.0);
    float bias=max(3.0,solar_span*solar_texel*0.75);
    if(abs(incidence)>0.035){
        gradient=solar_span*vec2(-dot(normal,solar_right),dot(normal,solar_up))/incidence;
    }else{
        // At grazing angles use a bounded slope bias rather than an
        // unbounded gradient (which would erase real nearby shadows).
        bias+=solar_span*solar_texel*2.0;
    }
    return (shadow_tap(uv,d,uv,gradient,bias)*2.0+shadow_tap(uv+step,d,uv,gradient,bias)+shadow_tap(uv-step,d,uv,gradient,bias)+shadow_tap(uv+step.yx,d,uv,gradient,bias)+shadow_tap(uv-step.yx,d,uv,gradient,bias))/6.0;
}
// Shared native physical placement for both atlas instances and
// individually deformed/transparent sprites.
vec3 physical_billboard(vec3 origin,vec2 offset,float foot,vec2 b,float vp,float dy){
    vec2 r=vec2(origin.x*b.x-origin.y*b.y,origin.x*b.y+origin.y*b.x);
    float anchor=foot*min(1.0,vp/0.58);
    return vec3(vec2(r.x+16.0,r.y*vp+16.0+anchor-origin.z)+offset,r.y*dy+origin.z*vp+anchor/vp*dy-offset.y*vp);
}
void vertex() {
    vec2 view_basis=basis;
    float view_pitch=pitch;
    float view_depth_y=depth_y;
    vec2 view_canvas_x=canvas_x;
    vec2 view_canvas_y=canvas_y;
    vec2 view_origin=canvas_origin;
    vec2 view_half=screen_half;
    float view_focus=focus_depth;
    if(use_pose_packet){
        vec4 a=texelFetch(pose_packet,ivec2(0,0),0);
        vec4 b=texelFetch(pose_packet,ivec2(1,0),0);
        vec4 c=texelFetch(pose_packet,ivec2(2,0),0);
        view_basis=a.xy;view_pitch=a.z;view_depth_y=a.w;
        view_canvas_x=b.xy;view_canvas_y=b.zw;view_origin=c.xy;view_half=c.zw;
        view_focus=texelFetch(pose_packet,ivec2(3,0),0).x;
    }
    if(encoded_terrain_height){COLOR.a=1.0;}
    if (particle_geometry) {
        // Native particle transforms are in projected xy; height/depth
        // is carried by the emitter and each particle's vertical offset.
        vec3 p3=(MODEL_MATRIX*vec4(VERTEX.x,-VERTEX.y,VERTEX.z,1.0)).xyz;
        VERTEX=vec3(p3.xy,p3.z);
        UV=particle_uv.xy+UV*particle_uv.zw;
    }
    vec2 p = VERTEX.xy;
    float d = VERTEX.z;
    if(instance_billboard){
        if(instance_atlas_frame){
            vec2 dims=vec2(textureSize(source_tex,0));
            float width=dims.x+1.0;
            vec2 packed=MODEL_MATRIX[3].xy;
            vec2 lo=vec2(mod(packed.x,width),floor(packed.x/width))/dims;
            vec2 hi=vec2(mod(packed.y,width),floor(packed.y/width))/dims;
            UV=mix(lo,hi,UV);
        }
        // Native MultiMesh buffer: two plane axes, physical origin and
        // projected corner. The spare axis components carry foot offsets.
        vec2 v=VERTEX.x*MODEL_MATRIX[0].xy+VERTEX.y*MODEL_MATRIX[1].xy;
        p=MODEL_MATRIX[3].xy+v;
        d=MODEL_MATRIX[3].z-v.y*view_pitch;
        vec2 offset=vec2(MODEL_MATRIX[0].z,MODEL_MATRIX[1].z)+v;
        if(instance_world){
            vec3 pose=physical_billboard(MODEL_MATRIX[2].xyz,offset,MODEL_MATRIX[3].z,view_basis,view_pitch,view_depth_y);
            p=pose.xy;d=pose.z;
        }
        vec2 right=shadow_capture?solar_right.xy:vec2(view_basis.x,-view_basis.y);
        solar_world=MODEL_MATRIX[2].xyz+vec3(right*offset.x,-offset.y);
    }else{
    vec2 local_offset=VERTEX.xy+billboard_anchor.xy;
    if (world_billboard) {
        vec3 pose=physical_billboard(billboard_origin,local_offset,billboard_anchor.z,view_basis,view_pitch,view_depth_y);
        p=pose.xy;d=pose.z;
    }else if (billboard_local) {
        p = local_offset;
        d = billboard_anchor.z + VERTEX.z*view_pitch;
    }
    solar_world=vec3(p-vec2(16.0),d);
    if (projected && surface_kind==2) {
        // The same upright atlas silhouette faces the celestial source in
        // the light pass, not the current screen (no vanishing edge-on shadow).
        vec2 right=shadow_capture?solar_right.xy:vec2(view_basis.x,-view_basis.y);
        vec2 offset=world_billboard?local_offset:p-billboard_foot;
        solar_world=billboard_origin+vec3(right*offset.x,-offset.y);
    }
    if (!projected) {
        vec2 v = p - vec2(16.0);
        vec2 r = vec2(v.x*view_basis.x-v.y*view_basis.y,v.x*view_basis.y+v.y*view_basis.x);
        p = vec2(r.x,r.y*view_pitch)+vec2(16.0)-vec2(0.0,VERTEX.z);
        d = r.y*view_depth_y+VERTEX.z*view_pitch;
    }
    }
    vec2 screen = view_canvas_x*p.x+view_canvas_y*p.y+view_origin-view_half;
    VERTEX = vec3(screen.x,-screen.y,d-view_focus+depth_bias-16384.0);
    if(shadow_capture){VERTEX=vec3(light_xy(solar_world),light_depth(solar_world)-2048.0);}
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
    if (effect_kind==3) {
        float value=dot(c.rgb,vec3(0.299,0.587,0.114));
        c.rgb=mix(energy_color.rgb*0.35,mix(energy_color.rgb,vec3(1.0),0.75),value);
        c.a*=0.92;
    }
    if (c.a<0.35) discard;
    if(shadow_capture){
        float value=clamp((light_depth(solar_world)+2048.0)/4096.0,0.0,0.99999);
        c.rgb=vec3(floor(value*255.0)/255.0,fract(value*255.0),0.0);
    }else if(solar_enabled && surface_kind>0){
        float incidence=1.0;
        vec3 n=face_normal;
        if(length(n)<0.01){n=normalize(cross(dFdx(solar_world),dFdy(solar_world)));if(n.z<0.0)n=-n;}
        if(surface_kind==1){incidence=clamp(dot(n,solar_direction),0.0,1.0);}
        float shade=1.0-solar_strength*(0.44*(1.0-incidence)+0.62*shadow_amount(solar_world,n));
        c.rgb*=max(0.23,shade)*mix(vec3(1.0),solar_color.rgb,solar_strength*0.40);
    }
    ALBEDO=c.rgb;
}
