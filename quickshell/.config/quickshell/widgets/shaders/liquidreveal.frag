#version 440
// The new wallpaper arriving as a drop of liquid glass. Inside the drop is the
// new picture, bent and split into colours near the rim; around it a ripple
// pushes the old picture outward. Everywhere else is transparent.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;       // the screen, px
    vec4 rect;       // where the wallpaper sits: x, y, w, h
    float radius;    // the drop's, px
    float zoom;      // the new picture's scale, 1 at the end
    float settle;    // 0 = centred in the drop, 1 = where the wallpaper sits
    float force;     // strength of wobble, bend and ripple
    float time;
    float rim;       // width of the bent edge, px
    float wave;      // width of the ripple, px
    float aspectNew;
    float aspectOld;
    vec4 accent;
};
layout(binding = 1) uniform sampler2D fresh;
layout(binding = 2) uniform sampler2D old;

// p is relative to the wallpaper's centre; the picture covers rect.
vec2 cover(vec2 p, float aspect) {
    vec2 full = vec2(max(rect.z, rect.w * aspect), max(rect.w, rect.z / aspect));
    return clamp(p / full + 0.5, 0.0, 1.0);
}

void main() {
    vec2 at = qt_TexCoord0 * size;
    vec2 c = size * 0.5, d = at - c;
    vec2 middle = rect.xy + rect.zw * 0.5;
    float dist = max(length(d), 0.001), a = atan(d.y, d.x);
    vec2 n = d / dist;
    float wobble = sin(a * 3.0 + time * 2.6) + 0.6 * sin(a * 5.0 - time * 3.7) + 0.35 * sin(a * 8.0 + time * 5.1);
    float sd = dist - radius - wobble * force * min(rim * 0.09, radius * 0.06);

    if (sd < 0.75) {
        float k = clamp(1.0 + sd / rim, 0.0, 1.0);
        float bend = k * k * k * min(rim, radius) * 0.62 * force;
        vec2 home = mix(vec2(0.0), c - middle, settle);
        vec3 col;
        col.r = texture(fresh, cover((d - n * bend * 0.86) / zoom + home, aspectNew)).r;
        col.g = texture(fresh, cover((d - n * bend) / zoom + home, aspectNew)).g;
        col.b = texture(fresh, cover((d - n * bend * 1.14) / zoom + home, aspectNew)).b;
        // Light caught in the rim, brightest from the upper left.
        float lit = 0.45 + 0.55 * max(0.0, dot(n, normalize(vec2(-0.6, -0.8))));
        col += (vec3(1.0) * 0.55 + accent.rgb * 0.45) * pow(k, 14.0) * lit * force * 0.8;
        col += accent.rgb * pow(k, 4.0) * 0.16 * force;
        float edge = clamp(0.5 - sd, 0.0, 1.0);
        fragColor = vec4(min(col, 1.0), 1.0) * edge * qt_Opacity;
        if (edge >= 1.0)
            return;
    } else {
        fragColor = vec4(0.0);
    }

    float x = sd / wave;
    if (x < 1.0 && sd > -0.5) {
        x = max(x, 0.0);
        float fade = (1.0 - x) * (1.0 - x);
        float push = sin(x * 9.4 - 0.6) * fade * wave * 0.2 * force;
        vec2 base = at - middle;
        vec3 col;
        col.r = texture(old, cover(base - n * push * 0.85, aspectOld)).r;
        col.g = texture(old, cover(base - n * push, aspectOld)).g;
        col.b = texture(old, cover(base - n * push * 1.15, aspectOld)).b;
        // Slopes of the ripple catch and lose light; a shadow hugs the drop.
        col *= 1.0 + cos(x * 9.4 - 0.6) * fade * 0.28 * force;
        col *= 1.0 - 0.45 * exp(-x * 11.0) * force;
        col += accent.rgb * exp(-x * 7.0) * 0.22 * force;
        float alpha = smoothstep(1.0, 0.55, x) * min(1.0, force * 3.0);
        vec4 ring = vec4(clamp(col, 0.0, 1.0), 1.0) * alpha * qt_Opacity;
        fragColor += ring * (1.0 - fragColor.a);
    }
}
