#version 440
// The big round picture in the middle of the wallpaper wheel: cross-fades
// between two pictures, with a thin accent ring and a glow around it.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float side;     // this item is a square this big, px
    float radius;
    float blend;    // 0 = first, 1 = second
    float aspect0;
    float aspect1;
    float glow;
    vec4 ring;
    vec4 halo;
};
layout(binding = 1) uniform sampler2D first;
layout(binding = 2) uniform sampler2D second;

vec3 take(sampler2D tex, vec2 p, float aspect) {
    // Fill the circle's square, whichever way the picture is longer.
    vec2 full = 2.0 * radius * vec2(max(1.0, aspect), max(1.0, 1.0 / aspect));
    return texture(tex, p / full + 0.5).rgb;
}

void main() {
    vec2 p = (qt_TexCoord0 - 0.5) * side;
    float r = length(p);
    float inside = clamp(radius - r + 0.5, 0.0, 1.0);
    vec3 col = mix(take(first, p, aspect0), take(second, p, aspect1), blend);
    float line = clamp(1.5 - abs(r - radius), 0.0, 1.0);
    float room = side * 0.5 - radius;
    float out01 = clamp((r - radius) / room, 0.0, 1.0);
    float shine = (1.0 - inside) * pow(1.0 - out01, 3.0) * 0.42 * glow;
    vec4 c = vec4(col, 1.0) * inside + vec4(halo.rgb, 1.0) * shine;
    c = mix(c, vec4(ring.rgb, 1.0), line * glow);
    fragColor = c * qt_Opacity;
}
