#include <metal_stdlib>
using namespace metal;

constant float tau = 2 * M_PI_F;
// Maximum reach as a fraction of the shorter screen dimension.
constant float glowReach = .135f;
constant float3 colors[] = {
    {30,165,255}, {35,107,255}, {118,71,255}, {184,67,251},
    {249,80,174}, {255,128,53}, {255,158,47}, {254,87,128},
    {175,65,250}, {77,85,255}, {13,157,255}, {62,196,255}
};

float3 palette(float hue) {
    float x = fract(hue) * 12;
    uint i = uint(x);
    return mix(colors[i], colors[(i+1)%12], smoothstep(0.f, 1.f, fract(x))) / 255;
}

float wave(float x) { return .5f + .5f * cos(tau * x); }

struct Light {
    float4 position [[position]];
    float3 base, tint;
    float width, power, white;
    float fold, softness, ribbon;
    float energy;
};

// One closed strip. Compute the waves at its vertices, then interpolate
// across the glow instead of running the oscillators for every pixel.
vertex Light auroraVertex(uint id [[vertex_id]], constant float4 &frame [[buffer(0)]],
                          constant uint &segments [[buffer(1)]]) {
    float2 screen = frame.xy;
    float t = frame.z, hit = frame.w;
    uint point = id / 2, side = min(3u, point / segments);
    float u = float(point - side * segments) / segments;
    float2 corner[] = {{-1,1}, {1,1}, {1,-1}, {-1,-1}};
    float2 pos = mix(corner[side], corner[(side+1)%4], u);
    Light out;
    // Leave 20% extra depth for the rounded corners of the strip.
    float innerScale = 1 - 2 * glowReach * 1.2f;
    out.position = float4(pos * ((id & 1) ? innerScale : 1.f), 0, 1);

    // Clockwise from the top centre. Each corner belongs to both adjacent edges.
    float perimeter = 2 * (screen.x + screen.y);
    float distance = (side >= 2 ? perimeter * .5f : 0.f)
                   + (side % 2 ? screen.x + u * screen.y : u * screen.x);
    float s = fract((distance - .5f * screen.x) / perimeter);
    float theta = tau * s;
    float p = s - .012f*t + .024f*sin(2*theta-.47f*t) + .014f*cos(3*theta+.63f*t);
    float pool = .64f*wave(5*p+.08f*t+.18f*sin(2*theta+.36f*t)) + .36f*wave(3*s-.078f*t+.24f);
    float front = wave(4*p-.056f*t+.103f*sin(3*theta+.58f*t));
    float roll = wave(3*p+.119f*t+.08f*cos(theta-.5f*t));
    float swell = .6f*front + .4f*roll;
    float light = .69f*pool + .31f*swell;
    float hue = 2*p + .139f + .034f*sin(3*theta+.45f*t);
    float breath = sin(t*tau/5.6f);
    float depth = (1+.115f*breath) * (1+.36f*hit);
    float fold = .016f + (.158f*front+.052f*roll) * (.61f+.52f*pool);

    out.base = palette(hue);
    out.tint = palette(hue+.117f+.052f*sin(2*theta-.54f*t));
    out.width = depth * (.335f+.45f*pool+.09f*swell);
    out.power = .53f + .52f*light;
    out.white = .055f + .18f*light + .13f*hit;
    out.fold = depth * fold;
    out.softness = depth * (.029f+.31f*fold+.009f*pool);
    out.ribbon = .19f + .23f*swell + .15f*pool;
    out.energy = (.966f+.034f*breath) * (1+.105f*hit);
    return out;
}

float falloff(float x) { return exp(-1.42f*x - 2.7f*x*x); }

fragment half4 auroraFragment(Light in [[stage_in]], constant float4 &frame [[buffer(0)]]) {
    float2 edge = min(in.position.xy, frame.xy - in.position.xy);
    float radius = glowReach * min(frame.x, frame.y);
    float d = min(edge.x, edge.y);
    // Round off the diagonal where the nearest edge changes.
    float k = .08f*radius + .52f*d;
    float overlap = max(k - abs(edge.x-edge.y), 0.f);
    d = max(0.f, d - overlap*overlap/(4*k)) / radius;

    float x = d / in.width;
    float haze = falloff(x), core = falloff(4.6f*x);
    float y = (d - in.fold) / in.softness;
    float crest = in.ribbon * exp(-y*y);
    float alpha = in.energy * (in.power*(.82f*haze+.19f*core) + crest*(1-.65f*haze));
    alpha = saturate(alpha * saturate((1-d)*6));
    float tint = min(.96f, .42f*saturate(2.048f*x) + .88f*crest);
    float3 rgb = mix(mix(in.base, in.tint, tint), float3(1), in.white*core + .41f*crest);
    return half4(float4(rgb * alpha, alpha));
}
