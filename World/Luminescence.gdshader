// Luminescence - Ported from Shadertoy
// https://www.shadertoy.com/view/4sXBRn
// Martijn Steinrucken aka BigWings - 2017 (CC BY-NC-SA 3.0)

// Adapted from https://github.com/itsmeterada/sparks/blob/main/shared/shaders/jellyfish.frag.glsl
// Godot port: world-space stereo rays, surface depth, linear color, axis-safe grid traversal.
// https://creativecommons.org/licenses/by-nc-sa/3.0/
shader_type spatial;
render_mode unshaded, depth_draw_always, cull_disabled, fog_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;

uniform int max_steps : hint_range(16, 160) = 100;
uniform float meters_per_unit : hint_range(0.25, 5.0) = 1.0;
uniform float speed : hint_range(0.0, 2.0) = 1.0;
uniform vec3 field_offset = vec3(3.0, 12.0, 0.0);

#define VOLUME_STEPS 8.
#define MAX_DISTANCE 100.
#define HIT_DISTANCE .01

#define S(x,y,z) smoothstep(x,y,z)
#define B(x,y,z,w) S(x-z, x+z, w)*(1.0-S(y-z, y+z, w))
#define sat(x) clamp(x,0.,1.)
#define SIN(x) (sin(x)*.5+.5)

const vec3 up = vec3(0., 1., 0.);

const float pi = 3.141592653589793238;
const float twopi = 6.283185307179586;

const vec3 accentColor1 = vec3(1., .1, .5);
const vec3 secondColor1 = vec3(.1, .5, 1.);
const vec3 accentColor2 = vec3(1., .5, .1);
const vec3 secondColor2 = vec3(.1, .5, .6);

float N3(vec3 p) {
    p  = fract(p*0.3183099+.1);
    p *= 17.0;
    return fract(p.x*p.y*p.z*(p.x+p.y+p.z));
}

struct ray { vec3 o; vec3 d; };
struct de {
    float d;
    float m;
    vec3 uv;
    float pump;
    float seed;
    float bob;
    vec3 pos;
};

vec3 N31(float p) {
    vec3 p3 = fract(vec3(p) * vec3(.1031,.11369,.13787));
    p3 += dot(p3, p3.yzx + 19.19);
    return fract(vec3((p3.x + p3.y)*p3.z, (p3.x+p3.z)*p3.y, (p3.y+p3.z)*p3.x));
}

float smin(float a, float b, float k) {
    float h = clamp(0.5+0.5*(b-a)/k, 0.0, 1.0);
    return mix(b, a, h) - k*h*(1.0-h);
}
float smax(float a, float b, float k) {
    float h = clamp(0.5 + 0.5*(b-a)/k, 0.0, 1.0);
    return mix(a, b, h) + k*h*(1.0-h);
}
float sdSphere(vec3 p, vec3 pos, float s) { return (length(p-pos)-s); }

// Fold the azimuth once for both rings. Chord distance avoids rebuilding
// Cartesian coordinates and evaluating two more sine/cosine pairs.
float strand_distance(float angle, float radius, float count, float offset, float ring) {
    float sector = twopi / count;
    float a = mod(angle + sector * 0.5, sector) - offset;
    float chord = a * (1.0 - a * a / 24.0); // 2 sin(a/2), |a| < 0.59
    float dr = radius - ring;
    return sqrt(dr * dr + radius * ring * chord * chord);
}

vec2 sph(vec3 ro, vec3 rd, vec3 pos, float radius) {
    vec3 oc = pos - ro;
    float l = dot(rd, oc);
    float det = l*l - dot(oc, oc) + radius*radius;
    if (det < 0.0) return vec2(MAX_DISTANCE);
    float d = sqrt(det);
    return vec2(l - d, l + d);
}

vec3 background(vec3 r, vec3 bg) {
    float x = atan(r.x, r.z == 0.0 ? 1e-8 : r.z);
    float y = pi*0.5-acos(clamp(r.y, -1.0, 1.0));
    vec3 col = bg*(1.+y);
    float t = (TIME * speed);
    float a = sin(r.x);
    float beam = sat(sin(10.*x+a*y*5.+t));
    beam *= sat(sin(7.*x+a*y*3.5-t));
    float beam2 = sat(sin(42.*x+a*y*21.-t));
    beam2 *= sat(sin(34.*x+a*y*17.+t));
    beam += beam2;
    col *= 1.+beam*.05;
    return col;
}

float remap(float a, float b, float c, float d, float t) {
    return ((t-a)/(b-a))*(d-c)+c;
}

de map(vec3 p, float N, float bob) {
    float t = (TIME * speed)*2.;
    float phase = t + N*twopi;
    de o;
    float x = p.y + bob + phase;
    float pump = cos(x+cos(x))+sin(2.*x)*.2+sin(4.*x)*.02;

    p.xz *= 1. + pump*.2;
    float d1 = sdSphere(p, vec3(0., 0., 0.), 1.0);
    float d2 = sdSphere(p, vec3(0., -.5, 0.), 1.0);
    o.d = smax(d1, -d2, .1);
    o.m = 1.;
    if (p.y<.5) {
        float sway = sin(phase+p.y)*(1.0-S(-3., .5, p.y))*N*.3;
        p.x += sway*N;
        p.z += sway*(1.-N);
        float radius = length(p.xz);
        float angle = atan(p.z, p.x == 0.0 ? 1e-8 : p.x);
        // Inner strand centre (0.2, 0.1) in the folded sector.
        float inner = strand_distance(angle, radius, 6.0, 0.46364761, 0.2236068);
        float d3 = inner - remap(.5, -3.5, .1, .01, p.y);
        if (d3<o.d) o.m = 2.;
        d3 += (sin(p.y*10.)+sin(p.y*23.))*.03;
        d3 = min(d3, inner - remap(.5, -3.5, .1, .04, p.y)*.5);
        o.d = smin(o.d, d3, .5);
        if (p.y<.2) {
            float outer = strand_distance(angle, radius, 13.0, pi/13.0, .85);
            float d4 = outer - remap(.5, -3., .04, .0, p.y);
            if (d4<o.d) o.m = 3.;
            o.d = smin(o.d, d4, .15);
        }
    }
    o.pump = pump;
    o.uv = p;
    o.d *= .8;
    return o;
}

vec3 calcNormal(de o) {
    vec2 e = vec2(0.006, -0.006);
    // Four tetrahedral samples approximate the distance gradient.
    vec3 nor = e.xyy * map(o.pos + e.xyy, o.seed, o.bob).d
             + e.yyx * map(o.pos + e.yyx, o.seed, o.bob).d
             + e.yxy * map(o.pos + e.yxy, o.seed, o.bob).d
             + e.xxx * map(o.pos + e.xxx, o.seed, o.bob).d;
    return nor * inversesqrt(max(dot(nor, nor), 1e-16));
}

// Single scattering in uniform water. Approximate the luminous dome by
// a soft source inside the bell. Only the light intensity varies in space.
// Integrate (1 - distance_squared / radius_squared)^2 along the visible
// chord analytically. Radius 1.5 keeps the light within its grid cell.
float bell_light(vec3 local, vec3 direction, float start, float stop) {
    vec3 offset = local - vec3(0.0, 0.66, 0.0);
    float closest = -dot(offset, direction);
    vec3 perpendicular = offset + direction * closest;
    float h2 = 2.25 - dot(perpendicular, perpendicular);
    if (h2 <= 0.0 || start >= 55.0) return 0.0;
    float h = sqrt(h2);
    vec2 z = clamp(vec2(start, stop) - closest, vec2(-h), vec2(h));
    vec2 z2 = z * z;
    vec2 integral = z * (h2 * h2 + z2 * (0.2 * z2 - (2.0 / 3.0) * h2));
    return (integral.y - integral.x) * (1.0 - S(8.0, 55.0, closest)) / 8.1;
}

de CastRay(ray r, float far_limit, out float haze) {
    haze = 0.0;
    // March only inside the occupied part of each 6 x 30 x 6 cell.
    // The bell contracts to 0.756 of its radial scale at most. Include
    // tentacle sway, smoothing and the hit tolerance in the bounds.
    const vec3 grid = vec3(6.0, 30.0, 6.0);
    // Below y = -4.2 the outer strands have tapered away. Only the
    // inner ring (radius 0.224 plus sway and thickness) can be hit.
    const vec3 half_box = vec3(1.4, 2.65, 1.4);
    float t = TIME * speed;
    vec3 origin = r.o + vec3(t, -t, 0.0);
    vec3 direction = step(vec3(0.0), r.d) * 2.0 - 1.0;
    vec3 inv = direction / max(abs(r.d), vec3(1e-7));
    vec3 extent = half_box * abs(inv);
    vec3 tail_extent = vec3(0.8, 2.15, 0.8) * abs(inv);
    vec3 cell = floor(origin / grid);
    vec3 boundary = ((cell + 0.5 + 0.5 * direction) * grid - origin) * inv;
    vec3 stride = abs(inv) * grid;
    float entry = 0.0;
    int steps = 0;
    de result;
    result.m = 0.0;
    result.d = MAX_DISTANCE;
    while (entry < far_limit && steps < max_steps) {
        float end = min(boundary.x, min(boundary.y, boundary.z));
        float seed = N3(cell);
        vec3 local = origin - (cell + 0.5) * grid
                + (N31(seed) - 0.5) * grid * vec3(0.5, 0.7, 0.5);
        float phase = t * 2.0 + seed * twopi;
        float bob = (cos(phase + cos(phase)) + sin(2.0 * phase) * 0.2) * 0.6;
        local.y -= bob;
        vec3 center = (vec3(0.0, -1.55, 0.0) - local) * inv;
        vec3 lo = center - extent;
        vec3 hi = center + extent;
        float d = max(entry, max(lo.x, max(lo.y, lo.z)));
        float limit = min(min(end, far_limit), min(hi.x, min(hi.y, hi.z)));
        vec3 tail = center - vec3(0.0, 4.8 * inv.y, 0.0);
        lo = tail - tail_extent;
        hi = tail + tail_extent;
        float tail_start = max(entry, max(lo.x, max(lo.y, lo.z)));
        float tail_end = min(min(end, far_limit), min(hi.x, min(hi.y, hi.z)));
        if (tail_start < tail_end) {
            d = min(d, tail_start);
            limit = max(limit, tail_end);
        }
        steps++;
        while (d < limit && steps < max_steps) {
            vec3 p = local + r.d * d;
            de sample_hit = map(p, seed, bob);
            if (sample_hit.d < HIT_DISTANCE) {
                sample_hit.d = d;
                sample_hit.seed = seed;
                sample_hit.pos = p;
                sample_hit.bob = bob;
                haze += bell_light(local, r.d, entry, d);
                return sample_hit;
            }
            d += sample_hit.d;
            steps++;
        }
        haze += bell_light(local, r.d, entry, min(end, far_limit));
        vec3 crossed = step(boundary, vec3(end));
        cell += crossed * direction;
        boundary += crossed * stride;
        entry = end;
    }
    return result;
}

float VolTex(vec3 uv, vec3 p, float scale, float pump) {
    p.y *= scale;
    float s2 = 5.*p.x/twopi;
    s2 = fract(s2);
    vec2 ep = vec2(s2-.5, p.y-.6);
    float ed = length(ep);
    float e = B(.35, .45, .05, ed);
    float s = SIN(s2*twopi*15.);
    s = s*s; s = s*s;
    s *= (1.0-S(-.3, 1.4, uv.y-cos(s2*twopi)*.2+.3))*S(-.6, -.3, uv.y);
    float t = (TIME * speed)*5.;
    float mask = SIN(p.x*twopi*2. + t);
    s *= mask*mask*2.;
    return s+e*pump*2.;
}

vec4 JellyTex(vec3 p) {
    vec3 s = vec3(atan(p.x, p.z), length(p.xz), p.y);
    float b = .75+sin(s.x*6.)*.25;
    b = mix(1., b, s.y*s.y);

    float b2 = cos(s.x*26.) - s.z-.7;
    b2 = S(.1, .6, b2);
    return vec4(b+b2);
}

vec3 render(ray camRay, vec3 accent, vec3 bg, float far_limit, out float hit, out float haze) {
    bg = background(camRay.d, bg);
    vec3 col = bg;
    de o = CastRay(camRay, far_limit, haze);
    // Fade only the scattered light against dark water. Use the background
    // before shading the bell so its bright ribs cannot imprint on the glow.
    float water_light = smoothstep(0.25, 0.85, bg.b);
    haze *= water_light * water_light;
    hit = o.m > 0. ? o.d : MAX_DISTANCE;
    vec3 L = up;
    if (o.m>0.) {
        vec3 n = calcNormal(o);
        float lambert = sat(dot(n, L));
        vec3 R = reflect(camRay.d, n);
        float fresnel = sat(1.+dot(camRay.d, n));

        float fade = 0.;
        if (o.m==1.) {
            float density = 0.;
            for (float i=0.; i<VOLUME_STEPS; i++) {
                float sd = sph(o.uv, camRay.d, vec3(0.), .8+i*.015).x;
                if (sd!=MAX_DISTANCE) {
                    vec2 intersect = o.uv.xz+camRay.d.xz*sd;
                    vec3 uvv = vec3(atan(intersect.x, intersect.y), length(intersect.xy), o.uv.z);
                    density += VolTex(o.uv, uvv, 1.4+i*.03, o.pump);
                }
            }
            vec4 volTex = vec4(accent, density/VOLUME_STEPS);
            vec3 dif = JellyTex(o.uv).rgb;
            dif *= max(.2, lambert);
            col = mix(col, volTex.rgb, volTex.a);
            col = mix(col, vec3(dif), .25);
            col += fresnel*background(R, bg)*sat(dot(up, n));
            // Retain the silhouette and catch light on the radial ribs.
            float rim = S(0.48, 0.92, fresnel);
            float ribs = S(0.72, 1.0, cos(26.0 * atan(o.uv.x, o.uv.z)));
            ribs *= S(0.18, 0.65, length(o.uv.xz)) * (1.0 - S(9.0, 32.0, o.d));
            col += vec3(0.52, 0.86, 1.0) * (0.13 * rim + 0.085 * ribs);
            fade = 0.24 * rim;
        } else if (o.m==2.) {
            vec3 dif = accent;
            col = mix(bg, dif, fresnel);
            col *= mix(.6, 1., (1.0-S(-1.5, 0., o.uv.y)));
            float prop = o.pump+.25;
            prop *= prop*prop;
            col += pow(1.-fresnel, 20.)*dif*prop;
            fade = fresnel;
        } else if (o.m==3.) {
            vec3 dif = accent;
            float d = 1.0-S(13., 100., o.d);
            col = mix(bg, dif, pow(1.-fresnel, 5.)*d);
        }
        fade = max(fade, S(0., 100., o.d));
        col = mix(col, bg, fade);
    } else {
        col = bg;
    }
    return col;
}


// The quad always covers the view. Reconstruct each eye ray from its projection.
void vertex() {
    POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
    // Use the transparent queue at full opacity. Otherwise Forward+ marches the
    // field again in the depth prepass and tiny hit differences leave holes.
    // depth_draw_always still lets nearer jellyfish occlude other geometry.
    ALPHA = 1.0;
    vec4 near_point = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 1.0, 1.0);
    vec3 view_dir = normalize(near_point.xyz / near_point.w - EYE_OFFSET);
    ray eye;
    eye.o = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz / meters_per_unit + field_offset;
    eye.d = mat3(INV_VIEW_MATRIX) * view_dir;
    float t = TIME * speed * .04;
    vec3 accent = mix(accentColor1, accentColor2, SIN(t*15.456));
    vec3 water = mix(secondColor1, secondColor2, SIN(t*7.345231));
    float hit;
    float haze;
    // Opaque surfaces already in this eye's depth buffer bound the search.
    float depth = textureLod(scene_depth, SCREEN_UV, 0.0).r;
    vec4 surface = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
    float far_limit = min(MAX_DISTANCE, length(surface.xyz / max(surface.w, 1e-8) - EYE_OFFSET) / meters_per_unit);
    vec3 color = render(eye, accent, water, far_limit, hit, haze);
    ALBEDO = pow(clamp(color * 0.86, vec3(0.0), vec3(1.15)), vec3(2.2 * mix(1.5, 2.6, SIN(t+pi))));
    // Add scattered crown light in linear space.
    ALBEDO += vec3(0.52, 0.86, 1.0) * (0.075 * haze);
    vec4 clip = PROJECTION_MATRIX * vec4(EYE_OFFSET + view_dir * hit * meters_per_unit, 1.0);
    // Keep misses just in front of the sky in reverse Z.
    DEPTH = hit >= MAX_DISTANCE ? 0.000001 : clamp(clip.z / clip.w, 0.0, 1.0);
}
